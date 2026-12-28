// @vitest-environment node
import { mkdtemp, readdir, readFile, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { beforeEach, expect, test } from 'vitest';
import { replaceDatabase } from './restore';

const backupContent = `${'-'.repeat(68)}CADL${'-'.repeat(28)}`;

let directory: string;
let database: string;
let backup: string;

beforeEach(async () => {
  directory = await mkdtemp(path.join(tmpdir(), 'restore-'));
  database = path.join(directory, 'main.db');
  backup = path.join(directory, 'backup.db');
  await writeFile(database, 'current');
  await writeFile(`${database}-wal`, 'current wal');
  await writeFile(backup, backupContent);
});

test('puts the backup in place and leaves nothing else behind', async () => {
  await replaceDatabase(database, backup, () => Promise.resolve());

  expect(await readFile(database, 'utf8')).toBe(backupContent);
  // A leftover WAL of the old database would corrupt the new one.
  expect((await readdir(directory)).sort()).toEqual(['backup.db', 'main.db']);
});

test('brings the previous database back when the backup does not open', async () => {
  const opened: string[] = [];
  const reopen = async () => {
    const content = await readFile(database, 'utf8');
    opened.push(content);
    if (content === backupContent) throw new Error('not a database');
  };

  await expect(replaceDatabase(database, backup, reopen)).rejects.toThrow('not a database');

  expect(opened).toEqual([backupContent, 'current']);
  expect(await readFile(`${database}-wal`, 'utf8')).toBe('current wal');
});

test.each([
  ['empty', ''],
  ['of another application', `SQLite format 3${'-'.repeat(200)}`],
])('does not touch the database when the file is %s', async (_, content) => {
  await writeFile(backup, content);
  let reopened = false;
  const reopen = () => {
    reopened = true;
    return Promise.resolve();
  };

  await expect(replaceDatabase(database, backup, reopen)).rejects.toThrow('Not a Cadastro Local backup.');

  expect(reopened).toBe(false);
  expect(await readFile(database, 'utf8')).toBe('current');
});

test('does not touch the database when the backup cannot be read', async () => {
  await expect(replaceDatabase(database, path.join(directory, 'missing.db'), () => Promise.resolve())).rejects.toThrow();
  expect(await readFile(database, 'utf8')).toBe('current');
});
