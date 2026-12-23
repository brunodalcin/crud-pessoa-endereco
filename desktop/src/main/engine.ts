import { type ChildProcessWithoutNullStreams, spawn } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { once } from 'node:events';
import type { WriteStream } from 'node:fs';
import { createInterface } from 'node:readline';

const START_TIMEOUT = 20_000;
const STOP_TIMEOUT = 8_000;

export interface EngineOptions {
  binary: string;
  database: string;
  log: WriteStream;
  viaCep?: string;
  /** Called when the process ends without `stop` having been called. */
  onCrash: () => void;
}

/** The Go process that owns the database, reachable only with its token. */
export class Engine {
  private stopping = false;

  private constructor(
    private readonly child: ChildProcessWithoutNullStreams,
    private readonly origin: string,
    private readonly token: string,
  ) {}

  static async start(options: EngineOptions): Promise<Engine> {
    const token = randomBytes(32).toString('hex');
    const args = ['-database', options.database];
    if (options.viaCep) args.push('-viacep', options.viaCep);
    const child = spawn(options.binary, args, {
      env: { ...process.env, ENGINE_TOKEN: token },
      windowsHide: true,
    });
    child.stderr.pipe(options.log, { end: false });

    try {
      const port = await readPort(child);
      const engine = new Engine(child, `http://127.0.0.1:${port}`, token);
      child.once('exit', () => {
        if (!engine.stopping) options.onCrash();
      });
      return engine;
    } catch (error) {
      child.kill();
      throw error;
    }
  }

  fetch(path: string, init: RequestInit = {}): Promise<Response> {
    const headers = new Headers(init.headers);
    headers.set('Authorization', `Bearer ${this.token}`);
    return fetch(this.origin + path, { ...init, headers });
  }

  /** Closing its input asks the engine to finish; killing is the last resort. */
  async stop(): Promise<void> {
    if (this.stopping || this.child.exitCode !== null || this.child.signalCode !== null) return;
    this.stopping = true;
    const exited = once(this.child, 'exit');
    const timer = setTimeout(() => this.child.kill('SIGKILL'), STOP_TIMEOUT);
    this.child.stdin.end();
    await exited;
    clearTimeout(timer);
  }
}

function readPort(child: ChildProcessWithoutNullStreams): Promise<number> {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('The engine took too long to start.')), START_TIMEOUT);
    const fail = (reason: string) => {
      clearTimeout(timer);
      reject(new Error(reason));
    };
    child.once('error', (error) => fail(error.message));
    child.once('exit', (code) => fail(`The engine ended with code ${code ?? 'unknown'}.`));
    createInterface(child.stdout).once('line', (line) => {
      clearTimeout(timer);
      resolve((JSON.parse(line) as { port: number }).port);
    });
  });
}
