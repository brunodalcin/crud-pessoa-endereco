import { writeFile } from 'node:fs/promises';
import path from 'node:path';
import { expect, test } from './fixtures';
import { cnpj, cpf, fillForm, go, register } from './helpers';

test.describe('1. Jornada completa', () => {
  test('cadastra, busca, edita e exclui pessoas, e os dados continuam após reabrir', async ({ launch, evidence }) => {
    const first = await launch();
    let page = first.page;
    await expect(page.getByRole('heading', { name: 'Nenhuma pessoa cadastrada' })).toBeVisible();
    await evidence.shot(page, 'Primeira abertura, cadastro vazio');

    await go(page, 'Pessoas');
    await page.getByRole('button', { name: 'Nova pessoa' }).click();
    await fillForm(page, { document: '52998224725', firstName: 'João', lastName: 'da Silva', postalCode: '01001000' });
    await expect(page.getByRole('dialog').getByText('São Paulo/SP')).toBeVisible();
    await evidence.shot(page, 'Formulário preenchido, com endereço vindo do CEP');
    await page.getByRole('button', { name: 'Salvar' }).click();
    await expect(page.getByText('Pessoa cadastrada.')).toBeVisible();

    await register(page, { type: 'Jurídica', document: cnpj(1234), firstName: 'Padaria', lastName: 'Central', postalCode: '20040002' });
    await register(page, { type: 'Jurídica', document: '12ABC34501DE35', firstName: 'Gráfica', lastName: 'Ipê', postalCode: '80010000' });
    await expect(page.getByRole('cell', { name: '12.ABC.345/01DE-35' })).toBeVisible();
    await evidence.shot(page, 'Lista com CPF, CNPJ numérico e CNPJ alfanumérico');

    await page.getByLabel('Buscar por nome ou documento').fill('joao');
    await expect(page.getByRole('row')).toHaveCount(2);
    await evidence.shot(page, 'Busca por "joao" encontra "João"');
    await page.getByRole('button', { name: 'Limpar filtros' }).click();
    await expect(page.getByRole('row')).toHaveCount(4);
    await page.getByLabel('Tipo').selectOption('company');
    await expect(page.getByRole('row')).toHaveCount(3);
    await page.getByRole('button', { name: 'Limpar filtros' }).click();

    await page.getByRole('button', { name: 'João da Silva', exact: true }).click();
    await page.getByLabel('Primeiro nome').fill('Joana');
    await page.getByRole('button', { name: 'Salvar' }).click();
    await expect(page.getByText('Alterações salvas.')).toBeVisible();
    await first.app.close();

    page = (await launch()).page;
    await go(page, 'Pessoas');
    await expect(page.getByRole('row')).toHaveCount(4);
    await expect(page.getByRole('button', { name: 'Joana da Silva', exact: true })).toBeVisible();
    await page.getByRole('button', { name: 'Excluir Joana da Silva' }).click();
    await evidence.shot(page, 'Confirmação de exclusão, depois de reabrir o aplicativo');
    await page.getByRole('dialog').getByRole('button', { name: 'Excluir' }).click();
    await expect(page.getByText('Pessoa excluída.')).toBeVisible();
    await expect(page.getByRole('row')).toHaveCount(3);
  });

  test('importa um CSV bagunçado e explica cada linha recusada', async ({ launch, dataDir, evidence }) => {
    const { page } = await launch();
    const lines: [text: string, reason: string | null][] = [
      [`0;${cpf(1)};José;Conceição;01001-000`, null],
      [`0; ${cpf(2)} ;  Ana   Maria ;Souza;01001000`, null],
      [`1;12.abc.345/01de-35;"Padaria ""Boa""; Filhos";Ltda;20040002`, null],
      ['', null],
      [`0;${cpf(1)};Repetido;NoArquivo;01001000`, 'Documento já cadastrado.'],
      ['0;11111111111;CPF;Repetido;01001000', 'CPF inválido.'],
      [`1;${cpf(3)};CPF;ComoCNPJ;01001000`, 'CNPJ inválido.'],
      [`2;${cpf(4)};Tipo;Errado;01001000`, 'Tipo de pessoa inválido.'],
      [`0;${cpf(5)};Sem;CEP;`, 'CEP inválido'],
      [`0;${cpf(6)};;SemNome;01001000`, 'Primeiro nome é obrigatório.'],
      [`0;${cpf(7)};Falta;Coluna`, 'Formato inválido'],
      [`0;${cpf(8)};Aspas";Soltas;01001000`, 'Formato inválido'],
      ['0;1;;;', 'CPF inválido. Primeiro nome é obrigatório. Segundo nome é obrigatório. CEP inválido'],
    ];
    const file = path.join(dataDir, 'baguncado.csv');
    // Windows-1252 with CRLF, as Excel writes it.
    await writeFile(file, Buffer.from(['tipo;documento;primeiro_nome;segundo_nome;cep', ...lines.map(([text]) => text)].join('\r\n'), 'latin1'));

    await go(page, 'Importações');
    await page.getByLabel('Arquivo CSV').setInputFiles(file);
    await page.getByRole('link', { name: 'baguncado.csv' }).click();
    for (const [index, [, reason]] of lines.entries()) {
      if (reason) await expect.soft(page.getByRole('row', { name: new RegExp(`^${index + 2} `) })).toContainText(reason);
    }
    await evidence.shot(page, 'Relatório da importação: linha e motivo de cada recusa');

    await go(page, 'Pessoas');
    await expect(page.getByRole('row')).toHaveCount(4);
    await expect(page.getByRole('button', { name: 'José Conceição', exact: true })).toBeVisible();
    await evidence.shot(page, 'As três linhas válidas entraram, com acentos corretos');
  });

  test('mostra painel, tema escuro e configurações', async ({ launch, evidence }) => {
    const { page } = await launch();
    await register(page, { document: cpf(1), firstName: 'Ana', lastName: 'Souza', postalCode: '01001000' });
    await register(page, { document: cpf(2), firstName: 'Bia', lastName: 'Lima', postalCode: '40020000' });
    await go(page, 'Painel');
    await expect(page.getByRole('link', { name: 'BA' })).toBeVisible();
    await evidence.shot(page, 'Painel com totais e estados');
    await go(page, 'Configurações');
    await page.getByLabel('Escuro').check();
    await evidence.shot(page, 'Configurações no tema escuro');
  });

  test('consulta um CEP no ViaCEP real', async ({ launch, evidence }) => {
    test.skip(!process.env.QA_VIACEP_REAL, 'Precisa de internet. Ative com QA_VIACEP_REAL=1.');
    const { page } = await launch({ realViaCep: true });
    await go(page, 'Pessoas');
    await page.getByRole('button', { name: 'Nova pessoa' }).click();
    await fillForm(page, { document: cpf(1), firstName: 'Teste', lastName: 'ViaCEP', postalCode: '01001000' });
    await expect(page.getByRole('dialog').getByText('São Paulo/SP')).toBeVisible({ timeout: 40_000 });
    await expect(page.getByLabel('Logradouro')).toHaveValue('Praça da Sé');
    await evidence.shot(page, 'Endereço devolvido pelo ViaCEP real');
    await page.getByRole('button', { name: 'Salvar' }).click();
    await expect(page.getByText('Pessoa cadastrada.')).toBeVisible();
  });
});
