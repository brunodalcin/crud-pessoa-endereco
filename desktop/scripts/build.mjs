// Builds the three parts of the application into dist/.
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import * as esbuild from 'esbuild';
import { build as buildRenderer } from 'vite';

const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)));

export function buildEngine() {
  const extension = process.platform === 'win32' ? '.exe' : '';
  execFileSync(
    'go',
    ['build', '-trimpath', '-ldflags=-s -w', '-o', path.join(root, 'dist/engine', `engine${extension}`), './cmd/engine'],
    { cwd: path.join(root, '../engine'), stdio: 'inherit', env: { ...process.env, CGO_ENABLED: '0' } },
  );
}

export async function buildMain() {
  await esbuild.build({
    absWorkingDir: root,
    entryPoints: ['src/main/main.ts', 'src/main/preload.ts'],
    outdir: 'dist/main',
    outExtension: { '.js': '.cjs' },
    bundle: true,
    platform: 'node',
    format: 'cjs',
    target: 'node22',
    external: ['electron'],
  });
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  buildEngine();
  await buildMain();
  await buildRenderer({ root: path.join(root, 'src/renderer'), configFile: path.join(root, 'vite.config.ts') });
}
