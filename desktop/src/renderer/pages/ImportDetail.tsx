import { useState } from 'react';
import { Link, useParams } from 'react-router';
import { url } from '../api/client';
import { useJobErrors, useJobs } from '../api/queries';
import type { Job } from '../api/types';
import { JobProgress } from '../components/JobProgress';
import { Pagination } from '../components/Pagination';
import { JobStatusLabel } from '../components/Status';
import { formatDateTime, formatNumber } from '../lib/format';

const explanations: Partial<Record<Job['status'], string>> = {
  cancelled: 'O que já tinha sido salvo foi mantido.',
  interrupted: 'O aplicativo foi fechado antes do fim. O que já tinha sido salvo foi mantido, e é seguro repetir.',
};

export function ImportDetail() {
  const { id } = useParams();
  const { data: jobs } = useJobs();
  const job = jobs?.find((candidate) => String(candidate.id) === id);
  if (!jobs) return null;

  return (
    <>
      <p>
        <Link to="/importacoes">Voltar para importações</Link>
      </p>
      {job ? <Detail job={job} /> : <p className="empty">Esta tarefa não está mais no histórico recente.</p>}
    </>
  );
}

function Detail({ job }: { job: Job }) {
  const explanation = job.message || explanations[job.status];
  return (
    <>
      <h1>{job.label}</h1>
      <p>
        <JobStatusLabel status={job.status} /> <span className="muted">{formatDateTime(job.startedAt)}</span>
      </p>
      {explanation && <p>{explanation}</p>}
      {job.status === 'running' ? (
        <JobProgress job={job} />
      ) : (
        <dl className="totals">
          <div>
            <dt>Processados</dt>
            <dd>
              {formatNumber(job.processed)}
              {job.processed < job.total && <small> de {formatNumber(job.total)}</small>}
            </dd>
          </div>
          <div>
            <dt>Com sucesso</dt>
            <dd>{formatNumber(job.succeeded)}</dd>
          </div>
          <div>
            <dt>Erros</dt>
            <dd>{formatNumber(job.rejected)}</dd>
          </div>
        </dl>
      )}
      {job.rejected > 0 && <Errors job={job} />}
    </>
  );
}

function Errors({ job }: { job: Job }) {
  const [page, setPage] = useState(1);
  const { data } = useJobErrors(job.id, page, job.rejected);
  const fromFile = job.kind === 'import';

  return (
    <>
      <header className="page-header">
        <h2>Erros</h2>
        <a className="button" href={url(`/jobs/${job.id}/errors.csv`)} download>
          Exportar CSV
        </a>
      </header>
      {data && (
        <>
          <div className="table-scroll">
            <table>
              <thead>
                <tr>
                  {fromFile && (
                    <th scope="col" className="number">
                      Linha
                    </th>
                  )}
                  <th scope="col">{fromFile ? 'Documento' : 'CEP'}</th>
                  <th scope="col">Motivo</th>
                </tr>
              </thead>
              <tbody>
                {data.items.map((item, index) => (
                  <tr key={item.line ?? index}>
                    {fromFile && <td className="number">{item.line}</td>}
                    <td className="code clip">{item.value}</td>
                    <td>{item.reason}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <Pagination {...data} onChange={setPage} />
        </>
      )}
    </>
  );
}
