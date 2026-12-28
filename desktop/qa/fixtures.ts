import { mkdtemp, rm } from 'node:fs/promises';
import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { _electron, type ElectronApplication, expect, type Page, test as base } from '@playwright/test';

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
export const knownPostalCodes = Object.keys(places);

/** Stand-in for ViaCEP that can be taken down in the middle of a test. */
export interface PostalService {
  url: string;
  down: boolean;
  requests: number;
}

export interface Table {
  title: string;
  columns: string[];
  rows: (string | number)[][];
}

interface Evidence {
  /** Takes a screenshot that goes to the report. */
  shot: (page: Page, caption: string) => Promise<void>;
  /** Adds a table of results to the report. */
  table: (table: Table) => Promise<void>;
  /** Adds something worth knowing that is not a failure. */
  note: (text: string) => void;
}

interface Fixtures {
  postal: PostalService;
  dataDir: string;
  launch: (options?: { realViaCep?: boolean }) => Promise<{ app: ElectronApplication; page: Page }>;
  evidence: Evidence;
}

export const test = base.extend<Fixtures>({
  postal: async ({}, use) => {
    const service: PostalService = { url: '', down: false, requests: 0 };
    const server = createServer((request, response) => {
      service.requests++;
      if (service.down) {
        response.writeHead(503).end();
        return;
      }
      const place = places[/\/ws\/(\d+)\//.exec(request.url ?? '')?.[1] ?? ''];
      response.end(
        JSON.stringify(
          place ? { localidade: place[0], uf: place[1], logradouro: 'Rua Central', bairro: 'Centro' } : { erro: 'true' },
        ),
      );
    });
    await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve));
    service.url = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
    await use(service);
    server.closeAllConnections();
    server.close();
  },

  // Every test has its own empty database: the user's data is never touched.
  dataDir: async ({}, use) => {
    const directory = await mkdtemp(path.join(tmpdir(), 'cadastro-qa-'));
    await use(directory);
    await rm(directory, { recursive: true, force: true, maxRetries: 5 });
  },

  launch: async ({ postal, dataDir }, use) => {
    const apps: ElectronApplication[] = [];
    await use(async ({ realViaCep = false } = {}) => {
      const app = await _electron.launch({
        args: ['.', '--force-device-scale-factor=2', ...(process.getuid?.() === 0 ? ['--no-sandbox'] : [])],
        env: {
          ...(process.env as Record<string, string>),
          CADASTRO_DATA_DIR: dataDir,
          CADASTRO_VIACEP_URL: realViaCep ? '' : postal.url,
        },
      });
      apps.push(app);
      return { app, page: await app.firstWindow() };
    });
    for (const app of apps) await app.close().catch(() => undefined);
  },

  evidence: async ({}, use, testInfo) => {
    await use({
      shot: async (page, caption) => {
        await testInfo.attach(caption, { body: await page.screenshot(), contentType: 'image/png' });
      },
      table: (table) => testInfo.attach('table', { body: JSON.stringify(table), contentType: 'application/json' }),
      note: (text) => {
        testInfo.annotations.push({ type: 'note', description: text });
      },
    });
  },
});

export { expect };
