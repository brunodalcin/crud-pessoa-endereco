import { defineConfig } from '@playwright/test';

/** Rotina de homologação: abre o aplicativo real, tira prints e gera um relatório em qa-report/. */
export default defineConfig({
  testDir: 'qa',
  outputDir: 'test-results/qa',
  timeout: 120_000,
  expect: { timeout: 15_000 },
  forbidOnly: Boolean(process.env.CI),
  // Stress and latency figures would disturb each other in parallel.
  workers: 1,
  reporter: [['list'], ['./qa/reporter.ts']],
  use: { trace: 'off' },
});
