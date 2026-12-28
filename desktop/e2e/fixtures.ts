import { mkdtemp, rm } from 'node:fs/promises';
import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { _electron, type ElectronApplication, type Page, test as base } from '@playwright/test';

const places: Record<string, [city: string, state: string]> = {
  '01001000': ['São Paulo', 'SP'],
  '01310930': ['São Paulo', 'SP'],
  '20040002': ['Rio de Janeiro', 'RJ'],
  '30140071': ['Belo Horizonte', 'MG'],
  '40020000': ['Salvador', 'BA'],
  '50030000': ['Recife', 'PE'],
  '70040900': ['Brasília', 'DF'],
  '80010000': ['Curitiba', 'PR'],
  '88010000': ['Florianópolis', 'SC'],
  '90010150': ['Porto Alegre', 'RS'],
};

const installed = process.env.CADASTRO_EXECUTABLE;

interface Fixtures {
  viaCep: string;
  dataDir: string;
  /** Opens the real application over the test's own data. May be called again. */
  launch: () => Promise<{ app: ElectronApplication; page: Page }>;
}

export const test = base.extend<Fixtures>({
  viaCep: async ({}, use) => {
    const server = createServer((request, response) => {
      const place = places[/\/ws\/(\d+)\//.exec(request.url ?? '')?.[1] ?? ''];
      response.end(
        JSON.stringify(
          place ? { localidade: place[0], uf: place[1], logradouro: 'Rua Central', bairro: 'Centro' } : { erro: 'true' },
        ),
      );
    });
    await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
    await use(`http://127.0.0.1:${(server.address() as AddressInfo).port}`);
    server.closeAllConnections();
    server.close();
  },

  dataDir: async ({}, use) => {
    const directory = await mkdtemp(path.join(tmpdir(), 'cadastro-e2e-'));
    await use(directory);
    await rm(directory, { recursive: true, force: true, maxRetries: 5 });
  },

  launch: async ({ viaCep, dataDir }, use) => {
    const apps: ElectronApplication[] = [];
    await use(async () => {
      const app = await _electron.launch({
        // The installed application when its path is given, or else the local build.
        ...(installed && { executablePath: installed }),
        // The sandbox of Chromium does not run as root, as in most containers.
        args: [...(installed ? [] : ['.']), ...(process.getuid?.() === 0 ? ['--no-sandbox'] : [])],
        env: { ...(process.env as Record<string, string>), CADASTRO_DATA_DIR: dataDir, CADASTRO_VIACEP_URL: viaCep },
      });
      apps.push(app);
      return { app, page: await app.firstWindow() };
    });
    for (const app of apps) await app.close().catch(() => undefined);
  },
});

export { expect } from '@playwright/test';
