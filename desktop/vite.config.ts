import react from '@vitejs/plugin-react';
import { defineConfig } from 'vitest/config';

export default defineConfig({
  root: 'src/renderer',
  plugins: [react()],
  build: { outDir: '../../dist/renderer', emptyOutDir: true },
  // The page is served from app://, so it needs to be told where the dev
  // server (and its reload socket) lives.
  server: { port: 5173, strictPort: true, ws: { protocol: 'ws', host: 'localhost', port: 5173 } },
  test: { root: 'src', environment: 'jsdom', setupFiles: './renderer/test-setup.ts' },
});
