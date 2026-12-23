import { contextBridge, ipcRenderer } from 'electron';
import { channels, type DesktopApi } from '../shared/desktop';

const desktop: DesktopApi = {
  backup: () => ipcRenderer.invoke(channels.backup) as Promise<boolean>,
  restore: () => ipcRenderer.invoke(channels.restore) as Promise<boolean>,
  openDataFolder: () => ipcRenderer.invoke(channels.openDataFolder) as Promise<void>,
};

contextBridge.exposeInMainWorld('desktop', desktop);
