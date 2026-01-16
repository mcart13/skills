---
title: Use Timeout Contexts
impact: MEDIUM
impactDescription: Prevents hung requests - one stuck downstream can cascade to consume all resources
tags: rt, go, performance, context, timeout, deadline, cancellation
---

## Use Timeout Contexts

Without timeouts, a request can hang forever waiting for a slow or dead dependency. This ties up goroutines, connections, and memory. context.WithTimeout creates a context that automatically cancels after a duration, allowing graceful handling of slow operations and preventing resource exhaustion.

**Impact**: Prevents cascading failures and resource exhaustion

- No timeout: hung request holds resources forever
- Connection pool exhaustion from hung requests
- Goroutine leak from stuck operations
- Cascading failures when downstream is slow
- With timeout: bounded resource usage, graceful degradation

**Resource impact of hung requests:**

| Duration         | Goroutine Cost         | Connection Cost | Impact              |
| ---------------- | ---------------------- | --------------- | ------------------- |
| 1 second         | ~2KB                   | 1 connection    | Minimal             |
| 30 seconds       | ~2KB                   | 1 connection    | Pool pressure       |
| Forever          | ~2KB forever           | 1 conn forever  | Resource exhaustion |
| **With timeout** | Released after timeout | Released        | Bounded             |

**Incorrect (no timeouts):**

```go
func Fetch(ctx context.Context, url string) ([]byte, error) {
  // No timeout - can hang forever!
  resp, err := http.Get(url)
  if err != nil {
    return nil, err
  }
  defer resp.Body.Close()
  return io.ReadAll(resp.Body)
}
// If server never responds, this goroutine is stuck forever
```

**Correct (timeout context):**

```go
func Fetch(ctx context.Context, url string) ([]byte, error) {
  // Create timeout context
  ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
  defer cancel()  // Always call cancel!

  req, err := http.NewRequestWithContext(ctx, "GET", url, nil)
  if err != nil {
    return nil, err
  }

  resp, err := http.DefaultClient.Do(req)
  if err != nil {
    return nil, err  // Will be context.DeadlineExceeded on timeout
  }
  defer resp.Body.Close()
  return io.ReadAll(resp.Body)
}
// After 5 seconds, request is cancelled, resources released
```

**BOMvault example:**

```go
// In vulnerability-enricher, fetching CVE data
type CVEFetcher struct {
  client  *http.Client
  timeout time.Duration
}

// WRONG: No timeout on external API call
func (f *CVEFetcher) FetchBad(ctx context.Context, cveID string) (*CVE, error) {
  // NVD API could be slow or down
  resp, err := f.client.Get(fmt.Sprintf("https://nvd.nist.gov/cve/%s", cveID))
  if err != nil {
    return nil, err
  }
  defer resp.Body.Close()
  // Could hang forever if NVD is unresponsive
}

// RIGHT: Timeout for external dependency
func (f *CVEFetcher) FetchGood(ctx context.Context, cveID string) (*CVE, error) {
  // Bounded wait time for external API
  ctx, cancel := context.WithTimeout(ctx, f.timeout)
  defer cancel()

  req, err := http.NewRequestWithContext(ctx, "GET",
    fmt.Sprintf("https://nvd.nist.gov/cve/%s", cveID), nil)
  if err != nil {
    return nil, err
  }

  resp, err := f.client.Do(req)
  if err != nil {
    if errors.Is(err, context.DeadlineExceeded) {
      return nil, fmt.Errorf("NVD API timeout after %v: %w", f.timeout, err)
    }
    return nil, err
  }
  defer resp.Body.Close()

  var cve CVE
  if err := json.NewDecoder(resp.Body).Decode(&cve); err != nil {
    return nil, err
  }
  return &cve, nil
}

// NVD goes slow during CVE storms:
// Without timeout: all goroutines stuck, service unresponsive
// With timeout: requests fail fast, service stays healthy
```

**Timeout vs Deadline:**

```go
// WithTimeout: duration from now
ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
// Expires in 5 seconds

// WithDeadline: specific point in time
deadline := time.Now().Add(5 * time.Second)
ctx, cancel := context.WithDeadline(ctx, deadline)
// Expires at deadline

// WithTimeout is shorthand for:
// context.WithDeadline(ctx, time.Now().Add(duration))

// Deadline is inherited
ctx1, _ := context.WithTimeout(ctx, 10*time.Second)
ctx2, _ := context.WithTimeout(ctx1, 5*time.Second)  // Uses 5s
ctx3, _ := context.WithTimeout(ctx1, 15*time.Second) // Still uses 10s (earlier deadline wins!)
```

**Layered timeouts:**

```go
// Request handler: overall timeout
func handler(w http.ResponseWriter, r *http.Request) {
  ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
  defer cancel()

  // Database query: shorter timeout
  dbCtx, dbCancel := context.WithTimeout(ctx, 5*time.Second)
  defer dbCancel()
  data, err := db.Query(dbCtx, "SELECT ...")

  // External API: different timeout
  apiCtx, apiCancel := context.WithTimeout(ctx, 10*time.Second)
  defer apiCancel()
  enriched, err := api.Enrich(apiCtx, data)

  // Remaining time for response
  respond(ctx, enriched)
}
// Each operation has appropriate timeout
// Overall request bounded by parent context
```

**Checking timeout remaining:**

