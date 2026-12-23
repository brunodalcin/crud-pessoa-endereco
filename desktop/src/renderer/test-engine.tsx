import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { render } from '@testing-library/react';
import type { ReactNode } from 'react';
import { MemoryRouter } from 'react-router';
import { vi } from 'vitest';
import type { Job, Person } from './api/types';
import { ToastProvider } from './components/toast';

type Reply = { status?: number; body?: unknown };
type Routes = Record<string, (request: { search: URLSearchParams; body: unknown }) => Reply>;

/** Replaces the engine with canned replies, keyed by "METHOD /path". */
export function fakeEngine(routes: Routes): string[] {
  const calls: string[] = [];
  vi.stubGlobal('fetch', (input: string, init: RequestInit = {}) => {
    const { pathname, searchParams } = new URL(input, 'http://engine');
    const route = `${init.method ?? 'GET'} ${pathname.replace('/api/v1', '')}`;
    calls.push(route);
    const body: unknown = typeof init.body === 'string' ? JSON.parse(init.body) : init.body;
    const reply = routes[route]?.({ search: searchParams, body }) ?? { status: 404, body: { title: `No route: ${route}` } };
    return Promise.resolve(
      new Response(reply.body === undefined ? null : JSON.stringify(reply.body), { status: reply.status ?? 200 }),
    );
  });
  return calls;
}

export function renderPage(page: ReactNode, location = '/') {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  return render(
    <QueryClientProvider client={client}>
      <MemoryRouter initialEntries={[location]}>
        <ToastProvider>{page}</ToastProvider>
      </MemoryRouter>
    </QueryClientProvider>,
  );
}

export const person = (changes: Partial<Person> = {}): Person => ({
  id: 1,
  type: 'individual',
  document: '52998224725',
  firstName: 'João',
  lastName: 'Silva',
  registeredOn: '2026-01-31',
  address: {
    postalCode: '01001000',
    number: '10',
    complement: '',
    street: 'Praça da Sé',
    district: 'Sé',
    city: 'São Paulo',
    state: 'SP',
    status: 'resolved',
  },
  ...changes,
});

export const job = (changes: Partial<Job> = {}): Job => ({
  id: 1,
  kind: 'import',
  label: 'pessoas.csv',
  status: 'running',
  total: 100,
  processed: 10,
  succeeded: 10,
  rejected: 0,
  message: '',
  startedAt: '2026-01-31T12:00:00Z',
  finishedAt: null,
  ...changes,
});
