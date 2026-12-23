import type { JobStatus, PostalCodeStatus } from '../api/types';
import { Icon, type IconName } from './Icon';

type Tone = 'good' | 'neutral' | 'warning' | 'critical';

interface Appearance {
  label: string;
  icon: IconName;
  tone: Tone;
}

export const postalCodeStatuses: Record<PostalCodeStatus, Appearance> = {
  resolved: { label: 'Resolvido', icon: 'check', tone: 'good' },
  pending: { label: 'Pendente', icon: 'clock', tone: 'neutral' },
  not_found: { label: 'Não encontrado', icon: 'missing', tone: 'critical' },
  failed: { label: 'Falhou', icon: 'alert', tone: 'warning' },
};

const jobStatuses: Record<JobStatus, Appearance> = {
  running: { label: 'Em andamento', icon: 'clock', tone: 'neutral' },
  completed: { label: 'Concluída', icon: 'check', tone: 'good' },
  cancelled: { label: 'Cancelada', icon: 'stop', tone: 'neutral' },
  interrupted: { label: 'Interrompida', icon: 'alert', tone: 'warning' },
  failed: { label: 'Falhou', icon: 'alert', tone: 'critical' },
};

function Status({ label, icon, tone }: Appearance) {
  return (
    <span className={`status ${tone}`}>
      <Icon name={icon} />
      {label}
    </span>
  );
}

export const PostalCodeStatusLabel = ({ status }: { status: PostalCodeStatus }) => (
  <Status {...postalCodeStatuses[status]} />
);

export const JobStatusLabel = ({ status }: { status: JobStatus }) => <Status {...jobStatuses[status]} />;
