import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { expect, test } from 'vitest';
import type { PersonInput } from '../api/types';
import { fakeEngine, person, renderPage } from '../test-engine';
import { People } from './People';

const listing = (...items: ReturnType<typeof person>[]) => ({
  body: { items, page: 1, pageSize: 25, total: items.length },
});
const stats = () => ({ body: { byState: [{ state: 'SP', count: 1 }] } });

test('searches after a pause and keeps the other filters', async () => {
  const searches: string[] = [];
  fakeEngine({
    'GET /stats': stats,
    'GET /persons': ({ search }) => {
      searches.push(search.toString());
      return listing(person());
    },
  });
  renderPage(<People />, '/pessoas?type=individual&page=3');
  await screen.findByText('529.982.247-25');

  await userEvent.type(screen.getByRole('searchbox'), 'joao');
  await waitFor(() => expect(searches).toHaveLength(2));

  // One request for the whole word, back on the first page.
  expect(searches).toEqual(['type=individual&page=3', 'type=individual&search=joao']);
});

test('clearing the filters also clears the search box', async () => {
  fakeEngine({ 'GET /stats': stats, 'GET /persons': () => listing() });
  renderPage(<People />, '/pessoas?search=abc');
  await screen.findByText('Nenhuma pessoa corresponde aos filtros.');

  await userEvent.click(screen.getByRole('button', { name: 'Limpar filtros' }));

  expect(screen.getByRole('searchbox')).toHaveValue('');
  expect(await screen.findByText('Nenhuma pessoa cadastrada ainda.')).toBeVisible();
});

test('registers a person with the address found by the CEP', async () => {
  let sent: PersonInput | undefined;
  fakeEngine({
    'GET /stats': stats,
    'GET /persons': () => listing(),
    'GET /postal-codes/01001000': () => ({
      body: { city: 'São Paulo', state: 'SP', street: 'Praça da Sé', district: 'Sé' },
    }),
    'POST /persons': ({ body }) => {
      sent = body as PersonInput;
      return { status: 201, body: person() };
    },
  });
  renderPage(<People />);
  await userEvent.click(screen.getByRole('button', { name: 'Nova pessoa' }));

  await userEvent.type(screen.getByLabelText('CPF'), '52998224725');
  await userEvent.type(screen.getByLabelText('Primeiro nome'), 'João');
  await userEvent.type(screen.getByLabelText('Segundo nome'), 'Silva');
  await userEvent.type(screen.getByLabelText('CEP'), '01001000');
  expect(await screen.findByText('São Paulo/SP')).toBeVisible();
  expect(screen.getByLabelText('Logradouro')).toHaveValue('Praça da Sé');
  expect(screen.getByLabelText('Logradouro')).toHaveAttribute('readonly');
  await userEvent.click(screen.getByRole('button', { name: 'Salvar' }));

  expect(await screen.findByText('Pessoa cadastrada.')).toBeVisible();
  expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
  expect(sent).toMatchObject({ type: 'individual', firstName: 'João', address: { street: '' } });
});

test('sends the document and the CEP that are on the screen', async () => {
  const sent: PersonInput[] = [];
  fakeEngine({
    'GET /stats': stats,
    'GET /persons': () => listing(),
    'GET /postal-codes/01001000': () => ({
      body: { city: 'São Paulo', state: 'SP', street: 'Praça da Sé', district: 'Sé' },
    }),
    'POST /persons': ({ body }) => {
      sent.push(body as PersonInput);
      return { status: 422, body: { title: 'Revise os campos.', fields: [] } };
    },
  });
  renderPage(<People />, '/pessoas?nova=1');

  await userEvent.type(screen.getByLabelText('CPF'), '52998224725' + '9a');
  await userEvent.type(screen.getByLabelText('CEP'), '01001000' + '9');
  expect(screen.getByLabelText('CPF')).toHaveValue('529.982.247-25');
  expect(await screen.findByText('São Paulo/SP')).toBeVisible();
  await userEvent.click(screen.getByRole('button', { name: 'Salvar' }));
  await waitFor(() => expect(sent).toHaveLength(1));
  expect(sent[0]).toMatchObject({ document: '529.982.247-25', address: { postalCode: '01001-000' } });

  // Pasted before choosing the type, which must not cut it short.
  await userEvent.clear(screen.getByLabelText('CPF'));
  await userEvent.click(screen.getByLabelText('CPF'));
  await userEvent.paste('12ABC34501DE35');
  await userEvent.click(screen.getByLabelText('Jurídica'));
  expect(screen.getByLabelText('CNPJ')).toHaveValue('12.ABC.345/01DE-35');
});

