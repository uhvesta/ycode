// Package queue delivers jobs to workers, retrying the ones that fail.
package queue

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"sync"
	"time"
)

// ErrClosed is returned by Push once the queue has shut down.
var ErrClosed = errors.New("queue: closed")

const maxAttempts = 5

// Job is one unit of work. Handlers must be safe to run more than once.
type Job struct {
	ID       string
	Payload  []byte
	Attempts int
	RunAt    time.Time
}

// Handler runs a job; a non-nil error schedules a retry.
type Handler interface {
	Handle(ctx context.Context, job *Job) error
}

// Queue fans jobs out to a fixed pool of workers.
type Queue struct {
	mu      sync.Mutex
	jobs    chan *Job
	closed  bool
	handler Handler
	log     *slog.Logger
	wg      sync.WaitGroup
}

// New starts a queue with the given number of workers.
func New(ctx context.Context, workers int, h Handler) *Queue {
	q := &Queue{
		jobs:    make(chan *Job, workers*2),
		handler: h,
		log:     slog.Default().With("component", "queue"),
	}
	for i := range workers {
		q.wg.Add(1)
		go q.work(ctx, i)
	}
	return q
}

// Push adds a job, blocking while every worker is busy.
func (q *Queue) Push(ctx context.Context, job *Job) error {
	q.mu.Lock()
	defer q.mu.Unlock()
	if q.closed {
		return fmt.Errorf("push %s: %w", job.ID, ErrClosed)
	}
	select {
	case q.jobs <- job:
		return nil
	case <-ctx.Done():
		return ctx.Err()
	}
}

func (q *Queue) work(ctx context.Context, id int) {
	defer q.wg.Done()
	for job := range q.jobs {
		job.Attempts++
		if err := q.handler.Handle(ctx, job); err != nil {
			q.log.Warn("job failed", "job", job.ID, "worker", id, "err", err)
			q.retry(ctx, job)
		}
	}
}

// retry reschedules a job with exponential backoff.
func (q *Queue) retry(ctx context.Context, job *Job) {
	if job.Attempts >= maxAttempts {
		q.log.Error("giving up", "job", job.ID, "attempts", job.Attempts)
		return
	}
	delay := time.Duration(1<<job.Attempts) * 100 * time.Millisecond
	time.AfterFunc(delay, func() {
		_ = q.Push(ctx, job)
	})
}

// Close stops accepting jobs and waits for the workers to drain.
func (q *Queue) Close() {
	q.mu.Lock()
	q.closed = true
	close(q.jobs)
	q.mu.Unlock()
	q.wg.Wait()
}
