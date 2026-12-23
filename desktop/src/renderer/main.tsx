import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { HashRouter } from 'react-router';
import { App } from './App';
import { ToastProvider } from './components/toast';
import { applyTheme, savedTheme } from './lib/theme';
import './styles.css';

applyTheme(savedTheme());

const client = new QueryClient({
  // The engine is local: "offline" says nothing about reaching it.
  defaultOptions: { queries: { networkMode: 'always', retry: 1 }, mutations: { networkMode: 'always' } },
});

const root = document.getElementById('root');
if (!root) throw new Error('Missing #root');
createRoot(root).render(
  <StrictMode>
    <QueryClientProvider client={client}>
      <HashRouter>
        <ToastProvider>
          <App />
        </ToastProvider>
      </HashRouter>
    </QueryClientProvider>
  </StrictMode>,
);
