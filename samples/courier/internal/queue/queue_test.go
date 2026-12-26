package queue

import (
	"context"
	"testing"
)

type count struct{ n int }

func (c *count) Handle(context.Context, *Job) error { c.n++; return nil }

func TestDrain(t *testing.T) {
	c := &count{}
	q := New(t.Context(), 1, c)
	for range 3 {
		if err := q.Push(t.Context(), &Job{ID: "a"}); err != nil {
			t.Fatal(err)
		}
	}
	q.Close()
	if c.n != 3 {
		t.Fatalf("handled %d jobs, want 3", c.n)
	}
}