test('a double click saves only once', async () => {
  let saved = 0;
  fakeEngine({
    'GET /stats': stats,
    'GET /persons': () => listing(),
    'POST /persons': () => (++saved === 1 ? { status: 201, body: person() } : { status: 409, body: { title: 'Repetido.' } }),
  });
  renderPage(<People />, '/pessoas?nova=1');

  await userEvent.dblClick(screen.getByRole('button', { name: 'Salvar' }));

  expect(await screen.findByText('Pessoa cadastrada.')).toBeVisible();
  expect(saved).toBe(1);
});

test('changing the CEP drops the street of the previous one', async () => {
  const saved = person();
  fakeEngine({
    'GET /stats': stats,
    'GET /persons': () => listing({ ...saved, address: { ...saved.address, street: 'Praça da Sé', district: 'Sé' } }),
    'GET /postal-codes/01001000': () => ({
      body: { city: 'São Paulo', state: 'SP', street: 'Praça da Sé', district: 'Sé' },
    }),
    'GET /postal-codes/37795000': () => ({ body: { city: 'Andradas', state: 'MG', street: '', district: '' } }),
  });
  renderPage(<People />);
  await userEvent.click(await screen.findByRole('button', { name: 'João Silva' }));
  const postalCode = screen.getByLabelText('CEP');

  await userEvent.clear(postalCode);
  await userEvent.type(postalCode, '37795000');
  expect(await screen.findByText('Andradas/MG')).toBeVisible();
  expect(screen.getByLabelText('Logradouro')).toHaveValue('');
  expect(screen.getByLabelText('Bairro')).toHaveValue('');

  await userEvent.clear(postalCode);
  await userEvent.type(postalCode, '01001000');
  expect(screen.getByLabelText('Logradouro')).toHaveValue('Praça da Sé');
});

test('a CEP lookup that fails does not prevent saving', async () => {
  fakeEngine({
    'GET /stats': stats,
    'GET /persons': () => listing(person()),
    'GET /postal-codes/01001000': () => ({ status: 502, body: { title: 'O ViaCEP não respondeu.' } }),
    'PUT /persons/1': () => ({ body: person() }),
  });
  renderPage(<People />);
  await userEvent.click(await screen.findByRole('button', { name: 'João Silva' }));
  expect(await screen.findByText('O ViaCEP não respondeu.')).toBeVisible();

  await userEvent.click(screen.getByRole('button', { name: 'Salvar' }));
  expect(await screen.findByText('Alterações salvas.')).toBeVisible();
});

test('shows each problem next to its field', async () => {
  fakeEngine({
    'GET /stats': stats,
    'GET /persons': () => listing(),
    'POST /persons': () => ({
      status: 422,
      body: { title: 'Revise os campos.', fields: [{ field: 'document', message: 'CPF inválido.' }] },
    }),
  });
  renderPage(<People />, '/pessoas?nova=1');
  await userEvent.click(screen.getByRole('button', { name: 'Salvar' }));

  await waitFor(() => expect(screen.getByLabelText('CPF')).toHaveAccessibleDescription('CPF inválido.'));
  expect(screen.getByLabelText('CPF')).toBeInvalid();
});

test('asks before deleting', async () => {
  const calls = fakeEngine({
    'GET /stats': stats,
    'GET /persons': () => listing(person()),
    'DELETE /persons/1': () => ({ status: 200 }),
  });
  renderPage(<People />);
  await userEvent.click(await screen.findByRole('button', { name: 'Excluir João Silva' }));
  expect(calls).not.toContain('DELETE /persons/1');

  await userEvent.click(within(screen.getByRole('dialog')).getByRole('button', { name: 'Excluir' }));
  expect(await screen.findByText('Pessoa excluída.')).toBeVisible();
  expect(calls).toContain('DELETE /persons/1');
});
