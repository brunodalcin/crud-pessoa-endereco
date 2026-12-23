package cep

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"sync"
	"time"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/job"
	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/storage"
)

const (
	workers = 4
	// maxConsecutiveFailures stops a job when the service or the network is
	// down, instead of retrying thousands of postal codes one by one.
	maxConsecutiveFailures = 5
)

const outage = job.Failure("O ViaCEP não está respondendo. Verifique a conexão e tente de novo.")

// Service answers lookups from the cache first, and from the Finder otherwise.
type Service struct {
	db     *storage.DB
	finder Finder
}

// NewService returns a Service over an open database.
func NewService(db *storage.DB, finder Finder) *Service {
	return &Service{db: db, finder: finder}
}

// Lookup returns the location of a normalized CEP and caches the outcome.
func (s *Service) Lookup(ctx context.Context, code string) (Location, error) {
	var cached Location
	err := s.db.Read.QueryRowContext(ctx,
		"SELECT state, city, district, street FROM postal_codes WHERE code = ? AND status = ?", code, Resolved).
		Scan(&cached.State, &cached.City, &cached.District, &cached.Street)
	if err == nil {
		return cached, nil
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return Location{}, fmt.Errorf("read cached postal code: %w", err)
	}

	location, findErr := s.finder.Find(ctx, code)
	if ctx.Err() != nil {
		return Location{}, ctx.Err()
	}
	if err := s.db.Tx(ctx, func(tx *sql.Tx) error { return save(ctx, tx, code, location, findErr) }); err != nil {
		return Location{}, err
	}
	return location, findErr
}

// ResolvePending is the background task that looks up every CEP in use that has
// no answer yet.
func (s *Service) ResolvePending(ctx context.Context, progress *job.Progress) error {
	codes, err := s.pending(ctx)
	if err != nil {
		return err
	}
	if err := progress.SetTotal(ctx, len(codes)); err != nil {
		return err
	}

	ctx, stop := context.WithCancelCause(ctx)
	defer stop(nil)

	queue := make(chan string)
	go func() {
		defer close(queue)
		for _, code := range codes {
			select {
			case queue <- code:
			case <-ctx.Done():
				return
			}
		}
	}()

	var group sync.WaitGroup
	var mu sync.Mutex
	failures := 0
	for range workers {
		group.Go(func() {
			for code := range queue {
				location, findErr := s.finder.Find(ctx, code)
				if ctx.Err() != nil {
					return
				}
				err := progress.Record(ctx, func(tx *sql.Tx) (job.Batch, error) {
					return outcome(code, findErr), save(ctx, tx, code, location, findErr)
				})
				if err != nil {
					stop(err)
					return
				}

				mu.Lock()
				if findErr == nil || errors.Is(findErr, ErrNotFound) {
					failures = 0
				} else if failures++; failures == maxConsecutiveFailures {
					stop(outage)
				}
				mu.Unlock()
			}
		})
	}
	group.Wait()
	return context.Cause(ctx)
}

func (s *Service) pending(ctx context.Context) ([]string, error) {
	rows, err := s.db.Read.QueryContext(ctx, `
		SELECT code FROM postal_codes
		WHERE status IN (?, ?) AND EXISTS (SELECT 1 FROM addresses WHERE postal_code = code)
		ORDER BY code`, Pending, Failed)
	if err != nil {
		return nil, fmt.Errorf("list pending postal codes: %w", err)
	}
	defer rows.Close()
	var codes []string
	for rows.Next() {
		var code string
		if err := rows.Scan(&code); err != nil {
			return nil, err
		}
		codes = append(codes, code)
	}
	return codes, rows.Err()
}

func outcome(code string, err error) job.Batch {
	batch := job.Batch{Processed: 1}
	switch {
	case err == nil:
		batch.Succeeded = 1
	case errors.Is(err, ErrNotFound):
		batch.Errors = []job.Error{{Value: code, Reason: "CEP não encontrado."}}
	default:
		batch.Errors = []job.Error{{Value: code, Reason: "O ViaCEP não respondeu."}}
	}
	return batch
}

func save(ctx context.Context, tx *sql.Tx, code string, location Location, findErr error) error {
	status := Resolved
	switch {
	case errors.Is(findErr, ErrNotFound):
		status = NotFound
	case findErr != nil:
		status = Failed
	}
	_, err := tx.ExecContext(ctx, `
		INSERT INTO postal_codes (code, status, state, city, district, street, checked_at)
		VALUES (?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT (code) DO UPDATE SET
			status = excluded.status, state = excluded.state, city = excluded.city,
			district = excluded.district, street = excluded.street, checked_at = excluded.checked_at
		WHERE postal_codes.status <> 'resolved'`,
		code, status, location.State, location.City, location.District, location.Street,
		time.Now().UTC().Format(time.RFC3339))
	if err != nil {
		return fmt.Errorf("save postal code: %w", err)
	}
	return nil
}
