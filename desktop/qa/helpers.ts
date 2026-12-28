import { type Page } from '@playwright/test';
import { expect } from './fixtures';

export const go = (page: Page, name: string) =>
  page.getByRole('navigation', { name: 'Principal' }).getByText(name).click();

function checkDigit(base: string, top: number): string {
  let weight = 2;
  let sum = 0;
  for (const character of base.split('').reverse()) {
    sum += (character.charCodeAt(0) - 48) * weight;
    weight = weight === top ? 2 : weight + 1;
  }
  const rest = sum % 11;
  return String(rest < 2 ? 0 : 11 - rest);
}

/** Valid and distinct for every index. */
export function cpf(index: number): string {
  const base = String(100_000_000 + index);
  const first = base + checkDigit(base, 11);
  return first + checkDigit(first, 11);
}

export function cnpj(index: number, prefix = ''): string {
  const base = prefix + String(index).padStart(12 - prefix.length, '0');
  const first = base + checkDigit(base, 9);
  return first + checkDigit(first, 9);
}

export interface FormData {
  type?: 'Física' | 'Jurídica';
  document?: string;
  firstName?: string;
  lastName?: string;
  postalCode?: string;
  date?: string;
}

export async function fillForm(page: Page, data: FormData): Promise<void> {
  const dialog = page.getByRole('dialog');
  if (data.type) await dialog.getByLabel(data.type, { exact: true }).check();
  const document = dialog.getByLabel(data.type === 'Jurídica' ? 'CNPJ' : 'CPF');
  if (data.document !== undefined) await document.fill(data.document);
  if (data.firstName !== undefined) await dialog.getByLabel('Primeiro nome').fill(data.firstName);
  if (data.lastName !== undefined) await dialog.getByLabel('Segundo nome').fill(data.lastName);
  if (data.date !== undefined) await dialog.getByLabel('Data de registro').fill(data.date);
  if (data.postalCode !== undefined) await dialog.getByLabel('CEP', { exact: true }).fill(data.postalCode);
}

export async function register(page: Page, data: FormData): Promise<void> {
  await go(page, 'Pessoas');
  await page.getByRole('button', { name: 'Nova pessoa' }).click();
  await fillForm(page, data);
  await page.getByRole('button', { name: 'Salvar' }).click();
  await expect(page.getByRole('dialog')).toBeHidden();
}

export interface Call {
  method?: 'GET' | 'POST' | 'PUT' | 'DELETE';
  path: string;
  /** Sent as it is, so that it can also be malformed. */
  body?: string;
}
export interface Reply {
  status: number;
  ms: number;
  body: string;
}

/** Calls the engine the way the interface does, many requests at a time. */
export function calls(page: Page, list: Call[], concurrency: number): Promise<Reply[]> {
  return page.evaluate(
    async ([list, concurrency]) => {
      const replies: { status: number; ms: number; body: string }[] = [];
      let next = 0;
      const worker = async () => {
        for (let index = next++; index < list.length; index = next++) {
          const { method = 'GET', path, body } = list[index]!;
          const start = performance.now();
          const response = await fetch(`/api/v1${path}`, { method, body: body ?? null });
          const text = await response.text();
          replies[index] = { status: response.status, ms: performance.now() - start, body: text };
        }
      };
      await Promise.all(Array.from({ length: concurrency }, worker));
      return replies;
    },
    [list, concurrency] as const,
  );
}

export async function read<T>(page: Page, path: string): Promise<T> {
  const [reply] = await calls(page, [{ path }], 1);
  return JSON.parse(reply!.body) as T;
}

export const person = (document: string, changes: Record<string, unknown> = {}) => ({
  type: document.length === 11 ? 'individual' : 'company',
  document,
  firstName: 'Pessoa',
  lastName: `Teste ${document.slice(3, 9)}`,
  registeredOn: '2026-01-31',
  address: { postalCode: '01001000', number: '1', complement: '', street: '', district: '' },
  ...changes,
});

export function count(replies: Reply[]): Record<string, number> {
  const totals: Record<string, number> = {};
  for (const { status } of replies) totals[status] = (totals[status] ?? 0) + 1;
  return totals;
}

export function latency(replies: Reply[]): string[] {
  const sorted = replies.map(({ ms }) => ms).sort((a, b) => a - b);
  const at = (share: number) => `${Math.round(sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * share))]!)} ms`;
  return [at(0.5), at(0.95), at(1)];
}

export interface Job {
  id: number;
  status: string;
  total: number;
  processed: number;
  succeeded: number;
  rejected: number;
  message: string;
}

export async function finishedJob(page: Page, id: number): Promise<Job> {
  let job: Job | undefined;
  await expect
    .poll(async () => (job = await read<Job>(page, `/jobs/${id}`)).status, { timeout: 90_000 })
    .not.toBe('running');
  return job!;
}
