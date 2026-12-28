import { useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { useNavigate } from 'react-router';
import { useDatabaseInfo, useImportSample, useJobs, useStats } from '../api/queries';
import { Confirm } from '../components/Dialog';
import { useToast } from '../components/toast-context';
import { desktop } from '../lib/desktop';
import { formatSize } from '../lib/format';
import { applyTheme, savedTheme, type Theme } from '../lib/theme';

const themes: { value: Theme; label: string }[] = [
  { value: 'system', label: 'Igual ao sistema' },
  { value: 'light', label: 'Claro' },
  { value: 'dark', label: 'Escuro' },
];

export function Settings() {
  return (
    <>
      <h1>Configurações</h1>
      <Appearance />
      <Database />
      <Sample />
    </>
  );
}

function Appearance() {
  const [theme, setTheme] = useState(savedTheme);
  return (
    <section className="card">
      <fieldset className="choice">
        <legend>
          <h2>Aparência</h2>
        </legend>
        {themes.map(({ value, label }) => (
          <label key={value}>
            <input
              type="radio"
              name="theme"
              checked={theme === value}
              onChange={() => {
                applyTheme(value);
                setTheme(value);
              }}
            />
            {label}
          </label>
        ))}
      </fieldset>
    </section>
  );
}

function Database() {
  const { data } = useDatabaseInfo();
  const [confirming, setConfirming] = useState(false);
  const [busy, setBusy] = useState(false);
  const running = useJobs().data?.some((job) => job.status === 'running') ?? false;
  const client = useQueryClient();
  const toast = useToast();

  const run = async (action: () => Promise<boolean>, message: string, failure: string) => {
    setBusy(true);
    try {
      if (await action()) toast.success(message);
    } catch {
      toast.failure(failure);
    } finally {
      setBusy(false);
    }
  };
  const restore = async () => {
    setConfirming(false);
    await run(() => desktop().restore(), 'Backup restaurado.', 'Não foi possível restaurar este arquivo. Seus dados não mudaram.');
    await client.resetQueries(); // whatever is cached belongs to the previous database
  };

  return (
    <section className="card">
      <h2>Banco de dados</h2>
      <p>Seus dados ficam em um único arquivo, neste computador.</p>
      {data && (
        <p className="path">
          <code>{data.path}</code> <span className="muted">({formatSize(data.size)})</span>
        </p>
      )}
      <div className="actions">
        <button type="button" onClick={() => void desktop().openDataFolder()}>
          Abrir pasta
        </button>
        <button type="button" disabled={busy} onClick={() => void run(() => desktop().backup(), 'Backup salvo.', 'Não foi possível salvar o backup neste local.')}>
          Fazer backup
        </button>
        <button type="button" disabled={busy || running} onClick={() => setConfirming(true)}>
          Restaurar backup
        </button>
      </div>
      {confirming && (
        <Confirm
          title="Restaurar backup"
          action="Escolher backup"
          danger
          onConfirm={() => void restore()}
          onClose={() => setConfirming(false)}
        >
          Os dados atuais serão substituídos pelos do backup. Se ainda precisar deles, faça um backup antes.
        </Confirm>
      )}
    </section>
  );
}

function Sample() {
  const { data: stats } = useStats();
  const load = useImportSample();
  const navigate = useNavigate();
  const toast = useToast();
  const empty = stats?.total === 0;

  return (
    <section className="card">
      <h2>Dados de exemplo</h2>
      <p>
        50 mil pessoas fictícias, com alguns erros propositais para mostrar o relatório de importação.
        {stats && !empty && ' Disponível apenas enquanto o cadastro está vazio.'}
      </p>
      <button
        type="button"
        disabled={!empty || load.isPending}
        onClick={() => load.mutate(undefined, { onSuccess: () => void navigate('/importacoes'), onError: toast.error })}
      >
        Carregar dados de exemplo
      </button>
    </section>
  );
}
