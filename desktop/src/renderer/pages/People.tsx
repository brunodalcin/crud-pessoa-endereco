import { useEffect, useState } from 'react';
import { useSearchParams } from 'react-router';
import { useDeletePerson, usePeople, useStats } from '../api/queries';
import type { Person } from '../api/types';
import { Confirm } from '../components/Dialog';
import { Icon } from '../components/Icon';
import { Pagination } from '../components/Pagination';
import { postalCodeStatuses, PostalCodeStatusLabel } from '../components/Status';
import { useToast } from '../components/toast-context';
import { formatDate, formatDocument, formatPostalCode } from '../lib/format';
import { PersonForm } from './PersonForm';

const SEARCH_DELAY = 250;

type Sort = 'name' | 'registeredOn';

/** The filters live in the URL, so other pages can link to a filtered list. */
export function People() {
  const [params, setParams] = useSearchParams();
  const [editing, setEditing] = useState<Person>();
  const [deleting, setDeleting] = useState<Person>();
  const creating = params.has('nova');

  const update = (changes: Record<string, string>) =>
    setParams(
      (current) => {
        const next = new URLSearchParams(current);
        if (!('page' in changes)) next.delete('page');
        for (const [name, value] of Object.entries(changes)) {
          if (value) next.set(name, value);
          else next.delete(name);
        }
        return next;
      },
      { replace: true },
    );

  const query = new URLSearchParams(params);
  query.delete('nova');
  const { data, error, isPlaceholderData } = usePeople(query.toString());
  const states = useStats().data?.byState.map(({ state }) => state).sort() ?? [];
  const filtered = ['search', 'type', 'status', 'state'].some((name) => params.has(name));

  // Deleting the last person of the last page would leave an empty page behind.
  const page = data?.page ?? 1;
  const beyondTheEnd = data !== undefined && !isPlaceholderData && data.items.length === 0 && page > 1;
  useEffect(() => {
    if (!beyondTheEnd) return;
    setParams((current) => {
      const next = new URLSearchParams(current);
      next.set('page', String(page - 1));
      return next;
    }, { replace: true });
  }, [beyondTheEnd, page, setParams]);

  const sortBy = (sort: Sort) =>
    update({ sort, order: params.get('sort') === sort && params.get('order') !== 'desc' ? 'desc' : '' });
  const header = (sort: Sort, label: string) => {
    const active = params.get('sort') === sort;
    const descending = params.get('order') === 'desc';
    return (
      <th scope="col" aria-sort={active ? (descending ? 'descending' : 'ascending') : 'none'}>
        <button type="button" className="sort" onClick={() => sortBy(sort)}>
          {label} <span aria-hidden="true">{active ? (descending ? '↓' : '↑') : '↕'}</span>
        </button>
      </th>
    );
  };

  return (
    <>
      <header className="page-header">
        <h1>Pessoas</h1>
        <button type="button" className="primary" onClick={() => update({ nova: '1', page: params.get('page') ?? '' })}>
          <Icon name="plus" />
          Nova pessoa
        </button>
      </header>

      <div className="filters" role="search">
        <SearchBox value={params.get('search') ?? ''} onChange={(search) => update({ search })} />
        <select aria-label="Tipo" value={params.get('type') ?? ''} onChange={(e) => update({ type: e.target.value })}>
          <option value="">Todos os tipos</option>
          <option value="individual">Física</option>
          <option value="company">Jurídica</option>
        </select>
        <select
          aria-label="Situação do CEP"
          value={params.get('status') ?? ''}
          onChange={(e) => update({ status: e.target.value })}
        >
          <option value="">Todas as situações</option>
          {Object.entries(postalCodeStatuses).map(([value, { label }]) => (
            <option key={value} value={value}>
              {label}
            </option>
          ))}
        </select>
        <select aria-label="Estado" value={params.get('state') ?? ''} onChange={(e) => update({ state: e.target.value })}>
          <option value="">Todos os estados</option>
          {states.map((state) => (
            <option key={state}>{state}</option>
          ))}
        </select>
        {filtered && (
          <button type="button" onClick={() => update({ search: '', type: '', status: '', state: '' })}>
            Limpar filtros
          </button>
        )}
      </div>

      {error && <p className="empty">{error.message}</p>}
      {data?.total === 0 && (
        <p className="empty">
          {filtered ? 'Nenhuma pessoa corresponde aos filtros.' : 'Nenhuma pessoa cadastrada ainda.'}
        </p>
      )}
      {data !== undefined && data.total > 0 && (
        <>
          <div className="table-scroll">
            <table className="people">
              <thead>
                <tr>
                  {header('name', 'Nome')}
                  <th scope="col">Documento</th>
                  <th scope="col">Endereço</th>
                  <th scope="col">CEP</th>
                  {header('registeredOn', 'Registro')}
                  <th scope="col">
                    <span className="visually-hidden">Ações</span>
                  </th>
                </tr>
              </thead>
              <tbody>
                {data.items.map((person) => (
                  <tr key={person.id}>
                    <td>
                      <button type="button" className="link" onClick={() => setEditing(person)}>
                        {person.firstName} {person.lastName}
                      </button>
                    </td>
                    <td className="code">{formatDocument(person.document, person.type)}</td>
                    <td>
                      <AddressSummary person={person} />
                    </td>
                    <td className="code">{formatPostalCode(person.address.postalCode)}</td>
                    <td className="code">{formatDate(person.registeredOn)}</td>
                    <td>
                      <button
                        type="button"
                        className="link danger-text"
                        aria-label={`Excluir ${person.firstName} ${person.lastName}`}
                        onClick={() => setDeleting(person)}
                      >
                        Excluir
                      </button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <Pagination {...data} onChange={(next) => update({ page: String(next) })} />
        </>
      )}

      {(creating || editing) && (
        <PersonForm
          person={editing}
          onClose={() => {
            setEditing(undefined);
            if (creating) update({ nova: '', page: params.get('page') ?? '' });
          }}
        />
      )}
      {deleting && <DeletePerson person={deleting} onClose={() => setDeleting(undefined)} />}
    </>
  );
}

function AddressSummary({ person: { address } }: { person: Person }) {
  if (address.status !== 'resolved') return <PostalCodeStatusLabel status={address.status} />;
  const street = [address.street, address.number].filter(Boolean).join(', ');
  return (
    <>
      {address.city}/{address.state}
      {street && <small className="muted">{street}</small>}
    </>
  );
}

/** Waits for a pause in the typing before searching. */
function SearchBox({ value, onChange }: { value: string; onChange: (value: string) => void }) {
  const [text, setText] = useState(value);
  const [applied, setApplied] = useState(value);
  if (value !== applied) {
    // Changed from outside, for instance by "Limpar filtros".
    setApplied(value);
    setText(value);
  }

  useEffect(() => {
    if (text === applied) return;
    const timer = setTimeout(() => {
      setApplied(text);
      onChange(text);
    }, SEARCH_DELAY);
    return () => clearTimeout(timer);
  }, [text, applied, onChange]);

  return (
    <label className="search">
      <Icon name="search" />
      <input
        type="search"
        aria-label="Buscar por nome ou documento"
        placeholder="Nome, CPF ou CNPJ"
        value={text}
        onChange={(event) => setText(event.target.value)}
      />
    </label>
  );
}

function DeletePerson({ person, onClose }: { person: Person; onClose: () => void }) {
  const remove = useDeletePerson();
  const toast = useToast();
  return (
    <Confirm
      title="Excluir pessoa"
      action="Excluir"
      danger
      busy={remove.isPending}
      onClose={onClose}
      onConfirm={() =>
        remove.mutate(person.id, {
          onSuccess: () => {
            toast.success('Pessoa excluída.');
            onClose();
          },
          onError: toast.error,
        })
      }
    >
      {person.firstName} {person.lastName} e o endereço serão apagados. Não é possível desfazer.
    </Confirm>
  );
}
