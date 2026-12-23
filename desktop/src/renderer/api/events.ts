import type { Job } from './types';
import { url } from './client';

const RETRY_DELAY = 2000;

/**
 * Follows the job changes sent by the engine until the signal is aborted,
 * reconnecting when the stream drops. It reads the stream with fetch because
 * EventSource does not support custom protocols such as app://.
 */
export async function followJobs(onJobs: (jobs: Job[]) => void, signal: AbortSignal): Promise<void> {
  do {
    try {
      const response = await fetch(url('/jobs/events'), { signal });
      if (response.ok && response.body) await readEvents(response.body, onJobs);
    } catch {
      // The engine is restarting, or the page is closing. Try again below.
    }
    await new Promise((resolve) => setTimeout(resolve, RETRY_DELAY));
  } while (!signal.aborted);
}

export async function readEvents(body: ReadableStream<Uint8Array>, onJobs: (jobs: Job[]) => void): Promise<void> {
  const reader = body.getReader();
  const decoder = new TextDecoder();
  let buffer = '';
  for (;;) {
    const { done, value } = await reader.read();
    if (done) return;
    buffer += decoder.decode(value, { stream: true });
    const events = buffer.split('\n\n');
    buffer = events.pop() ?? '';
    for (const event of events) {
      const data = event.split('\n').find((line) => line.startsWith('data: '));
      if (data) onJobs(JSON.parse(data.slice('data: '.length)) as Job[]);
    }
  }
}
