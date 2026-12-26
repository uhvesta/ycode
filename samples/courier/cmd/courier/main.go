// Command courier serves the job queue over HTTP.
package main

import (
	"context"
	"log"
	"net/http"

	"example.com/courier/internal/queue"
)

type printer struct{}

func (printer) Handle(_ context.Context, job *queue.Job) error {
	log.Printf("job %s: %s", job.ID, job.Payload)
	return nil
}

func main() {
	q := queue.New(context.Background(), 4, printer{})
	defer q.Close()
	log.Fatal(http.ListenAndServe(":8080", nil))
}
