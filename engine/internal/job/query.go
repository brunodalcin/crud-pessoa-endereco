package job

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"time"
)

const selectJob = `
SELECT id, kind, label, status, total, processed, succeeded, rejected, message, started_at, finished_at
FROM jobs`

// Get returns one job or ErrNotFound.
func (m *Manager) Get(ctx context.Context, id int64) (Job, error) {
	found, err := scanJob(m.db.Read.QueryRowContext(ctx, selectJob+" WHERE id = ?", id))
	if errors.Is(err, sql.ErrNoRows) {
		return Job{}, ErrNotFound
	}
	return found, err
}

// List returns the most recent jobs, newest first. An empty kind means all.
func (m *Manager) List(ctx context.Context, kind Kind, limit int) ([]Job, error) {
	rows, err := m.db.Read.QueryContext(ctx, selectJob+" WHERE ?1 = '' OR kind = ?1 ORDER BY id DESC LIMIT ?2", kind, limit)
	if err != nil {
		return nil, fmt.Errorf("list jobs: %w", err)
	}
	defer rows.Close()
	jobs := []Job{}
	for rows.Next() {
		item, err := scanJob(rows)
		if err != nil {
			return nil, err
		}
		jobs = append(jobs, item)
	}
	return jobs, rows.Err()
}

// Errors visits the errors of a job in the order they happened. A negative
// limit visits all of them.
func (m *Manager) Errors(ctx context.Context, id int64, limit, offset int, visit func(Error) error) error {
	rows, err := m.db.Read.QueryContext(ctx,
		"SELECT coalesce(line, 0), value, reason FROM job_errors WHERE job_id = ? ORDER BY id LIMIT ? OFFSET ?",
		id, limit, offset)
	if err != nil {
		return fmt.Errorf("list job errors: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var item Error
		if err := rows.Scan(&item.Line, &item.Value, &item.Reason); err != nil {
			return err
		}
		if err := visit(item); err != nil {
			return err
		}
	}
	return rows.Err()
}

func scanJob(row interface{ Scan(...any) error }) (Job, error) {
	var j Job
	var started string
	var finished sql.NullString
	err := row.Scan(&j.ID, &j.Kind, &j.Label, &j.Status, &j.Total, &j.Processed, &j.Succeeded, &j.Rejected,
		&j.Message, &started, &finished)
	if err != nil {
		return Job{}, err
	}
	if j.StartedAt, err = time.Parse(time.RFC3339, started); err != nil {
		return Job{}, err
	}
	if finished.Valid {
		at, err := time.Parse(time.RFC3339, finished.String)
		if err != nil {
			return Job{}, err
		}
		j.FinishedAt = &at
	}
	return j, nil
}
