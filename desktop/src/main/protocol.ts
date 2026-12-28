import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { net, protocol } from 'electron';
import type { Engine } from './engine';

const SCHEME = 'app';
export const APP_ORIGIN = `${SCHEME}://cadastro`;

const CONTENT_SECURITY_POLICY = [
  "default-src 'none'",
  "script-src 'self'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data:",
  "connect-src 'self'",
  "base-uri 'none'",
  "form-action 'none'",
].join('; ');

/** Includes the version: in development, the sources in src/renderer/api are served too. */
const API_PREFIX = '/api/v1/';

/** Writes to any path it is given, so only the main process may call it. */
export const BACKUP_PATH = `${API_PREFIX}database/backup`;

/**
 * API paths made only of plain segments. The engine decodes and cleans paths
 * before routing, so "%62ackup" or a double slash would name the backup route
 * without being equal to it. No route of the interface needs either.
 */
const PLAIN_PATH = /^(\/[\w.-]+)+$/;

/** Must run before the application is ready. */
export function registerScheme(): void {
  protocol.registerSchemesAsPrivileged([
    { scheme: SCHEME, privileges: { standard: true, secure: true, supportFetchAPI: true, stream: true } },
  ]);
}

/**
 * Serves the interface and forwards API calls to the engine from one origin. The
 * page needs no CORS and never sees the engine's address or token.
 */
export function serveApp(rendererDir: string, currentEngine: () => Engine | undefined, devServer?: string): void {
  protocol.handle(SCHEME, (request) => {
    const url = new URL(request.url);
    if (url.pathname.startsWith(API_PREFIX)) return forward(request, url, currentEngine());
    if (devServer) return net.fetch(devServer + url.pathname + url.search);
    return serveFile(rendererDir, url.pathname);
  });
}

async function forward(request: Request, url: URL, engine: Engine | undefined): Promise<Response> {
  if (!PLAIN_PATH.test(url.pathname) || url.pathname === BACKUP_PATH) return new Response(null, { status: 403 });
  const offline = () => Response.json({ title: 'O motor do aplicativo não está respondendo.' }, { status: 503 });
  if (!engine) return offline();

  const headers = new Headers();
  const contentType = request.headers.get('Content-Type');
  if (contentType) headers.set('Content-Type', contentType);
  try {
    return await engine.fetch(url.pathname + url.search, {
      method: request.method,
      headers,
      body: request.body,
      signal: request.signal,
      // Required by fetch to send a body as it is being read.
      duplex: 'half',
    } as RequestInit);
  } catch {
    return offline();
  }
}

async function serveFile(root: string, pathname: string): Promise<Response> {
  const file = path.join(root, pathname === '/' ? 'index.html' : decodeURIComponent(pathname));
  if (!file.startsWith(root + path.sep)) return new Response(null, { status: 404 });
  try {
    const response = await net.fetch(pathToFileURL(file).toString());
    const headers = new Headers(response.headers);
    headers.set('Content-Security-Policy', CONTENT_SECURITY_POLICY);
    headers.set('X-Content-Type-Options', 'nosniff');
    return new Response(response.body, { status: response.status, headers });
  } catch {
    return new Response(null, { status: 404 });
  }
}
