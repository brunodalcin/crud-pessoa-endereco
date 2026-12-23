// Package job runs long tasks in the background. It persists their progress,
// lets callers cancel them and broadcasts every change.
package job

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"log/slog"
	"sync"
	"time"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/storage"
)

// Kind groups jobs that must not run at the same time.
type Kind string

const (
	Import      Kind = "import"
	PostalCodes Kind = "postal_codes"
)

// Status is the life cycle of a job. Every status but Running is final.
type Status string

const (
	Running     Status = "running"
	Completed   Status = "completed"
	Cancelled   Status = "cancelled"   // by the user
	Interrupted Status = "interrupted" // the application closed meanwhile
	Failed      Status = "failed"
)

var (
	ErrNotFound   = errors.New("job not found")
	ErrBusy       = errors.New("a job of this kind is already running")
	ErrNotRunning = errors.New("job is not running")

	errCancelled = errors.New("cancelled by the user")
	errShutdown  = errors.New("application is shutting down")
)

// Failure is a task error whose text is meant for the user. The text of any
// other error is logged and replaced by a generic message.
type Failure string

func (f Failure) Error() string { return string(f) }

// Job is a snapshot of a background task.
type Job struct {
	ID         int64      `json:"id"`
	Kind       Kind       `json:"kind"`
	Label      string     `json:"label"`
	Status     Status     `json:"status"`
	Total      int        `json:"total"`
	Processed  int        `json:"processed"`
	Succeeded  int        `json:"succeeded"`
	Rejected   int        `json:"rejected"`
	Message    string     `json:"message"`
	StartedAt  time.Time  `json:"startedAt"`
	FinishedAt *time.Time `json:"finishedAt"`
}

// Error is one item a job could not process. Line is zero when it does not
// come from a file.
type Error struct {
	Line   int    `json:"line,omitempty"`
	Value  string `json:"value"`
	Reason string `json:"reason"`
}

// Batch is the outcome of one step of a job.
type Batch struct {
	Processed int
	Succeeded int
	Errors    []Error
}

// Task is the work of a job. It should return soon after ctx is cancelled.
type Task func(ctx context.Context, progress *Progress) error

// Manager starts jobs and keeps track of them.
type Manager struct {
	db     *storage.DB
	events broadcaster

	mu      sync.Mutex
	running map[int64]runningJob
	closed  bool
	tasks   sync.WaitGroup
}

type runningJob struct {
	kind   Kind
	cancel context.CancelCauseFunc
}

// NewManager returns a Manager and marks as interrupted the jobs that a
// previous run of the application left behind.
func NewManager(ctx context.Context, db *storage.DB) (*Manager, error) {
	_, err := db.Write.ExecContext(ctx, "UPDATE jobs SET status = ?, finished_at = ? WHERE status = ?",
		Interrupted, timestamp(time.Now()), Running)
	if err != nil {
		return nil, fmt.Errorf("close interrupted jobs: %w", err)
	}
	return &Manager{db: db, running: map[int64]runningJob{}}, nil
}

// Start launches a task in the background, or returns ErrBusy when another job
// of the same kind is running.
func (m *Manager) Start(ctx context.Context, kind Kind, label string, task Task) (Job, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.closed {
		return Job{}, errShutdown
	}
	for _, other := range m.running {
		if other.kind == kind {
			return Job{}, ErrBusy
		}
	}

	created := Job{Kind: kind, Label: label, Status: Running, StartedAt: time.Now().UTC().Truncate(time.Second)}
	result, err := m.db.Write.ExecContext(ctx, "INSERT INTO jobs (kind, label, status, started_at) VALUES (?, ?, ?, ?)",
		created.Kind, created.Label, created.Status, timestamp(created.StartedAt))
	if err != nil {
		return Job{}, fmt.Errorf("create job: %w", err)
	}
	if created.ID, err = result.LastInsertId(); err != nil {
		return Job{}, err
	}

	// The job outlives the request that started it.
	jobCtx, cancel := context.WithCancelCause(context.WithoutCancel(ctx))
	m.running[created.ID] = runningJob{kind: kind, cancel: cancel}
	m.events.publish(created)
	m.tasks.Go(func() {
		defer cancel(nil)
		m.run(jobCtx, created, task)
	})
	return created, nil
}

