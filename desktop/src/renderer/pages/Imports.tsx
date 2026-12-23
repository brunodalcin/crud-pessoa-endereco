import { type DragEvent, useRef, useState } from 'react';
import { Link } from 'react-router';
import { useImportFile, useJobs } from '../api/queries';
import { JobProgress } from '../components/JobProgress';
import { JobStatusLabel } from '../components/Status';
import { useToast } from '../components/toast-context';
import { formatDateTime, formatNumber } from '../lib/format';

export function Imports() {
  const { data: jobs = [], error } = useJobs();
  const running = jobs.filter((job) => job.status === 'running');
  const finished = jobs.filter((job) => job.status !== 'running');

  return (
    <>
      <h1>Importações</h1>
      {!running.some((job) => job.kind === 'import') && <FilePicker />}
      {running.map((job) => (
        <JobProgress key={job.id} job={job} />
      ))}

      <h2>Histórico</h2>
      {error && <p className="empty">{error.message}</p>}
      {finished.length === 0 ? (
        <p className="empty">As importações e consultas de CEP concluídas aparecem aqui.</p>
      ) : (
        <div className="table-scroll">
          <table>
            <thead>
              <tr>
                <th scope="col">Tarefa</th>
                <th scope="col">Situação</th>
                <th scope="col" className="number">
                  Com sucesso
                </th>
                <th scope="col" className="number">
                  Erros
                </th>
                <th scope="col">Início</th>
              </tr>
            </thead>
            <tbody>
              {finished.map((job) => (
                <tr key={job.id}>
                  <td>
                    <Link to={`/importacoes/${job.id}`}>{job.label}</Link>
                  </td>
                  <td>
                    <JobStatusLabel status={job.status} />
                  </td>
                  <td className="number">{formatNumber(job.succeeded)}</td>
                  <td className="number">{formatNumber(job.rejected)}</td>
                  <td className="code">{formatDateTime(job.startedAt)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </>
  );
}

function FilePicker() {
  const input = useRef<HTMLInputElement>(null);
  const [dragging, setDragging] = useState(false);
  const upload = useImportFile();
  const toast = useToast();
  const send = (file: File | undefined) => {
    if (file) upload.mutate(file, { onError: toast.error });
  };
  const drop = (event: DragEvent) => {
    event.preventDefault();
    setDragging(false);
    send(event.dataTransfer.files[0]);
  };

  return (
    <section
      className={`drop-zone ${dragging ? 'dragging' : ''}`}
      aria-label="Enviar arquivo"
      onDragOver={(event) => {
        event.preventDefault();
        setDragging(true);
      }}
      onDragLeave={() => setDragging(false)}
      onDrop={drop}
    >
      <p>
        <strong>Arraste um arquivo CSV para cá</strong>
      </p>
      <button type="button" className="primary" disabled={upload.isPending} onClick={() => input.current?.click()}>
        Escolher arquivo
      </button>
      <input
        ref={input}
        hidden
        type="file"
        accept=".csv,.txt"
        aria-label="Arquivo CSV"
        onChange={(event) => {
          send(event.target.files?.[0]);
          event.target.value = ''; // allows choosing the same file again
        }}
      />
      <p className="muted">
        Uma pessoa por linha: <code>tipo;documento;primeiro nome;segundo nome;CEP</code>. O tipo é 0 para física e 1
        para jurídica.
      </p>
    </section>
  );
}
