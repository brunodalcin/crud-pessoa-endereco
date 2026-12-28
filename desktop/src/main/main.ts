import { createWriteStream, mkdirSync } from 'node:fs';
import path from 'node:path';
import { app, BrowserWindow, dialog, ipcMain, type IpcMainInvokeEvent, nativeTheme, session, shell } from 'electron';
import { channels } from '../shared/desktop';
import { Engine } from './engine';
import { APP_ORIGIN, BACKUP_PATH, registerScheme, serveApp } from './protocol';
import { replaceDatabase } from './restore';

const databaseFilter = [{ name: 'Backup do Cadastro Local', extensions: ['db'] }];

// Lets a test (or a second profile) keep its data apart.
if (process.env.CADASTRO_DATA_DIR) app.setPath('userData', process.env.CADASTRO_DATA_DIR);
const dataDir = app.getPath('userData');
const database = path.join(dataDir, 'cadastro.db');

// The interface is in Portuguese whatever the system language is, and native
// controls such as the date picker have to agree with it.
app.commandLine.appendSwitch('lang', 'pt-BR');

let engine: Engine | undefined;
let window: BrowserWindow | undefined;

if (app.requestSingleInstanceLock()) {
  registerScheme();
  app.on('second-instance', () => {
    if (window?.isMinimized()) window.restore();
    window?.focus();
  });
  app.on('window-all-closed', () => app.quit());
  app.on('will-quit', (event) => {
    if (!engine) return;
    const running = engine;
    engine = undefined;
    event.preventDefault();
    // Quitting again while this event is being emitted would be ignored, and
    // stop() ends at once when the engine has crashed.
    void running.stop().finally(() => setImmediate(() => app.quit()));
  });
  void app.whenReady().then(main).catch(fatal);
} else {
  app.quit();
}

async function main(): Promise<void> {
  // The spell checker downloads dictionaries as soon as it can, and this
  // application only goes online to look CEPs up.
  session.defaultSession.setSpellCheckerLanguages([]);
  session.defaultSession.setSpellCheckerEnabled(false);

  mkdirSync(dataDir, { recursive: true });
  await startEngine();
  serveApp(path.join(app.getAppPath(), 'dist/renderer'), () => engine, developmentServer());
  session.defaultSession.setPermissionRequestHandler((_contents, _permission, callback) => callback(false));

  handle(channels.backup, backup);
  handle(channels.restore, restore);
  handle(channels.openDataFolder, () => shell.showItemInFolder(database));
  await openWindow();
}

async function startEngine(): Promise<void> {
  const root = app.isPackaged ? process.resourcesPath : path.join(app.getAppPath(), 'dist');
  engine = await Engine.start({
    binary: path.join(root, 'engine', process.platform === 'win32' ? 'engine.exe' : 'engine'),
    database,
    log: createWriteStream(path.join(dataDir, 'engine.log')),
    viaCep: process.env.CADASTRO_VIACEP_URL,
    onCrash: () => fatal(new Error('O motor do aplicativo parou de funcionar.')),
  });
}

async function openWindow(): Promise<void> {
  const created = new BrowserWindow({
    width: 1200,
    height: 800,
    minWidth: 900,
    minHeight: 600,
    show: false,
    autoHideMenuBar: true,
    backgroundColor: nativeTheme.shouldUseDarkColors ? '#0f1216' : '#f5f6f8',
    webPreferences: {
      preload: path.join(app.getAppPath(), 'dist/main/preload.cjs'),
      contextIsolation: true,
      sandbox: true,
      nodeIntegration: false,
      spellcheck: false,
    },
  });
  window = created;
  created.once('ready-to-show', () => created.show());
  // The interface has no external links: nothing may open or navigate away.
  created.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  created.webContents.on('will-navigate', (event) => {
    if (!event.url.startsWith(`${APP_ORIGIN}/`)) event.preventDefault();
  });
  let closing = false;
  created.once('close', () => {
    closing = true;
  });
  await created.loadURL(`${APP_ORIGIN}/`).catch((error: unknown) => {
    // Closing the window while it loads also rejects, and is not a failure.
    if (!closing) throw error;
  });
}

/** Registers an IPC handler that only our own page can call. */
function handle(channel: string, action: () => unknown): void {
  ipcMain.handle(channel, (event: IpcMainInvokeEvent) => {
    if (!event.senderFrame?.url.startsWith(`${APP_ORIGIN}/`)) throw new Error('Unexpected caller.');
    return action();
  });
}

async function backup(): Promise<boolean> {
  const today = new Date().toLocaleDateString('sv-SE'); // yyyy-mm-dd, local time
  const { canceled, filePath } = await dialog.showSaveDialog({
    title: 'Salvar backup',
    defaultPath: path.join(app.getPath('documents'), `cadastro-local-${today}.db`),
    filters: databaseFilter,
  });
  if (canceled || !engine) return false;
  const response = await engine.fetch(BACKUP_PATH, { method: 'POST', body: JSON.stringify({ path: filePath }) });
  if (!response.ok) throw new Error(`Backup failed with HTTP ${response.status}.`);
  return true;
}

async function restore(): Promise<boolean> {
  const { canceled, filePaths } = await dialog.showOpenDialog({
    title: 'Restaurar backup',
    filters: databaseFilter,
    properties: ['openFile'],
  });
  const [chosen] = filePaths;
  if (canceled || !chosen || !engine) return false;
  const running = engine;
  engine = undefined;
  await running.stop();
  try {
    await replaceDatabase(database, chosen, startEngine);
  } catch (error) {
    // replaceDatabase brings the engine back whenever it had swapped the files.
    // eslint-disable-next-line @typescript-eslint/no-unnecessary-condition -- startEngine assigns it
    if (!engine) await startEngine();
    throw error;
  }
  return true;
}

function developmentServer(): string | undefined {
  return app.isPackaged ? undefined : process.env.CADASTRO_DEV_SERVER;
}

function fatal(error: unknown): void {
  dialog.showErrorBox(
    'Cadastro Local',
    `${error instanceof Error ? error.message : String(error)}\n\nDetalhes em ${path.join(dataDir, 'engine.log')}`,
  );
  app.quit();
}
