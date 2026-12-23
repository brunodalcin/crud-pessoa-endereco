package job

import (
	"context"
	"database/sql"
	"errors"
	"path/filepath"
	"testing"
	"time"

	"github.com/brunodalcin/crud-pessoa-endereco/engine/internal/storage"
)

func newTestManager(t *testing.T) (*Manager, *storage.DB) {
	t.Helper()
	db, err := storage.Open(t.Context(), filepath.Join(t.TempDir(), "test.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { db.Close() })
	manager, err := NewManager(t.Context(), db)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(manager.Close)
	return manager, db
}

func start(t *testing.T, m *Manager, task Task) Job {
	t.Helper()
	created, err := m.Start(t.Context(), Import, "test", task)
	if err != nil {
		t.Fatal(err)
	}
	return created
}

// wait blocks until the job is over, through the same events the interface uses.
func wait(t *testing.T, m *Manager, id int64) Job {
	t.Helper()
	changes := m.Subscribe()
	defer changes.Close()
	timeout := time.After(5 * time.Second)
	for {
		found, err := m.Get(t.Context(), id)
		if err != nil {
			t.Fatal(err)
		}
		if found.Status != Running {
			return found
		}
		select {
		case <-changes.Changed:
			changes.Take()
		case <-timeout:
			t.Fatal("the job did not finish")
		}
	}
}

func untilCancelled(ctx context.Context, _ *Progress) error {
	<-ctx.Done()
	return ctx.Err()
}

func TestOutcomes(t *testing.T) {
	const generic = "Ocorreu um erro inesperado. Consulte o arquivo de log."
	tests := map[string]struct {
		task    Task
		status  Status
		message string
	}{
		"success":          {func(context.Context, *Progress) error { return nil }, Completed, ""},
		"expected failure": {func(context.Context, *Progress) error { return Failure("Sem rede.") }, Failed, "Sem rede."},
		"internal failure": {func(context.Context, *Progress) error { return errors.New("secret") }, Failed, generic},
		"panic":            {func(context.Context, *Progress) error { panic("boom") }, Failed, generic},
	}
	for name, test := range tests {
		t.Run(name, func(t *testing.T) {
			m, _ := newTestManager(t)
			got := wait(t, m, start(t, m, test.task).ID)
			if got.Status != test.status || got.Message != test.message || got.FinishedAt == nil {
				t.Errorf("got %+v", got)
			}
		})
	}
}

func TestCancelKeepsWhatWasRecorded(t *testing.T) {
	m, _ := newTestManager(t)
	recorded := make(chan struct{})
	id := start(t, m, func(ctx context.Context, progress *Progress) error {
		err := progress.Record(ctx, func(*sql.Tx) (Batch, error) {
			return Batch{Processed: 3, Succeeded: 2, Errors: []Error{{Line: 7, Value: "x", Reason: "y"}}}, nil
		})
		close(recorded)
		if err != nil {
			return err
		}
		return untilCancelled(ctx, progress)
	}).ID
	<-recorded
	if err := m.Cancel(t.Context(), id); err != nil {
		t.Fatal(err)
	}
	got := wait(t, m, id)
	if got.Status != Cancelled || got.Processed != 3 || got.Succeeded != 2 || got.Rejected != 1 {
		t.Errorf("got %+v", got)
	}
	if err := m.Cancel(t.Context(), id); !errors.Is(err, ErrNotRunning) {
		t.Errorf("second Cancel = %v", err)
	}
}

func TestFailedStepLeavesCountersUntouched(t *testing.T) {
	m, _ := newTestManager(t)
	id := start(t, m, func(ctx context.Context, progress *Progress) error {
		return progress.Record(ctx, func(*sql.Tx) (Batch, error) { return Batch{Processed: 5}, errors.New("disk full") })
	}).ID
	if got := wait(t, m, id); got.Status != Failed || got.Processed != 0 {
		t.Errorf("got %+v", got)
	}
}

func TestOnlyOneJobOfEachKind(t *testing.T) {
	m, _ := newTestManager(t)
	start(t, m, untilCancelled)
	if _, err := m.Start(t.Context(), Import, "second", untilCancelled); !errors.Is(err, ErrBusy) {
		t.Errorf("same kind: err = %v", err)
	}
	if _, err := m.Start(t.Context(), PostalCodes, "other", untilCancelled); err != nil {
		t.Errorf("other kind: err = %v", err)
	}
}

func TestShutdownInterruptsJobs(t *testing.T) {
	m, _ := newTestManager(t)
	id := start(t, m, untilCancelled).ID
	m.Close()
	if got, _ := m.Get(t.Context(), id); got.Status != Interrupted {
		t.Errorf("got %+v", got)
	}
}

func TestCrashLeavesAnInterruptedJob(t *testing.T) {
	_, db := newTestManager(t)
	_, err := db.Write.Exec(`INSERT INTO jobs (id, kind, label, status, started_at)
		VALUES (9, 'import', 'x', 'running', '2026-01-01T00:00:00Z')`)
	if err != nil {
		t.Fatal(err)
	}
	restarted, err := NewManager(t.Context(), db)
	if err != nil {
		t.Fatal(err)
	}
	if got, _ := restarted.Get(t.Context(), 9); got.Status != Interrupted {
		t.Errorf("got %+v", got)
	}
}

func TestSlowSubscriberSeesOnlyTheLatestState(t *testing.T) {
	m, _ := newTestManager(t)
	changes := m.Subscribe()
	defer changes.Close()
	for processed := range 100 {
		m.events.publish(Job{ID: 1, Processed: processed})
	}
	if got := changes.Take(); len(got) != 1 || got[0].Processed != 99 {
		t.Errorf("got %+v", got)
	}
}