// Cancel asks a running job to stop. What it already saved is kept.
func (m *Manager) Cancel(ctx context.Context, id int64) error {
	m.mu.Lock()
	active, ok := m.running[id]
	m.mu.Unlock()
	if ok {
		active.cancel(errCancelled)
		return nil
	}
	if _, err := m.Get(ctx, id); err != nil {
		return err
	}
	return ErrNotRunning
}

// Close interrupts every running job and waits for them to finish.
func (m *Manager) Close() {
	m.mu.Lock()
	m.closed = true
	for _, active := range m.running {
		active.cancel(errShutdown)
	}
	m.mu.Unlock()
	m.tasks.Wait()
}

func (m *Manager) run(ctx context.Context, created Job, task Task) {
	progress := &Progress{manager: m, job: created}
	err := runSafely(ctx, task, progress)

	final := progress.snapshot()
	final.Status, final.Message = conclude(ctx, err)
	if final.Status == Failed {
		slog.Error("job failed", "id", final.ID, "kind", final.Kind, "error", err)
	}
	finished := time.Now().UTC().Truncate(time.Second)
	final.FinishedAt = &finished

	// ctx may be cancelled already, and the outcome must be stored regardless.
	_, err = m.db.Write.ExecContext(context.WithoutCancel(ctx),
		"UPDATE jobs SET status = ?, message = ?, finished_at = ? WHERE id = ?",
		final.Status, final.Message, timestamp(finished), final.ID)
	if err != nil {
		slog.Error("could not store the job outcome", "id", final.ID, "error", err)
	}

	m.mu.Lock()
	delete(m.running, final.ID)
	m.mu.Unlock()
	m.events.publish(final)
}

// runSafely turns a panic into a failed job: one bad file must not take the
// whole application down.
func runSafely(ctx context.Context, task Task, progress *Progress) (err error) {
	defer func() {
		if cause := recover(); cause != nil {
			err = fmt.Errorf("task panicked: %v", cause)
		}
	}()
	return task(ctx, progress)
}

func conclude(ctx context.Context, err error) (Status, string) {
	if err == nil {
		return Completed, ""
	}
	switch cause := context.Cause(ctx); {
	case errors.Is(cause, errCancelled):
		return Cancelled, ""
	case errors.Is(cause, errShutdown):
		return Interrupted, ""
	}
	if failure, ok := errors.AsType[Failure](err); ok {
		return Failed, string(failure)
	}
	return Failed, "Ocorreu um erro inesperado. Consulte o arquivo de log."
}

// Progress is how a task reports what it has done.
type Progress struct {
	manager *Manager
	mu      sync.Mutex
	job     Job
}

// SetTotal tells how many items the task is going to process.
func (p *Progress) SetTotal(ctx context.Context, total int) error {
	p.mu.Lock()
	defer p.mu.Unlock()
	if _, err := p.manager.db.Write.ExecContext(ctx, "UPDATE jobs SET total = ? WHERE id = ?", total, p.job.ID); err != nil {
		return fmt.Errorf("store job total: %w", err)
	}
	p.job.Total = total
	p.manager.events.publish(p.job)
	return nil
}

// Record runs one step and stores its outcome in the same transaction, so the
// counters always match the data, even if the application is killed midway.
func (p *Progress) Record(ctx context.Context, step func(*sql.Tx) (Batch, error)) error {
	p.mu.Lock()
	defer p.mu.Unlock()
	next := p.job
	err := p.manager.db.Tx(ctx, func(tx *sql.Tx) error {
		batch, err := step(tx)
		if err != nil {
			return err
		}
		next.Processed += batch.Processed
		next.Succeeded += batch.Succeeded
		next.Rejected += len(batch.Errors)
		for _, item := range batch.Errors {
			_, err := tx.ExecContext(ctx, "INSERT INTO job_errors (job_id, line, value, reason) VALUES (?, nullif(?, 0), ?, ?)",
				next.ID, item.Line, item.Value, item.Reason)
			if err != nil {
				return fmt.Errorf("store job error: %w", err)
			}
		}
		_, err = tx.ExecContext(ctx, "UPDATE jobs SET processed = ?, succeeded = ?, rejected = ? WHERE id = ?",
			next.Processed, next.Succeeded, next.Rejected, next.ID)
		return err
	})
	if err != nil {
		return err
	}
	p.job = next
	p.manager.events.publish(next)
	return nil
}

func (p *Progress) snapshot() Job {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.job
}

func timestamp(t time.Time) string {
	return t.UTC().Format(time.RFC3339)
}
