import { expect, knownPostalCodes, test } from './fixtures';
import {
  type Call, calls, cnpj, count, cpf, finishedJob, go, type Job, latency, person, read, register, type Reply,
} from './helpers';

interface Stats {
  total: number;
}
const create = (document: string, changes?: Record<string, unknown>): Call => ({
  method: 'POST',
  path: '/persons',
  body: JSON.stringify(person(document, changes)),
});
const describe = (replies: Reply[]) => Object.entries(count(replies)).map(([status, total]) => `${total}× HTTP ${status}`).join(', ');

test.describe('3. Stress', () => {
  test('grava 2.000 cadastros variados com 32 ao mesmo tempo', async ({ launch, evidence }) => {
    const { page } = await launch();
    const list = Array.from({ length: 2_000 }, (_, i) =>
      create(i % 5 === 0 ? cnpj(i + 1, i % 10 === 0 ? 'QA' : '') : cpf(i), {
        address: { postalCode: knownPostalCodes[i % 10], number: String(i), complement: '', street: '', district: '' },
      }),
    );
    const start = Date.now();
    const replies = await calls(page, list, 32);
    const seconds = (Date.now() - start) / 1000;
    const search = await calls(page, Array.from({ length: 300 }, (_, i) => ({ path: `/persons?search=teste ${i}&sort=name` })), 16);
    await evidence.table({
      title: 'Carga simultânea',
      columns: ['Operação', 'Respostas', 'Por segundo', 'Mediana', 'P95', 'Pior'],
      rows: [
        ['2.000 cadastros, 32 simultâneos', describe(replies), Math.round(list.length / seconds), ...latency(replies)],
        ['300 buscas, 16 simultâneas', describe(search), '', ...latency(search)],
      ],
    });
    expect(count(replies)).toEqual({ 201: 2_000 });
    expect(count(search)).toEqual({ 200: 300 });
    expect((await read<Stats>(page, '/stats')).total).toBe(2_000);
    await page.reload();
    await go(page, 'Pessoas');
    await expect(page.getByText('1 a 25 de 2.000')).toBeVisible();
    await evidence.shot(page, 'As 2.000 pessoas gravadas');
  });

  test('disputa pelo mesmo registro nunca duplica nem quebra', async ({ launch, evidence }) => {
    const { page } = await launch();
    const same = await calls(page, Array.from({ length: 100 }, () => create('52998224725')), 50);
    const [created] = await calls(page, [create(cpf(1))], 1);
    const { id } = JSON.parse(created!.body) as { id: number };
    const mixed = await calls(
      page,
      Array.from({ length: 200 }, (_, i): Call =>
        i === 100
          ? { method: 'DELETE', path: `/persons/${id}` }
          : { method: 'PUT', path: `/persons/${id}`, body: JSON.stringify(person(cpf(1), { firstName: `Edição ${i}` })) }),
      50,
    );
    await evidence.table({
      title: 'Concorrência',
      columns: ['Disputa', 'Respostas'],
      rows: [
        ['100 cadastros simultâneos do mesmo CPF', describe(same)],
        ['199 edições e 1 exclusão da mesma pessoa', describe(mixed)],
      ],
    });
    expect(count(same)).toEqual({ 201: 1, 409: 99 });
    expect(Object.keys(count(mixed)).sort()).toEqual(['200', '204', '404']);
    expect((await read<Stats>(page, '/stats')).total).toBe(1);
  });

  test('conteúdo malformado é recusado sem erro interno', async ({ launch, evidence }) => {
    const { page } = await launch();
    const raw: [string, string][] = [
      ['vazio', ''],
      ['JSON cortado', '{"type":"individual"'],
      ['lista no lugar de objeto', '[]'],
      ['null', 'null'],
      ['campo desconhecido', JSON.stringify(person(cpf(1), { admin: true }))],
      ['número no lugar de texto', JSON.stringify(person(cpf(1), { firstName: 123 }))],
      ['endereço nulo', JSON.stringify(person(cpf(1), { address: null }))],
      ['tipo inexistente', JSON.stringify(person(cpf(1), { type: 'robot' }))],
      ['data impossível', JSON.stringify(person(cpf(1), { registeredOn: '2026-02-30' }))],
      ['data com hora', JSON.stringify(person(cpf(1), { registeredOn: '2026-01-01T00:00:00Z' }))],
      ['nome com 1 milhão de letras', JSON.stringify(person(cpf(1), { firstName: 'a'.repeat(1_000_000) }))],
      ['corpo de 2 MB', JSON.stringify(person(cpf(1), { firstName: 'a'.repeat(2_000_000) }))],
      ['aninhamento de 20 mil níveis', '['.repeat(20_000)],
      ['CPF com dígitos árabes', JSON.stringify(person('٥٢٩٩٨٢٢٤٧٢٥', { type: 'individual' }))],
    ];
    const replies = await calls(page, raw.map(([, body]): Call => ({ method: 'POST', path: '/persons', body })), 4);
    const routes: Call[] = [
      { path: '/persons/abc' }, { path: '/persons/-1' }, { path: '/persons/99999999999999999999' }, { path: '/persons/999' },
      { path: '/persons?page=0' }, { path: '/persons?page=2147483647&pageSize=2147483647' }, { path: "/persons?search=%25_'%5C&sort=;drop" },
      { path: '/postal-codes/abc' }, { path: '/jobs/1/cancel', method: 'POST' }, { path: '/nada' },
    ];
    const others = await calls(page, routes, 4);
    await evidence.table({
      title: 'Entradas malformadas',
      columns: ['Entrada', 'Resposta', 'Mensagem'],
      rows: [...raw.map(([name]) => name), ...routes.map(({ path }) => path)].map((name, i) => {
        const reply = [...replies, ...others][i]!;
        return [name, `HTTP ${reply.status}`, (JSON.parse(reply.body) as { title?: string }).title ?? '(sucesso)'];
      }),
    });
    for (const reply of [...replies, ...others]) expect.soft(reply.status, reply.body.slice(0, 200)).toBeLessThan(500);
    for (const reply of replies) expect.soft(reply.status).toBeGreaterThanOrEqual(400);
    expect((await read<Stats>(page, '/stats')).total).toBe(0);
  });

  test('valores estranhos que o sistema aceita', async ({ launch, evidence }) => {
    const { page } = await launch();
    const odd: [string, Record<string, unknown>][] = [
      ['Data de registro no ano 1', { registeredOn: '0001-01-01' }],
      ['Nome feito só de caractere invisível', { firstName: '\u200B' }],
      ['Nome só com pontuação', { firstName: '.' }],
      ['Nome com caractere nulo', { firstName: 'Ana\u0000Maria' }],
    ];
    const replies = await calls(page, odd.map(([, changes], i) => create(cpf(i), changes)), 1);
    const rows = odd.map(([name], i) => [name, replies[i]!.status === 201 ? 'Aceito' : `Recusado (HTTP ${replies[i]!.status})`]);
    await evidence.table({ title: 'Sem regra definida: decida se devem ser recusados', columns: ['Valor', 'Resultado'], rows });
    for (const [name, result] of rows) if (result === 'Aceito') evidence.note(`${name}: aceito.`);
    for (const reply of replies) expect(reply.status).toBeLessThan(500);
    await page.reload();
    await go(page, 'Pessoas');
    await expect(page.getByRole('row').nth(1)).toBeVisible();
    await evidence.shot(page, 'Como esses cadastros aparecem na lista');
  });

  test('importa 50 mil pessoas enquanto o usuário cadastra e busca', async ({ launch, evidence }) => {
    const { page } = await launch();
    const [started] = await calls(page, [{ method: 'POST', path: '/imports/sample' }], 1);
    const { id } = JSON.parse(started!.body) as Job;
    const start = Date.now();
    await go(page, 'Importações');
    await expect(page.getByRole('progressbar')).toBeVisible();
    await evidence.shot(page, 'Importação em andamento');
    const writes = await calls(page, Array.from({ length: 200 }, (_, i) => create(cnpj(i + 1, 'QASTRESS'))), 4);
    const searches = await calls(page, Array.from({ length: 100 }, () => ({ path: '/persons?search=maria silva&sort=name' })), 4);
    const during = (await read<Job>(page, `/jobs/${id}`)).status === 'running';
    const job = await finishedJob(page, id);
    const seconds = ((Date.now() - start) / 1000).toFixed(1);
    await evidence.table({
      title: `50 mil linhas em ${seconds} s`,
      columns: ['Operação', 'Respostas', 'Mediana', 'P95', 'Pior'],
      rows: [
        ['200 cadastros durante a importação', describe(writes), ...latency(writes)],
        ['100 buscas durante a importação', describe(searches), ...latency(searches)],
        ['Importação', `${job.succeeded} aceitas, ${job.rejected} recusadas`, '', '', ''],
      ],
    });
    if (!during) evidence.note('A importação terminou antes do fim das buscas: parte delas rodou com o banco ocioso.');
    expect(count(writes)).toEqual({ 201: 200 });
    expect(count(searches)).toEqual({ 200: 100 });
    expect(job).toMatchObject({ status: 'completed', total: 50_000, processed: 50_000 });
    expect(job.succeeded + job.rejected).toBe(50_000);
    expect((await read<Stats>(page, '/stats')).total).toBe(job.succeeded + 200);
    await go(page, 'Painel');
    // The dashboard must catch up by itself, without reopening the application.
    await expect(page.getByRole('link', { name: (job.succeeded + 200).toLocaleString('pt-BR') }).first()).toBeVisible();
    await evidence.shot(page, 'Painel após a importação');
    await go(page, 'Pessoas');
    await page.getByLabel('Buscar por nome ou documento').fill('jose silva');
    await expect(page.getByRole('button', { name: 'José Silva', exact: true }).first()).toBeVisible();
    await evidence.shot(page, 'Busca entre as 50 mil pessoas');
  });

  test('mede o tempo de importação por tamanho de arquivo', async ({ launch, evidence }) => {
    const { page } = await launch();
    const rows: (string | number)[][] = [];
    let next = 0;
    for (const lines of [1_000, 10_000, 50_000, 100_000]) {
      const csv = Array.from({ length: lines }, () => `0;${cpf(next++)};Maria;Souza;${knownPostalCodes[next % 10]}`).join('\n');
      const start = performance.now();
      const [started] = await calls(page, [{ method: 'POST', path: '/imports?fileName=medida.csv', body: csv }], 1);
      const { id } = JSON.parse(started!.body) as Job;
      let job: Job;
      do {
        await page.waitForTimeout(20);
        job = await read<Job>(page, `/jobs/${id}`);
      } while (job.status === 'running');
      const seconds = (performance.now() - start) / 1000;
      expect(job).toMatchObject({ status: 'completed', succeeded: lines, rejected: 0 });
      rows.push([lines.toLocaleString('pt-BR'), `${seconds.toFixed(1)} s`, Math.round(lines / seconds).toLocaleString('pt-BR')]);
    }
    const search = await calls(page, Array.from({ length: 50 }, (_, i) => ({ path: `/persons?search=${cpf(i * 3_000)}` })), 1);
    evidence.note(`Busca por CPF com ${next.toLocaleString('pt-BR')} pessoas no banco: ${latency(search).join(', ')} (mediana, P95, pior).`);
    await evidence.table({ title: 'Do envio do arquivo ao fim da importação', columns: ['Linhas', 'Tempo', 'Linhas por segundo'], rows });
  });

  test('queda no meio da importação não corrompe o banco', async ({ launch, evidence }) => {
    const first = await launch();
    const [started] = await calls(first.page, [{ method: 'POST', path: '/imports/sample' }], 1);
    const { id } = JSON.parse(started!.body) as Job;
    await expect.poll(async () => (await read<Job>(first.page, `/jobs/${id}`)).processed).toBeGreaterThan(0);
    const exited = new Promise((resolve) => first.app.process().once('exit', resolve));
    first.app.process().kill('SIGKILL');
    await exited;

    const { page } = await launch();
    const job = await read<Job>(page, `/jobs/${id}`);
    const { total } = await read<Stats>(page, '/stats');
    await evidence.table({
      title: 'Depois de derrubar o aplicativo e reabrir',
      columns: ['Situação', 'Processadas', 'Aceitas segundo a tarefa', 'Pessoas no banco'],
      rows: [[job.status, job.processed, job.succeeded, total]],
    });
    expect(job.status).toBe('interrupted');
    expect(job.processed).toBeLessThan(50_000);
    expect(total).toBe(job.succeeded);
    await go(page, 'Importações');
    await expect(page.getByRole('cell', { name: 'Interrompida' })).toBeVisible();
    await evidence.shot(page, 'Importação marcada como interrompida');
  });

  test('ViaCEP fora do ar não impede o cadastro, e a consulta se recupera', async ({ launch, postal, evidence }) => {
    const { page } = await launch();
    postal.down = true;
    await go(page, 'Pessoas');
    await register(page, { document: cpf(1), firstName: 'Sem', lastName: 'Internet', postalCode: '01001000' });
    await calls(page, knownPostalCodes.map((postalCode, i) => create(cpf(i + 10), { address: { postalCode, number: '', complement: '', street: '', district: '' } })), 4);
    const resolve = async () => {
      const [reply] = await calls(page, [{ method: 'POST', path: '/postal-codes/resolve' }], 1);
      return finishedJob(page, (JSON.parse(reply!.body) as Job).id);
    };
    const failed = await resolve();
    expect(failed.status).toBe('failed');
    expect(failed.message).toContain('ViaCEP não está respondendo');
    await go(page, 'Importações');
    await page.getByRole('link', { name: 'Consulta de CEPs' }).click();
    await expect(page.getByText('O ViaCEP não está respondendo.')).toBeVisible();
    await evidence.shot(page, 'Consulta interrompida com o ViaCEP fora do ar');

    postal.down = false;
    postal.requests = 0;
    expect(await resolve()).toMatchObject({ status: 'completed', succeeded: 10, rejected: 0 });
    expect(postal.requests).toBe(10);
    await go(page, 'Painel');
    await expect(page.getByRole('link', { name: 'RS' })).toBeVisible();
    await evidence.shot(page, 'Recuperado: todos os CEPs resolvidos');
  });

  test('clicar duas vezes seguidas em Salvar cria uma única pessoa', async ({ launch }) => {
    const { page } = await launch();
    await go(page, 'Pessoas');
    await page.getByRole('button', { name: 'Nova pessoa' }).click();
    await page.getByLabel('CPF').fill('52998224725');
    await page.getByLabel('Primeiro nome').fill('Clique');
    await page.getByLabel('Segundo nome').fill('Duplo');
    await page.getByLabel('CEP', { exact: true }).fill('01001000');
    const button = (await page.getByRole('button', { name: 'Salvar' }).boundingBox())!;
    const [x, y] = [button.x + button.width / 2, button.y + button.height / 2];
    await page.mouse.click(x, y);
    await page.waitForTimeout(60); // about as fast as a person can double-click
    await page.mouse.click(x, y, { clickCount: 2 });
    await expect(page.getByRole('row')).toHaveCount(2);
    await expect(page.getByRole('dialog')).toBeHidden();
  });
});
