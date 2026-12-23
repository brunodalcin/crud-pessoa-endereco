// Runs the application with live reload of the interface.
import { spawn } from 'node:child_process';
import electron from 'electron';
import { createServer } from 'vite';
import { buildEngine, buildMain } from './build.mjs';

buildEngine();
await buildMain();
const server = await createServer();
await server.listen();

const app = spawn(electron, ['.', ...process.argv.slice(2)], {
  stdio: 'inherit',
  env: { ...process.env, CADASTRO_DEV_SERVER: 'http://localhost:5173' },
});
app.on('exit', async (code) => {
  await server.close();
  process.exit(code ?? 0);
});
