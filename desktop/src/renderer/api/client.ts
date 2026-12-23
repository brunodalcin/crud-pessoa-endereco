const BASE = '/api/v1';

/** An error response of the engine. Its message is ready to show to the user. */
export class ApiError extends Error {
  constructor(
    message: string,
    readonly status: number,
    readonly fields: Record<string, string> = {},
  ) {
    super(message);
  }
}

export interface RequestOptions {
  method?: 'GET' | 'POST' | 'PUT' | 'DELETE';
  /** A Blob is sent as it is, anything else as JSON. */
  body?: unknown;
  signal?: AbortSignal;
}

export async function request<T = undefined>(path: string, options: RequestOptions = {}): Promise<T> {
  const { method = 'GET', body, signal } = options;
  const isFile = body instanceof Blob;
  const response = await fetch(BASE + path, {
    method,
    signal: signal ?? null,
    headers: body === undefined || isFile ? {} : { 'Content-Type': 'application/json' },
    body: body === undefined ? null : isFile ? body : JSON.stringify(body),
  });
  if (!response.ok) throw await toApiError(response);
  const text = await response.text();
  return (text ? JSON.parse(text) : undefined) as T;
}

export function url(path: string): string {
  return BASE + path;
}

async function toApiError(response: Response): Promise<ApiError> {
  try {
    const problem = (await response.json()) as { title: string; fields?: { field: string; message: string }[] };
    const fields = Object.fromEntries((problem.fields ?? []).map(({ field, message }) => [field, message]));
    return new ApiError(problem.title, response.status, fields);
  } catch {
    return new ApiError('Ocorreu um erro inesperado.', response.status);
  }
}
