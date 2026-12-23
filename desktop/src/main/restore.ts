import { copyFile, rename, rm } from 'node:fs/promises';

const SIDE_FILES = ['-wal', '-shm'];

/**
 * Replaces the database with a backup. `reopen` starts the engine on the new
 * file, which validates it; if that fails, the previous database comes back.
 * The engine must be stopped.
 */
export async function replaceDatabase(database: string, backup: string, reopen: () => Promise<void>): Promise<void> {
  const previous = `${database}.previous`;
  const incoming = `${database}.incoming`;
  await copyFile(backup, incoming);
  await removeWithSideFiles(previous);
  await moveWithSideFiles(database, previous);
  await rename(incoming, database);
  try {
    await reopen();
  } catch (error) {
    await removeWithSideFiles(database);
    await moveWithSideFiles(previous, database);
    await reopen();
    throw error;
  }
  await removeWithSideFiles(previous);
}

async function moveWithSideFiles(from: string, to: string): Promise<void> {
  await rename(from, to);
  for (const suffix of SIDE_FILES) {
    await rename(from + suffix, to + suffix).catch(ignoreMissing);
  }
}

async function removeWithSideFiles(file: string): Promise<void> {
  for (const suffix of ['', ...SIDE_FILES]) await rm(file + suffix, { force: true });
}

function ignoreMissing(error: unknown): void {
  if ((error as NodeJS.ErrnoException).code !== 'ENOENT') throw error;
}
