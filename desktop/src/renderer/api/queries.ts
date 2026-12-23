import {
  keepPreviousData,
  type QueryClient,
  queryOptions,
  useMutation,
  useQuery,
  useQueryClient,
} from '@tanstack/react-query';
import { useEffect } from 'react';
import { request } from './client';
import { followJobs } from './events';
import type { DatabaseInfo, Job, JobError, Location, Page, Person, PersonInput, Stats } from './types';

const jobsQuery = queryOptions({
  queryKey: ['jobs'],
  queryFn: ({ signal }) => request<Job[]>('/jobs', { signal }),
});

export const usePeople = (search: string) =>
  useQuery({
    queryKey: ['people', search],
    queryFn: ({ signal }) => request<Page<Person>>(`/persons?${search}`, { signal }),
    placeholderData: keepPreviousData,
  });

export const useStats = () =>
  useQuery({ queryKey: ['stats'], queryFn: ({ signal }) => request<Stats>('/stats', { signal }) });

export const useDatabaseInfo = () =>
  useQuery({ queryKey: ['database'], queryFn: ({ signal }) => request<DatabaseInfo>('/database', { signal }) });

export const useJobs = () => useQuery(jobsQuery);

export const useJobErrors = (id: number, page: number, rejected: number) =>
  useQuery({
    queryKey: ['job-errors', id, page, rejected],
    queryFn: ({ signal }) => request<Page<JobError>>(`/jobs/${id}/errors?page=${page}`, { signal }),
    placeholderData: keepPreviousData,
    enabled: rejected > 0,
  });

/** Looks a CEP up once it has eight digits. */
export const usePostalCode = (digits: string) =>
  useQuery({
    queryKey: ['postal-code', digits],
    queryFn: ({ signal }) => request<Location>(`/postal-codes/${digits}`, { signal }),
    enabled: digits.length === 8,
    staleTime: Infinity,
    retry: false,
  });

export function useSavePerson() {
  const client = useQueryClient();
  return useMutation({
    mutationFn: ({ id, input }: { id: number | undefined; input: PersonInput }) =>
      id === undefined
        ? request<Person>('/persons', { method: 'POST', body: input })
        : request<Person>(`/persons/${id}`, { method: 'PUT', body: input }),
    onSuccess: () => refreshPeople(client),
  });
}

export function useDeletePerson() {
  const client = useQueryClient();
  return useMutation({
    mutationFn: (id: number) => request(`/persons/${id}`, { method: 'DELETE' }),
    onSuccess: () => refreshPeople(client),
  });
}

const useStartJob = <Variables = void>(start: (variables: Variables) => Promise<Job>) => {
  const client = useQueryClient();
  return useMutation({ mutationFn: start, onSuccess: (job) => mergeJobs(client, [job]) });
};

export const useImportFile = () =>
  useStartJob((file: File) =>
    request<Job>(`/imports?fileName=${encodeURIComponent(file.name)}`, { method: 'POST', body: file }),
  );

export const useImportSample = () => useStartJob(() => request<Job>('/imports/sample', { method: 'POST' }));

export const useResolvePostalCodes = () =>
  useStartJob(() => request<Job>('/postal-codes/resolve', { method: 'POST' }));

export const useCancelJob = () =>
  useMutation({ mutationFn: (id: number) => request(`/jobs/${id}/cancel`, { method: 'POST' }) });

/** Keeps the cached jobs live, and refreshes the people whenever one ends. */
export function useJobEvents(): void {
  const client = useQueryClient();
  useEffect(() => {
    const controller = new AbortController();
    void followJobs((jobs) => mergeJobs(client, jobs), controller.signal);
    return () => controller.abort();
  }, [client]);
}

export function mergeJobs(client: QueryClient, changed: Job[]): void {
  const cached = client.getQueryData(jobsQuery.queryKey) ?? [];
  const byId = new Map(cached.map((job) => [job.id, job]));
  let someEnded = false;
  for (const job of changed) {
    const known = byId.get(job.id);
    // The response that starts a job may arrive after its first events.
    if (known && (known.status !== 'running' || known.processed > job.processed)) continue;
    if (known && job.status !== 'running') someEnded = true;
    byId.set(job.id, job);
  }
  client.setQueryData(jobsQuery.queryKey, [...byId.values()].sort((a, b) => b.id - a.id));
  if (someEnded) void refreshPeople(client);
}

function refreshPeople(client: QueryClient): Promise<unknown> {
  return Promise.all(['people', 'stats', 'database'].map((key) => client.invalidateQueries({ queryKey: [key] })));
}
