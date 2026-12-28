import { expect, test } from './fixtures';

// Depends on a public service, so it only runs when asked to.
test.skip(!process.env.CADASTRO_LIVE_VIACEP, 'Set CADASTRO_LIVE_VIACEP=1 to use the real ViaCEP.');
test.use({ viaCep: 'https://viacep.com.br' });

test('finds an address in the real ViaCEP', async ({ launch }, testInfo) => {
  const { page } = await launch();
  await page.getByRole('link', { name: 'Cadastrar pessoa' }).click();
  await page.getByLabel('CPF').fill('52998224725');
  await page.getByLabel('Primeiro nome').fill('João');
  await page.getByLabel('Segundo nome').fill('Silva');
  await page.getByLabel('CEP', { exact: true }).fill('01001000');
  await expect(page.getByRole('dialog').getByText('São Paulo/SP')).toBeVisible({ timeout: 40_000 });
  await expect(page.getByLabel('Logradouro')).toHaveValue('Praça da Sé');
  await page.screenshot({ path: testInfo.outputPath('form.png') });

  await page.getByRole('button', { name: 'Salvar' }).click();
  await expect(page.getByRole('cell', { name: 'São Paulo/SP Praça da Sé' })).toBeVisible();
  await page.screenshot({ path: testInfo.outputPath('people.png') });

  await page.getByRole('button', { name: 'Nova pessoa' }).click();
  await page.getByLabel('CEP', { exact: true }).fill('99999999');
  await expect(page.getByText('CEP não encontrado.')).toBeVisible({ timeout: 40_000 });
});
