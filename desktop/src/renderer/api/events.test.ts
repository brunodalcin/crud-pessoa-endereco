import { QueryClient } from '@tanstack/react-query';
import { expect, test } from 'vitest';
import { job } from '../test-engine';
import { readEvents } from './events';
import { mergeJobs } from './queries';
import type { Job } from './types';

test('reads events split at any point, including inside a character', async () => {
  const text = `event: jobs\ndata: ${JSON.stringify([job({ label: 'ação.csv' })])}\n\n: alive\n\nevent: jobs\ndata: []\n\n`;
  const bytes = new TextEncoder().encode(text);
  const body = new ReadableStream<Uint8Array>({
    start(controller) {
      for (const byte of bytes) controller.enqueue(Uint8Array.of(byte));
      controller.close();
    },
  });

  const received: Job[][] = [];
  await readEvents(body, (jobs) => received.push(jobs));

  expect(received.map((jobs) => jobs.map(({ label }) => label))).toEqual([['ação.csv'], []]);
});

test('a late snapshot never moves a job backwards', () => {
  const client = new QueryClient();
  const status = () => client.getQueryData<Job[]>(['jobs'])?.map((item) => [item.status, item.processed]);

  mergeJobs(client, [job({ processed: 50 })]);
  mergeJobs(client, [job({ processed: 0 })]);
  expect(status()).toEqual([['running', 50]]);

  mergeJobs(client, [job({ status: 'completed', processed: 100 })]);
  mergeJobs(client, [job({ processed: 60 })]);
  expect(status()).toEqual([['completed', 100]]);
});
