package importer

import (
	"os"
	"path/filepath"
	"testing"
)

func TestRemoveCopiesKeepsEverythingElse(t *testing.T) {
	// Brackets are special in glob patterns, and valid in folder names.
	folder := filepath.Join(t.TempDir(), "data [1]")
	if err := os.Mkdir(folder, 0o755); err != nil {
		t.Fatal(err)
	}
	database := filepath.Join(folder, "main.db")
	other := filepath.Join(folder, "people.csv")
	for _, path := range []string{database, other} {
		if err := os.WriteFile(path, nil, 0o600); err != nil {
			t.Fatal(err)
		}
	}
	leftover, err := CreateCopy(database)
	if err != nil {
		t.Fatal(err)
	}
	leftover.Close()

	if err := RemoveCopies(database); err != nil {
		t.Fatal(err)
	}

	if _, err := os.Stat(leftover.Name()); !os.IsNotExist(err) {
		t.Errorf("the copy is still there: %v", err)
	}
	for _, path := range []string{database, other} {
		if _, err := os.Stat(path); err != nil {
			t.Error(err)
		}
	}
}
