import { expect, test } from './fixtures';
import { cnpj, cpf, fillForm, type FormData, go } from './helpers';

interface Case extends FormData {
  name: string;
  /** Part of the message the form must show; omitted when it must save. */
  error?: string;
  shot?: boolean;
}

const valid: FormData = { firstName: 'Maria', lastName: 'Souza', postalCode: '01001000' };
const cases: Case[] = [
  { name: 'CPF só com números', document: '52998224725', shot: true },
  { name: 'CPF com pontuação', document: '123.456.789-09' },
  { name: 'CPF já cadastrado', document: '52998224725', error: 'Documento já cadastrado.', shot: true },
  { name: 'CPF com dígito errado', document: '52998224724', error: 'CPF inválido.', shot: true },
  { name: 'CPF com números repetidos', document: '00000000000', error: 'CPF inválido.' },
  { name: 'CPF incompleto', document: '5299822', error: 'CPF inválido.' },
  { name: 'CPF com letras', document: 'ABCDEFGHIJK', error: 'CPF inválido.' },
  { name: 'CNPJ numérico', type: 'Jurídica', document: cnpj(77) },
  { name: 'CNPJ alfanumérico em minúsculas', type: 'Jurídica', document: '12.abc.345/01de-35', shot: true },
  { name: 'CNPJ com dígito errado', type: 'Jurídica', document: '12ABC34501DE36', error: 'CNPJ inválido.' },
  { name: 'Tudo em branco', document: '', firstName: '', lastName: '', postalCode: '', error: 'Primeiro nome é obrigatório.', shot: true },
  { name: 'Nome só com espaços', document: cpf(10), firstName: '    ', error: 'Primeiro nome é obrigatório.' },
  { name: 'Nome com 100 caracteres', document: cpf(11), firstName: 'Á'.repeat(100), shot: true },
  { name: 'Nome com 101 caracteres', document: cpf(12), firstName: 'Á'.repeat(101), error: 'no máximo 100 caracteres' },
  { name: 'Nome com apóstrofo e acento', document: cpf(13), firstName: 'Zoë', lastName: "D'Ávila Conceição" },
  { name: 'Nome com emoji e outros alfabetos', document: cpf(14), firstName: '李 🎉', lastName: 'Мария' },
  { name: 'Nome com HTML', document: cpf(15), firstName: '<img src=x onerror=alert(1)>', lastName: '<b>x</b>' },
  { name: 'Nome com SQL', document: cpf(16), firstName: "'); DROP TABLE persons;--", lastName: 'Silva' },
  { name: 'CEP com hífen', document: cpf(17), postalCode: '20040-002' },
  { name: 'CEP incompleto', document: cpf(18), postalCode: '0100100', error: 'CEP inválido' },
  { name: 'CEP que não existe', document: cpf(19), postalCode: '99999999', shot: true },
  { name: 'Data no futuro', document: cpf(21), date: '2999-12-31', error: 'não pode ser no futuro' },
  { name: 'Data em ano bissexto', document: cpf(20), date: '2024-02-29' },
];

test.describe('2. Cadastros diferentes', () => {
  test('aceita e recusa cada variação do formulário', async ({ launch, evidence }) => {
    const { page } = await launch();
    const rows: string[][] = [];
    await go(page, 'Pessoas');
    const dialog = page.getByRole('dialog');
    let saved = 0;
    for (const { name, error, shot, ...data } of cases) {
      await test.step(name, async () => {
        await page.getByRole('button', { name: 'Nova pessoa' }).click();
        await fillForm(page, { ...valid, ...data });
        if (data.postalCode === '99999999') await expect(dialog.getByText('CEP não encontrado.')).toBeVisible();
        if (shot && !error) await evidence.shot(page, name);
        await page.getByRole('button', { name: 'Salvar' }).click();
        const problem = dialog.locator('.field-error');
        const settled = error ? problem.first().waitFor({ timeout: 5_000 }) : dialog.waitFor({ state: 'hidden', timeout: 5_000 });
        await settled.catch(() => undefined);
        const messages = (await dialog.isVisible()) ? await problem.allTextContents() : [];
        const accepted = !(await dialog.isVisible());
        if (shot && error) await evidence.shot(page, name);
        const asExpected = error ? messages.join(' ').includes(error) : accepted;
        rows.push([name, error ? 'Recusar' : 'Aceitar', accepted ? 'Aceito' : `Recusado: ${messages.join(' ')}`, asExpected ? 'OK' : 'ERRO']);
        expect.soft(asExpected, `${name}: ${accepted ? 'aceito' : messages.join(' ')}`).toBe(true);
        if (accepted) saved++;
        else await page.getByRole('button', { name: 'Cancelar' }).click();
        await expect(dialog).toBeHidden();
      });
    }
    await evidence.table({ title: `${cases.length} variações preenchidas na tela`, columns: ['Cadastro', 'Esperado', 'Resultado', ''], rows });
    await expect(page.getByRole('row')).toHaveCount(saved + 1);
    await evidence.shot(page, 'Lista ao final: HTML e SQL aparecem como texto comum');
  });

  // What is on the screen is what the user believes to be sending.
  for (const { field, typed, shown, name } of [
    { name: 'um dígito a mais no CPF', field: 'CPF', typed: '529982247259', shown: '529.982.247-25' },
    { name: 'uma letra depois do CPF completo', field: 'CPF', typed: '52998224725a', shown: '529.982.247-25' },
    { name: 'um dígito a mais no CEP', field: 'CEP', typed: '010010009', shown: '01001-000' },
  ]) {
    test(`envia o valor que está na tela após digitar ${name}`, async ({ launch, evidence }) => {
      const { page } = await launch();
      await go(page, 'Pessoas');
      await page.getByRole('button', { name: 'Nova pessoa' }).click();
      await fillForm(page, { ...valid, document: '52998224725' });
      const input = page.getByRole('dialog').getByLabel(field, { exact: true });
      await input.fill('');
      await input.pressSequentially(typed);
      await expect(input).toHaveValue(shown);
      await page.getByRole('button', { name: 'Salvar' }).click();
      const problem = page.locator('.field-error');
      await problem.or(page.getByText('Pessoa cadastrada.')).first().waitFor();
      await evidence.shot(page, `Tela mostra "${shown}" depois de digitar "${typed}"`);
      expect(await problem.allTextContents(), `a tela mostra ${shown}, que é válido`).toEqual([]);
    });
  }
});
