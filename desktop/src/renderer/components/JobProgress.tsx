import { useCancelJob } from '../api/queries';
import type { Job } from '../api/types';
import { formatNumber } from '../lib/format';
import { useToast } from './toast-context';

export function JobProgress({ job }: { job: Job }) {
  const cancel = useCancelJob();
  const toast = useToast();

  return (
    <section className="card job-progress" aria-label={job.label}>
      <header>
        <strong>{job.label}</strong>
        <button
          type="button"
          disabled={cancel.isPending || cancel.isSuccess}
          onClick={() => cancel.mutate(job.id, { onError: toast.error })}
        >
          Cancelar
        </button>
      </header>
      <progress aria-label="Progresso" max={job.total || 1} value={job.total ? job.processed : undefined} />
      <p>
        {job.total
          ? `${formatNumber(job.processed)} de ${formatNumber(job.total)}, com ${formatNumber(job.rejected)} erros`
          : 'Preparando…'}
      </p>
    </section>
  );
}