```go
func process(ctx context.Context) error {
  // Check if already expired
  if ctx.Err() != nil {
    return ctx.Err()
  }

  // Check remaining time
  deadline, ok := ctx.Deadline()
  if ok {
    remaining := time.Until(deadline)
    if remaining < time.Second {
      return fmt.Errorf("insufficient time: %v remaining", remaining)
    }
  }

  // Proceed with work
  return doWork(ctx)
}
```

**Timeout error handling:**

```go
func fetch(ctx context.Context, url string) ([]byte, error) {
  ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
  defer cancel()

  req, _ := http.NewRequestWithContext(ctx, "GET", url, nil)
  resp, err := http.DefaultClient.Do(req)

  if err != nil {
    // Check specific error types
    switch {
    case errors.Is(err, context.DeadlineExceeded):
      return nil, fmt.Errorf("request timeout: %w", err)
    case errors.Is(err, context.Canceled):
      return nil, fmt.Errorf("request canceled: %w", err)
    default:
      return nil, fmt.Errorf("request failed: %w", err)
    }
  }
  defer resp.Body.Close()
  return io.ReadAll(resp.Body)
}
```

**When NOT to use timeout:**

```go
// 1. Background tasks with their own lifecycle
func backgroundWorker(ctx context.Context) {
  // Use parent context cancellation, not timeout
  for {
    select {
    case <-ctx.Done():
      return
    case job := <-jobs:
      // Individual job might need timeout
      jobCtx, cancel := context.WithTimeout(ctx, time.Minute)
      process(jobCtx, job)
      cancel()
    }
  }
}

// 2. Streaming/long-poll connections
// Use deadline extension or no timeout
func stream(ctx context.Context, w http.ResponseWriter) {
  // No timeout on parent - connection lives until closed
  for {
    select {
    case <-ctx.Done():
      return
    case data := <-updates:
      // Timeout on individual writes
      writeCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
      write(writeCtx, w, data)
      cancel()
    }
  }
}

// 3. User-initiated cancellation only
ctx, cancel := context.WithCancel(parentCtx)
// User calls cancel() when done, no automatic timeout
```

**Gotchas:**

```go
// WRONG: Forgetting to call cancel (memory leak)
ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
// cancel never called - timer resources leaked

// RIGHT: Always defer cancel
ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
defer cancel()

// WRONG: Passing background context (ignoring parent cancellation)
ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
// Parent cancellation is ignored!

// RIGHT: Chain from parent
ctx, cancel := context.WithTimeout(parentCtx, 5*time.Second)
// Inherits parent's cancellation

// WRONG: Setting timeout longer than parent
parentCtx, _ := context.WithTimeout(ctx, 5*time.Second)
childCtx, _ := context.WithTimeout(parentCtx, 30*time.Second)  // Useless!
// Child will still expire at 5 seconds (parent's deadline)

// WRONG: Reusing expired context
ctx, cancel := context.WithTimeout(parentCtx, 1*time.Second)
time.Sleep(2 * time.Second)  // Context expired
fetch(ctx, url)  // Fails immediately!

// RIGHT: Create new context for new operation
ctx, cancel := context.WithTimeout(parentCtx, 5*time.Second)
defer cancel()
fetch(ctx, url)
```

**Timeout for database operations:**

```go
import "database/sql"

func queryWithTimeout(ctx context.Context, db *sql.DB) error {
  // Database query timeout
  ctx, cancel := context.WithTimeout(ctx, 3*time.Second)
  defer cancel()

  rows, err := db.QueryContext(ctx, "SELECT * FROM large_table")
  if err != nil {
    if errors.Is(err, context.DeadlineExceeded) {
      return fmt.Errorf("query timeout: %w", err)
    }
    return err
  }
  defer rows.Close()

  for rows.Next() {
    // Check context periodically for long iterations
    if ctx.Err() != nil {
      return ctx.Err()
    }
    // process row
  }
  return rows.Err()
}
```

**Circuit breaker with timeout:**

```go
// Combine timeout with circuit breaker
type CircuitBreaker struct {
  failures atomic.Int32
  timeout  time.Duration
}

func (cb *CircuitBreaker) Do(ctx context.Context, fn func(context.Context) error) error {
  if cb.failures.Load() > 5 {
    return errors.New("circuit open")
  }

  ctx, cancel := context.WithTimeout(ctx, cb.timeout)
  defer cancel()

  err := fn(ctx)
  if err != nil {
    cb.failures.Add(1)
    return err
  }

  cb.failures.Store(0)
  return nil
}
```

**Profiling timeout issues:**

```bash
# Check for goroutines stuck waiting
go tool pprof http://localhost:8080/debug/pprof/goroutine
(pprof) top
# Look for goroutines in "chan receive" or "select" with no timeout

# Trace for long-running requests
go tool trace trace.out
# Look for goroutines that span long time periods

# Log slow operations
import "time"

func timedOperation(ctx context.Context) {
  start := time.Now()
  defer func() {
    duration := time.Since(start)
    if duration > time.Second {
      log.Printf("slow operation: %v", duration)
    }
  }()
  // ...
}
```

**References:**

- [context package](https://pkg.go.dev/context)
- [Go Concurrency Patterns: Context](https://blog.golang.org/context)
- [Context cancellation in Go](https://www.sohamkamani.com/golang/context-cancellation-and-values/)
