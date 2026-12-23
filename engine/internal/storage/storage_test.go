package storage

import (
	"database/sql"
	"errors"
	"path/filepath"
	"testing"
)

func TestOpenIsRepeatable(t *testing.T) {
	path := filepath.Join(t.TempDir(), "with space ção.db")
	for range 2 {
		db, err := Open(t.Context(), path)
		if err != nil {
			t.Fatal(err)
		}
		if err := db.Close(); err != nil {
			t.Fatal(err)
		}
	}
}

func TestOpenRejectsAnotherApplicationsFile(t *testing.T) {
	path := filepath.Join(t.TempDir(), "other.db")
	other, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := other.Exec("CREATE TABLE notes (id INTEGER)"); err != nil {
		t.Fatal(err)
	}
	other.Close()

	if _, err := Open(t.Context(), path); !errors.Is(err, ErrForeignFile) {
		t.Fatalf("Open = %v, want ErrForeignFile", err)
	}
}

func TestBackupReplacesTheTargetWithACopy(t *testing.T) {
	db, err := Open(t.Context(), filepath.Join(t.TempDir(), "main.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if _, err := db.Write.Exec("INSERT INTO postal_codes (code) VALUES ('01001000')"); err != nil {
		t.Fatal(err)
	}

	target := filepath.Join(t.TempDir(), "backup.db")
	for range 2 { // the second run overwrites the first
		if err := db.Backup(t.Context(), target); err != nil {
			t.Fatal(err)
		}
	}

	restored, err := Open(t.Context(), target)
	if err != nil {
		t.Fatal(err)
	}
	defer restored.Close()
	var count int
	if err := restored.Read.QueryRow("SELECT count(*) FROM postal_codes").Scan(&count); err != nil || count != 1 {
		t.Fatalf("count = %d, err = %v", count, err)
	}
}
