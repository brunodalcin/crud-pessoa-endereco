import { execFileSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';
import type { ElectronApplication, Page } from '@playwright/test';
import { expect, test } from './fixtures';

const go = (page: Page, name: string) => page.getByRole('navigation', { name: 'Principal' }).getByText(name).click();

async function register(page: Page, document: string, firstName: string) {
  await go(page, 'Pessoas');
  await page.getByRole('button', { name: 'Nova pessoa' }).click();
  await page.getByLabel('CPF').fill(document);
  await page.getByLabel('Primeiro nome').fill(firstName);
  await page.getByLabel('Segundo nome').fill('Silva');
  await page.getByLabel('CEP', { exact: true }).fill('01001000');
  await expect(page.getByRole('dialog').getByText('São Paulo/SP')).toBeVisible();
  await page.getByRole('button', { name: 'Salvar' }).click();
  await expect(page.getByRole('dialog')).toBeHidden();
}

/** Native dialogs cannot be clicked, so they answer with the given file. */
async function answerDialogs(app: ElectronApplication, file: string) {
  await app.evaluate(({ dialog }, filePath) => {
    dialog.showSaveDialog = () => Promise.resolve({ canceled: false, filePath });
    dialog.showOpenDialog = () => Promise.resolve({ canceled: false, filePaths: [filePath] });
  }, file);
}

test('registers, edits and deletes a person, keeping the data between runs', async ({ launch }) => {
  const first = await launch();
  await register(first.page, '52998224725', 'João');
  await expect(first.page.getByRole('cell', { name: '529.982.247-25' })).toBeVisible();
  await first.app.close();

  const { page } = await launch();
  await go(page, 'Pessoas');
  await page.getByRole('button', { name: 'João Silva', exact: true }).click();
  await page.getByLabel('Primeiro nome').fill('Joana');
  await page.getByRole('button', { name: 'Salvar' }).click();
  await page.getByRole('button', { name: 'Excluir Joana Silva' }).click();
  await page.getByRole('dialog').getByRole('button', { name: 'Excluir' }).click();
  await expect(page.getByText('Nenhuma pessoa cadastrada ainda.')).toBeVisible();
});

test('loads the sample, resolves its CEPs and exports the error report', async ({ launch, dataDir }) => {
  const { app, page } = await launch();
  await page.getByRole('link', { name: 'Dados de exemplo' }).click();
  await page.getByRole('button', { name: 'Carregar dados de exemplo' }).click();
  await expect(page.getByRole('progressbar')).toBeVisible();
  await expect(page.getByRole('cell', { name: 'Concluída' })).toBeVisible({ timeout: 45_000 });

  await go(page, 'Painel');
  await page.getByRole('button', { name: 'Consultar CEPs pendentes' }).click();
  await expect(page.getByRole('link', { name: 'SP' })).toBeVisible();

  await go(page, 'Importações');
  await page.getByRole('link', { name: 'pessoas-exemplo.csv' }).click();
  await expect(page.getByText('CPF inválido.').first()).toBeVisible();
  const report = path.join(dataDir, 'report.csv');
  await app.evaluate(({ session }, file) => {
    session.defaultSession.once('will-download', (_event, item) => item.setSavePath(file));
  }, report);
  await page.getByRole('link', { name: 'Exportar CSV' }).click();
  await expect.poll(() => readFile(report, 'utf8').catch(() => '')).toContain('linha;valor;motivo');
});

test('imports a file chosen by the user', async ({ launch, dataDir }) => {
  const { page } = await launch();
  const file = path.join(dataDir, 'people.csv');
  await writeFile(file, '0;52998224725;Ana;Souza;01001000\n0;123;Erro;Souza;01001000\n');
  await go(page, 'Importações');
  await page.getByLabel('Arquivo CSV').setInputFiles(file);
  await page.getByRole('link', { name: 'people.csv' }).click();
  await expect(page.getByRole('row', { name: '2 123 CPF inválido.' })).toBeVisible();

  const empty = path.join(dataDir, 'empty.csv');
  await writeFile(empty, '');
  await go(page, 'Importações');
  await page.getByLabel('Arquivo CSV').setInputFiles(empty);
  await page.getByRole('link', { name: 'empty.csv' }).click();
  await expect(page.getByText('O arquivo não tem registros para importar.')).toBeVisible();
});

test('restores a backup, and survives an invalid one', async ({ launch, dataDir }) => {
  const { app, page } = await launch();
  await register(page, '52998224725', 'João');
  await answerDialogs(app, path.join(dataDir, 'backup.db'));
  await go(page, 'Configurações');
  await page.getByRole('button', { name: 'Fazer backup' }).click();
  await expect(page.getByText('Backup salvo.')).toBeVisible();

  await register(page, '12345678909', 'Maria');
  const restore = async () => {
    await go(page, 'Configurações');
    await page.getByRole('button', { name: 'Restaurar backup' }).click();
    await page.getByRole('button', { name: 'Escolher backup' }).click();
  };
  const invalid = path.join(dataDir, 'invalid.db');
  await writeFile(invalid, '');
  await answerDialogs(app, invalid);
  await restore();
  await expect(page.getByText('Não foi possível restaurar este arquivo.')).toBeVisible();
  await go(page, 'Pessoas');
  await expect(page.getByRole('button', { name: 'Maria Silva', exact: true })).toBeVisible();

  await answerDialogs(app, path.join(dataDir, 'backup.db'));
  await restore();
  await expect(page.getByText('Backup restaurado.')).toBeVisible();
  await go(page, 'Pessoas');
  await expect(page.getByRole('button', { name: 'João Silva', exact: true })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Maria Silva', exact: true })).toBeHidden();
});

test('the page has no access to Node.js, to the outside or to the backup route', async ({ launch, dataDir }) => {
  const { page } = await launch();
  const stolen = path.join(dataDir, 'stolen.db');
  const result = await page.evaluate(async (file) => ({
    node: typeof (globalThis as { require?: unknown }).require,
    outside: await fetch('https://example.com').then(
      () => 'allowed',
      () => 'blocked',
    ),
    // The engine decodes the path and cleans it, so these all name the same route.
    backup: await Promise.all(
      ['database/backup', 'database/%62ackup', '%64atabase/backup', 'database//backup'].map(async (route) => {
        const response = await fetch(`/api/v1/${route}`, { method: 'POST', body: JSON.stringify({ path: file }) });
        return response.status;
      }),
    ),
  }), stolen);
  expect(result).toEqual({ node: 'undefined', outside: 'blocked', backup: [403, 403, 403, 403] });
  expect(existsSync(stolen)).toBe(false);
});

test('closing the window while it is still loading ends the application', async ({ launch }) => {
  const { app } = await launch();
  const ended = new Promise((resolve) => app.process().once('exit', resolve));
  await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows()[0]?.close());
  await ended;
});

test('ends, after a warning, when the engine crashes', async ({ launch, dataDir }) => {
  const { app } = await launch();
  const ended = new Promise((resolve) => app.process().once('exit', resolve));
  await app.evaluate(({ dialog }) => {
    dialog.showErrorBox = () => undefined;
  });
  killEngine(dataDir);
  await ended;
  // The next launch only opens a window if the previous one is really gone.
  await expect((await launch()).page.getByText('Nenhuma pessoa cadastrada')).toBeVisible();
});

function killEngine(dataDir: string) {
  if (process.platform === 'win32') {
    const filter = `$_.Name -eq 'engine.exe' -and $_.CommandLine -like '*${path.basename(dataDir)}*'`;
    const script = `Get-CimInstance Win32_Process | Where-Object { ${filter} } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }`;
    execFileSync('powershell', ['-NoProfile', '-Command', script]);
  } else {
    execFileSync('pkill', ['-9', '-f', `engine -database ${dataDir}`]);
  }
}
