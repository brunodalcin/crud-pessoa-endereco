/** What the interface can ask the operating system to do, through the preload. */
export interface DesktopApi {
  /** Asks where to save, and returns false when the user gives up. */
  backup: () => Promise<boolean>;
  /** Asks for a backup and replaces the database with it. Same return value. */
  restore: () => Promise<boolean>;
  openDataFolder: () => Promise<void>;
}

export const channels = {
  backup: 'database:backup',
  restore: 'database:restore',
  openDataFolder: 'database:open-folder',
} as const satisfies Record<keyof DesktopApi, string>;
