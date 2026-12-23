// Package storage opens the SQLite database and keeps its schema up to date.
package storage

import (
	"context"
	"database/sql"
	"embed"
	"errors"
	"fmt"
	"io/fs"
	"os"

	_ "modernc.org/sqlite" // pure Go driver: no C toolchain on any platform
)

// applicationID marks the file as ours ("CADL"), so that restoring some other
// SQLite file fails instead of silently adding our tables to it.
const applicationID = 0x4341444C

//go:embed migrations/*.sql
var migrations embed.FS

// ErrForeignFile means the file is a SQLite database of another application.
var ErrForeignFile = errors.New("the file is not a Cadastro Local database")

// DB holds two pools over one file. SQLite allows a single writer, so writes
// queue in Go on a one-connection pool rather than failing with SQLITE_BUSY,
// while WAL mode lets reads run at the same time.
type DB struct {
	Read  *sql.DB
	Write *sql.DB
	Path  string
}

// Open opens or creates the database at path and applies pending migrations.
func Open(ctx context.Context, path string) (*DB, error) {
	// The 32 MB cache and the 16 MB checkpoint interval spare disk access during
	// a large import, which matters most on Windows.
	const pragmas = "?_pragma=busy_timeout(5000)&_pragma=foreign_keys(1)&_pragma=synchronous(normal)" +
		"&_pragma=cache_size(-32000)&_pragma=wal_autocheckpoint(4000)"

	write, err := sql.Open("sqlite", path+pragmas+"&_txlock=immediate")
	if err != nil {
		return nil, fmt.Errorf("open database: %w", err)
	}
	write.SetMaxOpenConns(1)

	if err := prepare(ctx, write); err != nil {
		write.Close()
		return nil, err
	}

	read, err := sql.Open("sqlite", path+pragmas+"&_pragma=query_only(1)")
	if err != nil {
		write.Close()
		return nil, fmt.Errorf("open database for reading: %w", err)
	}
	read.SetMaxOpenConns(4)
	return &DB{Read: read, Write: write, Path: path}, nil
}

// Close releases both pools.
func (db *DB) Close() error {
	return errors.Join(db.Read.Close(), db.Write.Close())
}

// Tx runs fn in a write transaction, rolling back when it returns an error.
func (db *DB) Tx(ctx context.Context, fn func(*sql.Tx) error) error {
	return inTx(ctx, db.Write, fn)
}

// Backup writes a consistent copy to path while the application keeps running.
func (db *DB) Backup(ctx context.Context, path string) error {
	partial := path + ".partial"
	if err := os.Remove(partial); err != nil && !errors.Is(err, fs.ErrNotExist) {
		return fmt.Errorf("clear partial backup: %w", err)
	}
	if _, err := db.Write.ExecContext(ctx, "VACUUM INTO ?", partial); err != nil {
		return errors.Join(fmt.Errorf("write backup: %w", err), os.Remove(partial))
	}
	if err := os.Rename(partial, path); err != nil {
		return fmt.Errorf("finish backup: %w", err)
	}
	return nil
}

func prepare(ctx context.Context, db *sql.DB) error {
	var id, version, tables int
	if err := db.QueryRowContext(ctx, "PRAGMA application_id").Scan(&id); err != nil {
		return fmt.Errorf("read database header: %w", err)
	}
	if err := db.QueryRowContext(ctx, "PRAGMA user_version").Scan(&version); err != nil {
		return fmt.Errorf("read schema version: %w", err)
	}
	if err := db.QueryRowContext(ctx, "SELECT count(*) FROM sqlite_schema").Scan(&tables); err != nil {
		return fmt.Errorf("read schema: %w", err)
	}
	if id != applicationID && tables > 0 {
		return ErrForeignFile
	}
	if _, err := db.ExecContext(ctx, "PRAGMA journal_mode = WAL"); err != nil {
		return fmt.Errorf("enable WAL: %w", err)
	}

	files, err := fs.Glob(migrations, "migrations/*.sql")
	if err != nil {
		return err
	}
	if version > len(files) {
		return fmt.Errorf("database schema %d is newer than this application (%d)", version, len(files))
	}
	for i := version; i < len(files); i++ {
		script, err := migrations.ReadFile(files[i])
		if err != nil {
			return err
		}
		err = inTx(ctx, db, func(tx *sql.Tx) error {
			_, err := tx.ExecContext(ctx, fmt.Sprintf("%s;\nPRAGMA user_version = %d;\nPRAGMA application_id = %d;",
				script, i+1, applicationID))
			return err
		})
		if err != nil {
			return fmt.Errorf("apply %s: %w", files[i], err)
		}
	}
	return nil
}

func inTx(ctx context.Context, db *sql.DB, fn func(*sql.Tx) error) error {
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return fmt.Errorf("begin transaction: %w", err)
	}
	defer tx.Rollback() //nolint:errcheck // no-op after a successful commit
	if err := fn(tx); err != nil {
		return err
	}
	return tx.Commit()
}
