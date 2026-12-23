package job

import "sync"

// broadcaster delivers job snapshots to any number of subscribers. A snapshot
// replaces the previous one of the same job, so a slow subscriber never blocks
// a job and always ends up with the latest state.
type broadcaster struct {
	mu          sync.Mutex
	subscribers map[*Subscription]struct{}
}

// Subscription receives the jobs that changed since the last call to Take.
type Subscription struct {
	// Changed is signalled when there is something to take.
	Changed <-chan struct{}

	signal  chan struct{}
	owner   *broadcaster
	pending map[int64]Job
}

// Subscribe starts receiving changes. The caller must Close the subscription.
func (m *Manager) Subscribe() *Subscription {
	b := &m.events
	signal := make(chan struct{}, 1)
	s := &Subscription{Changed: signal, signal: signal, owner: b, pending: map[int64]Job{}}
	b.mu.Lock()
	defer b.mu.Unlock()
	if b.subscribers == nil {
		b.subscribers = map[*Subscription]struct{}{}
	}
	b.subscribers[s] = struct{}{}
	return s
}

// Take returns the latest snapshot of each job that changed.
func (s *Subscription) Take() []Job {
	s.owner.mu.Lock()
	defer s.owner.mu.Unlock()
	jobs := make([]Job, 0, len(s.pending))
	for _, changed := range s.pending {
		jobs = append(jobs, changed)
	}
	clear(s.pending)
	return jobs
}

// Close stops receiving changes.
func (s *Subscription) Close() {
	s.owner.mu.Lock()
	defer s.owner.mu.Unlock()
	delete(s.owner.subscribers, s)
}

func (b *broadcaster) publish(changed Job) {
	b.mu.Lock()
	defer b.mu.Unlock()
	for s := range b.subscribers {
		s.pending[changed.ID] = changed
		select {
		case s.signal <- struct{}{}:
		default: // already signalled
		}
	}
}
