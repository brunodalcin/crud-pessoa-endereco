import { Link } from 'react-router';
import { useJobs, useResolvePostalCodes, useStats } from '../api/queries';
import type { PostalCodeStatus, Stats } from '../api/types';
import { JobProgress } from '../components/JobProgress';
import { PostalCodeStatusLabel } from '../components/Status';
import { useToast } from '../components/toast-context';
import { formatNumber, formatShare } from '../lib/format';

const statusOrder: PostalCodeStatus[] = ['resolved', 'pending', 'failed', 'not_found'];

export function Dashboard() {
  const { data: stats, error } = useStats();
  if (error) return <p className="empty">{error.message}</p>;
  if (!stats) return null;

  if (stats.total === 0) {
    return (
      <div className="empty">
        <h1>Nenhuma pessoa cadastrada</h1>
        <p>Cadastre a primeira, importe um arquivo CSV ou carregue 50 mil registros fictícios para experimentar.</p>
        <div className="actions">
          <Link className="button primary" to="/pessoas?nova=1">
            Cadastrar pessoa
          </Link>
          <Link className="button" to="/importacoes">
            Importar CSV
          </Link>
          <Link className="button" to="/configuracoes">
            Dados de exemplo
          </Link>
        </div>
      </div>
    );
  }

  return (
    <>
      <h1>Painel</h1>
      <dl className="totals">
        <Total label="Pessoas" value={stats.total} to="/pessoas" />
        <Total label="Físicas" value={stats.individuals} to="/pessoas?type=individual" />
        <Total label="Jurídicas" value={stats.companies} to="/pessoas?type=company" />
      </dl>
      <div className="columns">
        <PostalCodes stats={stats} />
        <States stats={stats} />
      </div>
    </>
  );
}

function Total({ label, value, to }: { label: string; value: number; to: string }) {
  return (
    <div>
      <dt>{label}</dt>
      <dd>
        <Link to={to}>{formatNumber(value)}</Link>
      </dd>
    </div>
  );
}

function PostalCodes({ stats }: { stats: Stats }) {
  const latest = useJobs().data?.find((job) => job.kind === 'postal_codes');
  const running = latest?.status === 'running' ? latest : undefined;
  const resolve = useResolvePostalCodes();
  const toast = useToast();
  const waiting = stats.byStatus.pending + stats.byStatus.failed;

  return (
    <section className="card">
      <h2>Endereços por situação do CEP</h2>
      <table className="summary">
        <tbody>
          {statusOrder.map((status) => (
            <tr key={status}>
              <th scope="row">
                <Link to={`/pessoas?status=${status}`}>
                  <PostalCodeStatusLabel status={status} />
                </Link>
              </th>
              <td>{formatNumber(stats.byStatus[status])}</td>
              <td className="muted">{formatShare(stats.byStatus[status], stats.total)}</td>
            </tr>
          ))}
        </tbody>
      </table>
      {running ? (
        <JobProgress job={running} />
      ) : (
        waiting > 0 && (
          <>
            {latest?.status === 'failed' && (
              <p className="field-error" role="alert">
                {latest.message}
              </p>
            )}
            <p className="muted">Cada CEP é consultado uma única vez no ViaCEP, mesmo que se repita.</p>
            <button
              type="button"
              className="primary"
              disabled={resolve.isPending}
              onClick={() => resolve.mutate(undefined, { onError: toast.error })}
            >
              Consultar CEPs pendentes
            </button>
          </>
        )
      )}
    </section>
  );
}

/** One bar per state, with the exact value beside it: the chart is its own table. */
function States({ stats }: { stats: Stats }) {
  const largest = stats.byState[0]?.count ?? 1;
  return (
    <section className="card">
      <h2>Pessoas por estado</h2>
      {stats.byState.length === 0 ? (
        <p className="muted">Os estados aparecem depois que os CEPs são consultados.</p>
      ) : (
        <table className="bars">
          <tbody>
            {stats.byState.map(({ state, count }) => (
              <tr key={state} title={`${state}: ${formatNumber(count)} (${formatShare(count, stats.total)} do total)`}>
                <th scope="row">
                  <Link to={`/pessoas?state=${state}`}>{state}</Link>
                </th>
                <td className="track">
                  <span className="bar" style={{ width: `${(count / largest) * 100}%` }} />
                </td>
                <td>{formatNumber(count)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </section>
  );
}
