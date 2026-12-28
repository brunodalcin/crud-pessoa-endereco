// Package importer loads people from a semicolon-separated file. Valid lines
// are saved; the others are reported with their line number and reason.
package importer

import (
	"bufio"
	"bytes"
	"context"
	"database/sql"
	"encoding/csv"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"time"
	"unicode/utf8"

	"golang.org/x/text/encoding/charmap"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/job"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/person"
)

const (
	columns       = 5
	batchSize     = 2000
	maxLineLength = 1 << 20
)

const (
	errEmpty   = job.Failure("O arquivo não tem registros para importar.")
	errTooLong = job.Failure("O arquivo tem uma linha longa demais. Confira se é um CSV separado por ponto e vírgula.")
)

var byteOrderMark = []byte("\uFEFF")

// copyPattern names the copies of files being imported. They hold personal data,
// so they stay beside the database instead of in a shared temporary folder.
const copyPattern = "importing-*.csv"

// CreateCopy creates the file that will hold the content while it is imported.
func CreateCopy(database string) (*os.File, error) {
	return os.CreateTemp(filepath.Dir(database), copyPattern)
}

// RemoveCopies deletes what an engine that ended abruptly left behind. It must
// run before any import starts.
func RemoveCopies(database string) error {
	folder := filepath.Dir(database)
	entries, err := os.ReadDir(folder)
	for _, entry := range entries {
		if match, _ := filepath.Match(copyPattern, entry.Name()); match {
			err = errors.Join(err, os.Remove(filepath.Join(folder, entry.Name())))
		}
	}
	return err
}

// File returns the task that imports the file at path and then removes it.
func File(path string) job.Task {
	return func(ctx context.Context, progress *job.Progress) error {
		defer os.Remove(path)
		file, err := os.Open(path)
		if err != nil {
			return fmt.Errorf("open import file: %w", err)
		}
		defer file.Close()
		return run(ctx, file, progress)
	}
}

func run(ctx context.Context, file io.ReadSeeker, progress *job.Progress) error {
	total := 0
	if err := eachRecord(file, func(int, string) error { total++; return ctx.Err() }); err != nil {
		return err
	}
	if total == 0 {
		return errEmpty
	}
	if err := progress.SetTotal(ctx, total); err != nil {
		return err
	}
	if _, err := file.Seek(0, io.SeekStart); err != nil {
		return err
	}

	today := time.Now()
	pending := make([]record, 0, batchSize)
	flush := func() error {
		if len(pending) == 0 {
			return nil
		}
		err := progress.Record(ctx, func(tx *sql.Tx) (job.Batch, error) { return save(ctx, tx, pending) })
		pending = pending[:0]
		return err
	}
	err := eachRecord(file, func(line int, text string) error {
		pending = append(pending, parse(line, text, today))
		if len(pending) == batchSize {
			return flush()
		}
		return ctx.Err()
	})
	if err != nil {
		return err
	}
	return flush()
}

// record is one line, either ready to save or already rejected.
type record struct {
	line   int
	value  string
	input  person.Input
	reason string
}

func parse(line int, text string, today time.Time) record {
	fields, err := split(text)
	if err != nil || len(fields) != columns {
		return record{line: line, value: text,
			reason: "Formato inválido: use tipo;documento;primeiro nome;segundo nome;CEP."}
	}
	result := record{line: line, value: fields[1]}
	input := person.Input{
		Document:  fields[1],
		FirstName: fields[2],
		LastName:  fields[3],
		Address:   person.AddressInput{PostalCode: fields[4]},
	}
	switch strings.TrimSpace(fields[0]) {
	case "0":
		input.Type = person.Individual
	case "1":
		input.Type = person.Company
	}
	if result.input, err = input.Normalize(today); err != nil {
		result.reason = err.Error()
	}
	return result
}

func save(ctx context.Context, tx *sql.Tx, records []record) (job.Batch, error) {
	inserter, err := person.NewInserter(ctx, tx)
	if err != nil {
		return job.Batch{}, err
	}
	batch := job.Batch{Processed: len(records)}
	for _, item := range records {
		if item.reason == "" {
			_, err := inserter.Insert(ctx, item.input)
			if err == nil {
				batch.Succeeded++
				continue
			}
			if !errors.Is(err, person.ErrDuplicateDocument) {
				return job.Batch{}, fmt.Errorf("line %d: %w", item.line, err)
			}
			item.reason = "Documento já cadastrado."
		}
		batch.Errors = append(batch.Errors, job.Error{Line: item.line, Value: item.value, Reason: item.reason})
	}
	return batch, nil
}

// eachRecord visits the non-empty lines, skipping an optional header. Lines are
// split before any quote handling, so an unbalanced quote spoils its own line
// and not the rest of the file.
func eachRecord(file io.Reader, visit func(line int, text string) error) error {
	scanner := bufio.NewScanner(file)
	scanner.Buffer(nil, maxLineLength)
	first := true
	for line := 1; scanner.Scan(); line++ {
		raw := scanner.Bytes()
		if line == 1 {
			raw = bytes.TrimPrefix(raw, byteOrderMark)
		}
		text := strings.TrimSpace(decode(raw))
		if text == "" {
			continue
		}
		header := first && strings.HasPrefix(strings.ToLower(text), "tipo;")
		first = false
		if header {
			continue
		}
		if err := visit(line, text); err != nil {
			return err
		}
	}
	if errors.Is(scanner.Err(), bufio.ErrTooLong) {
		return errTooLong
	}
	return scanner.Err()
}

// decode accepts UTF-8 and falls back to Windows-1252, which is what Excel
// writes in Brazil when saving as CSV.
func decode(raw []byte) string {
	if utf8.Valid(raw) {
		return string(raw)
	}
	text, err := charmap.Windows1252.NewDecoder().Bytes(raw)
	if err != nil {
		return strings.ToValidUTF8(string(raw), "\uFFFD")
	}
	return string(text)
}

func split(text string) ([]string, error) {
	if !strings.Contains(text, `"`) {
		return strings.Split(text, ";"), nil
	}
	reader := csv.NewReader(strings.NewReader(text))
	reader.Comma = ';'
	return reader.Read()
}
