---
title: Limit Goroutine Fan-Out
impact: HIGH
impactDescription: Prevents OOM and scheduler thrashing - 100K goroutines = 200MB+ stack memory
tags: conc, go, performance, goroutine, worker, semaphore
---

## Limit Goroutine Fan-Out

Spawning unbounded goroutines seems cheap (~2KB initial stack each), but at scale causes memory exhaustion, scheduler thrashing, and downstream overload. A million jobs = 2GB just for stacks, plus whatever memory each goroutine uses. Worker pools or semaphores bound concurrency to system capacity.

**Impact**: Prevents catastrophic resource exhaustion

- Each goroutine: ~2KB minimum stack (grows to 1MB max)
- 100K goroutines = 200MB stack memory minimum
- Scheduler overhead increases with goroutine count
- Downstream services get overwhelmed (DB connections, APIs)
- Memory usage becomes unpredictable

**Memory impact:**

| Goroutines | Stack Memory | Notes         |
| ---------- | ------------ | ------------- |
| 1,000      | ~2MB         | Manageable    |
| 10,000     | ~20MB        | Still OK      |
| 100,000    | ~200MB       | Getting heavy |
| 1,000,000  | ~2GB+        | Likely OOM    |

**Incorrect (unbounded fan-out):**

```go
func processAll(jobs []Job) error {
  var wg sync.WaitGroup
  errCh := make(chan error, len(jobs))

  for _, job := range jobs {
    wg.Add(1)
    go func(j Job) {  // Spawns N goroutines immediately!
      defer wg.Done()
      if err := process(j); err != nil {
        errCh <- err
      }
    }(job)
  }

  wg.Wait()
  // ...
}
// 100K jobs = 100K goroutines = potential OOM
```

**Correct (semaphore pattern):**

```go
func processAll(jobs []Job) error {
  var wg sync.WaitGroup
  errCh := make(chan error, len(jobs))
  sem := make(chan struct{}, runtime.GOMAXPROCS(0)*2)  // Limit concurrency

  for _, job := range jobs {
    wg.Add(1)
    sem <- struct{}{}  // Acquire semaphore (blocks if at limit)

    go func(j Job) {
      defer func() {
        <-sem  // Release semaphore
        wg.Done()
      }()
      if err := process(j); err != nil {
        errCh <- err
      }
    }(job)
  }

  wg.Wait()
  // ...
}
// 100K jobs = only N concurrent goroutines at any time
```

**Worker pool pattern (more efficient):**

```go
func processAll(jobs []Job) error {
  numWorkers := runtime.GOMAXPROCS(0) * 2
  jobCh := make(chan Job, numWorkers)
  errCh := make(chan error, 1)
  var wg sync.WaitGroup

  // Start fixed number of workers
  for i := 0; i < numWorkers; i++ {
    wg.Add(1)
    go func() {
      defer wg.Done()
      for job := range jobCh {
        if err := process(job); err != nil {
          select {
          case errCh <- err:
          default:
          }
        }
      }
    }()
  }

  // Send jobs
  for _, job := range jobs {
    jobCh <- job
  }
  close(jobCh)

  wg.Wait()
  // ...
}
// 100K jobs = only numWorkers goroutines, jobs queued in channel
```

**Using golang.org/x/sync/errgroup:**

```go
import "golang.org/x/sync/errgroup"

func processAll(ctx context.Context, jobs []Job) error {
  g, ctx := errgroup.WithContext(ctx)
  g.SetLimit(runtime.GOMAXPROCS(0) * 2)  // Built-in limiting!

  for _, job := range jobs {
    job := job  // Capture for closure
    g.Go(func() error {
      return process(ctx, job)
    })
  }

  return g.Wait()  // Returns first error, cancels remaining
}
```

**Choosing concurrency limits:**

| Workload Type    | Recommended Limit       | Reason                 |
| ---------------- | ----------------------- | ---------------------- |
| CPU-bound        | `GOMAXPROCS` (num CPUs) | More doesn't help      |
| I/O-bound (fast) | `GOMAXPROCS * 2-4`      | Some parallelism helps |
| I/O-bound (slow) | `GOMAXPROCS * 10-20`    | Lots of waiting        |
| Network calls    | Connection pool size    | Limited by downstream  |
| Database calls   | DB pool size            | Limited by connections |

**BOMvault example:**

```go
// In vulnerability-enricher, processing CVEs in parallel
func (e *Enricher) EnrichComponents(ctx context.Context, components []Component) error {
  g, ctx := errgroup.WithContext(ctx)
  // Limit to 20 concurrent DB queries (matches connection pool)
  g.SetLimit(20)

  for _, comp := range components {
    comp := comp
    g.Go(func() error {
      vulns, err := e.db.FindVulnerabilities(ctx, comp.PURL)
      if err != nil {
        return fmt.Errorf("enriching %s: %w", comp.PURL, err)
      }
      comp.Vulnerabilities = vulns
      return nil
    })
  }

  return g.Wait()
}

// Processing 5000 components:
// Unbounded: 5000 goroutines, DB connection exhaustion, failures
// Limited to 20: Completes in 2 seconds, no failures
```

**Detecting unbounded goroutines:**

```bash
# Runtime metrics
curl http://localhost:8080/debug/vars | jq .goroutines

# pprof goroutine profile
go tool pprof http://localhost:8080/debug/pprof/goroutine
(pprof) top
(pprof) traces  # Shows goroutine stacks

# In code - log periodically
log.Printf("goroutines: %d", runtime.NumGoroutine())
```

**When NOT to limit:**

```go
// 1. Small, bounded input
func processThree(a, b, c Job) {
  var wg sync.WaitGroup
  wg.Add(3)
  go func() { defer wg.Done(); process(a) }()
  go func() { defer wg.Done(); process(b) }()
  go func() { defer wg.Done(); process(c) }()
  wg.Wait()
}
// 3 goroutines is fine, no need for semaphore

// 2. Already-limited upstream
func handleRequest(w http.ResponseWriter, r *http.Request) {
  // HTTP server already limits concurrent requests
  // Don't double-limit unless necessary
}
```

**Common mistakes:**

```go
// WRONG: Semaphore after goroutine spawn
for _, job := range jobs {
  go func(j Job) {
    sem <- struct{}{}  // Too late! Goroutine already spawned
    defer func() { <-sem }()
    process(j)
  }(job)
}

// WRONG: Not waiting for completion
for _, job := range jobs {
  sem <- struct{}{}
  go func(j Job) {
    defer func() { <-sem }()
    process(j)
  }(job)
}
// Function returns before goroutines complete!

// RIGHT: Wait for all
var wg sync.WaitGroup
for _, job := range jobs {
  wg.Add(1)
  sem <- struct{}{}
  go func(j Job) {
    defer func() { <-sem; wg.Done() }()
    process(j)
  }(job)
}
wg.Wait()
```

**Profiling commands:**

```bash
# Check goroutine count over time
watch -n 1 'curl -s localhost:8080/debug/vars | jq .goroutines'

# Profile goroutine creation
go tool pprof -alloc_objects http://localhost:8080/debug/pprof/heap
# Look for runtime.newproc (goroutine creation)

# Trace goroutine scheduling
go tool trace trace.out
# Look for "Goroutine analysis" -> excessive creation/destruction
```

**References:**

- [Go Concurrency Patterns: Pipelines and cancellation](https://go.dev/blog/pipelines)
- [errgroup package](https://pkg.go.dev/golang.org/x/sync/errgroup)
- [Concurrency in Go (book)](https://www.oreilly.com/library/view/concurrency-in-go/9781491941294/)
