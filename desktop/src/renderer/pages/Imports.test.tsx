import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Route, Routes } from 'react-router';
import { expect, test } from 'vitest';
import { fakeEngine, job, renderPage } from '../test-engine';
import { ImportDetail } from './ImportDetail';
import { Imports } from './Imports';

test('uploads the chosen file and shows its progress', async () => {
  let fileName: string | null = null;
  fakeEngine({
    'GET /jobs': () => ({ body: [] }),
    'POST /imports': ({ search }) => {
      fileName = search.get('fileName');
      return { status: 202, body: job({ label: 'ação & reação.csv', processed: 1200, total: 50000, rejected: 3 }) };
    },
  });
  renderPage(<Imports />);

  await userEvent.upload(screen.getByLabelText('Arquivo CSV'), new File(['x'], 'ação & reação.csv'));

  expect(await screen.findByText('1.200 de 50.000, com 3 erros')).toBeVisible();
  expect(fileName).toBe('ação & reação.csv');
  // Only one import may run at a time, so there is nowhere to send another.
  expect(screen.queryByRole('button', { name: 'Escolher arquivo' })).not.toBeInTheDocument();
});

test('cancels a running job', async () => {
  const calls = fakeEngine({
    'GET /jobs': () => ({ body: [job({ id: 7 })] }),
    'POST /jobs/7/cancel': () => ({ status: 202 }),
  });
  renderPage(<Imports />);
  await userEvent.click(await screen.findByRole('button', { name: 'Cancelar' }));
  await waitFor(() => expect(calls).toContain('POST /jobs/7/cancel'));
});

test('reports each refused line of a finished import', async () => {
  fakeEngine({
    'GET /jobs': () => ({ body: [job({ id: 7, status: 'interrupted', processed: 60, rejected: 1 })] }),
    'GET /jobs/7/errors': () => ({
      body: { items: [{ line: 12, value: '12345678900', reason: 'CPF inválido.' }], page: 1, pageSize: 50, total: 1 },
    }),
  });
  renderPage(
    <Routes>
      <Route path="importacoes/:id" element={<ImportDetail />} />
    </Routes>,
    '/importacoes/7',
  );

  expect(await screen.findByRole('row', { name: '12 12345678900 CPF inválido.' })).toBeVisible();
  expect(screen.getByText(/é seguro repetir/)).toBeVisible();
  expect(screen.getByRole('link', { name: 'Exportar CSV' })).toHaveAttribute('href', '/api/v1/jobs/7/errors.csv');
});
