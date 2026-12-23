import { NavLink, Route, Routes } from 'react-router';
import { useJobEvents, useJobs } from './api/queries';
import { type IconName, Icon } from './components/Icon';
import { Dashboard } from './pages/Dashboard';
import { ImportDetail } from './pages/ImportDetail';
import { Imports } from './pages/Imports';
import { People } from './pages/People';
import { Settings } from './pages/Settings';

const links: { to: string; label: string; icon: IconName }[] = [
  { to: '/', label: 'Painel', icon: 'dashboard' },
  { to: '/pessoas', label: 'Pessoas', icon: 'people' },
  { to: '/importacoes', label: 'Importações', icon: 'import' },
  { to: '/configuracoes', label: 'Configurações', icon: 'settings' },
];

export function App() {
  useJobEvents();
  const running = useJobs().data?.some((job) => job.status === 'running') ?? false;

  return (
    <div className="shell">
      <nav className="sidebar" aria-label="Principal">
        <p className="brand">Cadastro Local</p>
        {links.map(({ to, label, icon }) => (
          <NavLink key={to} to={to} end={to === '/'}>
            <Icon name={icon} />
            {label}
            {to === '/importacoes' && running && (
              <span className="pulse" role="img" aria-label="Tarefa em andamento" />
            )}
          </NavLink>
        ))}
      </nav>
      <main>
        <Routes>
          <Route index element={<Dashboard />} />
          <Route path="pessoas" element={<People />} />
          <Route path="importacoes" element={<Imports />} />
          <Route path="importacoes/:id" element={<ImportDetail />} />
          <Route path="configuracoes" element={<Settings />} />
        </Routes>
      </main>
    </div>
  );
}
