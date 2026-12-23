// The contract is described in engine/api/openapi.yaml.

export type PersonType = 'individual' | 'company';
export type PostalCodeStatus = 'pending' | 'resolved' | 'not_found' | 'failed';

export interface Location {
  state: string;
  city: string;
  district: string;
  street: string;
}

export interface Address extends Location {
  postalCode: string;
  number: string;
  complement: string;
  status: PostalCodeStatus;
}

export interface Person {
  id: number;
  type: PersonType;
  document: string;
  firstName: string;
  lastName: string;
  registeredOn: string;
  address: Address;
}

export interface PersonInput extends Omit<Person, 'id' | 'address'> {
  address: Omit<Address, 'state' | 'city' | 'status'>;
}

export interface Page<T> {
  items: T[];
  page: number;
  pageSize: number;
  total: number;
}

export type JobKind = 'import' | 'postal_codes';
export type JobStatus = 'running' | 'completed' | 'cancelled' | 'interrupted' | 'failed';

export interface Job {
  id: number;
  kind: JobKind;
  label: string;
  status: JobStatus;
  total: number;
  processed: number;
  succeeded: number;
  rejected: number;
  message: string;
  startedAt: string;
  finishedAt: string | null;
}

export interface JobError {
  line?: number;
  value: string;
  reason: string;
}

export interface Stats {
  total: number;
  individuals: number;
  companies: number;
  byStatus: Record<PostalCodeStatus, number>;
  byState: { state: string; count: number }[];
}

export interface DatabaseInfo {
  path: string;
  size: number;
}
