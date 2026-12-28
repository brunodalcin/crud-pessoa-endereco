import { copyFile, open, rename, rm } from 'node:fs/promises';

const SIDE_FILES = ['-wal', '-shm'];

/** Where SQLite keeps the number that the engine marks its files with ("CADL"). */
const APPLICATION_ID_OFFSET = 68;
const APPLICATION_ID = 0x4341444c;

/**
 * Replaces the database with a backup. `reopen` starts the engine on the new
 * file, which validates it; if that fails, the previous database comes back.
 * The engine must be stopped.
 */
export async function replaceDatabase(database: string, backup: string, reopen: () => Promise<void>): Promise<void> {
  await requireOurFile(backup);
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

/**
 * The engine takes an empty file for a new database, so opening it would not
 * fail: it would replace every record with nothing.
 */
async function requireOurFile(file: string): Promise<void> {
  const handle = await open(file);
  try {
    const header = Buffer.alloc(100);
    await handle.read(header, 0, header.length, 0);
    if (header.readUInt32BE(APPLICATION_ID_OFFSET) !== APPLICATION_ID) throw new Error('Not a Cadastro Local backup.');
  } finally {
    await handle.close();
  }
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
