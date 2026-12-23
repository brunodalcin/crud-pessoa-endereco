// Package sample embeds a file of 50,000 fictional people. A few hundred lines
// are wrong on purpose, to show the error report of an import.
package sample

import (
	"bytes"
	"compress/gzip"
	_ "embed"
	"fmt"
	"io"
)

//go:generate go run ../../cmd/gensample

// FileName is how the import appears in the history.
const FileName = "pessoas-exemplo.csv"

//go:embed people.csv.gz
var compressed []byte

// Open returns the decompressed CSV.
func Open() (io.ReadCloser, error) {
	reader, err := gzip.NewReader(bytes.NewReader(compressed))
	if err != nil {
		return nil, fmt.Errorf("open sample: %w", err)
	}
	return reader, nil
}
