---
title: Make Goroutines Cancellable
impact: HIGH
impactDescription: Prevents goroutine leaks - leaked goroutines never release memory
tags: conc, go, performance, context, cancel, goroutine, leak
---

## Make Goroutines Cancellable

Goroutines that ignore context cancellation become zombies - they continue running (wasting CPU), holding memory, and potentially making network calls even after their result is no longer needed. Over time, leaked goroutines accumulate until OOM. Every long-running goroutine must check ctx.Done().

**Impact**: Prevents memory leaks and wasted resources

- Leaked goroutines never release their stack (~2KB minimum)
- May hold references preventing GC of larger objects
- Continue consuming CPU cycles uselessly
- May overwhelm downstream services after cancellation
- Gradual memory growth until OOM

**Leak example:**

```go
// Server handles requests
func (s *Server) Handle(ctx context.Context, req Request) {
  go func() {
    // This goroutine ignores cancellation!
    for {
      data := s.fetch()  // Keeps running after request cancelled
      s.process(data)    // Wasting CPU and memory
      time.Sleep(time.Second)
    }
  }()
}
// After 1000 requests with client disconnects: 1000 leaked goroutines
```

**Incorrect (no cancellation check):**

```go
func worker(ch <-chan Job) {
  for job := range ch {
    process(job)  // May take minutes
  }
}
// If channel never closes, goroutine runs forever
// If process() takes long and parent cancels, work continues uselessly
```

**Correct (context-aware):**

```go
func worker(ctx context.Context, ch <-chan Job) {
  for {
    select {
    case <-ctx.Done():
      return  // Clean exit on cancellation
    case job, ok := <-ch:
      if !ok {
        return  // Channel closed
      }
      if err := processWithContext(ctx, job); err != nil {
        if ctx.Err() != nil {
          return  // Cancelled during processing
        }
        log.Printf("error: %v", err)
      }
    }
  }
}
```

**Long-running operations must check context:**

```go
func processLargeFile(ctx context.Context, path string) error {
  f, err := os.Open(path)
  if err != nil {
    return err
  }
  defer f.Close()

  scanner := bufio.NewScanner(f)
  for scanner.Scan() {
    // Check cancellation periodically in long loops
    select {
    case <-ctx.Done():
      return ctx.Err()
    default:
    }

    if err := processLine(ctx, scanner.Text()); err != nil {
      return err
    }
  }
  return scanner.Err()
}
```

**Network calls with context:**

```go
func fetchData(ctx context.Context, url string) ([]byte, error) {
  req, err := http.NewRequestWithContext(ctx, "GET", url, nil)
  if err != nil {
    return nil, err
  }

  resp, err := http.DefaultClient.Do(req)
  if err != nil {
    return nil, err  // Returns immediately if ctx cancelled
  }
  defer resp.Body.Close()

  return io.ReadAll(resp.Body)
}
```

**BOMvault example:**

```go
// In vulnerability-enricher, scanning components
func (e *Enricher) ScanAll(ctx context.Context, components []Component) error {
  for i, comp := range components {
    // Check cancellation every 100 components
    if i%100 == 0 {
      select {
      case <-ctx.Done():
        return fmt.Errorf("scan cancelled after %d/%d components: %w",
          i, len(components), ctx.Err())
      default:
      }
    }

    if err := e.scanOne(ctx, comp); err != nil {
      // Don't continue on context cancellation
      if ctx.Err() != nil {
        return err
      }
      log.Printf("warning: failed to scan %s: %v", comp.PURL, err)
    }
  }
  return nil
}

// Worker pool with cancellation
func (e *Enricher) StartWorkers(ctx context.Context, n int) {
  for i := 0; i < n; i++ {
    go func(id int) {
      for {
        select {
        case <-ctx.Done():
          log.Printf("worker %d shutting down", id)
          return
        case job := <-e.jobs:
          e.process(ctx, job)
        }
      }
    }(i)
  }
}
```

**Graceful shutdown pattern:**

```go
func main() {
  ctx, cancel := context.WithCancel(context.Background())
  defer cancel()

  // Catch interrupt signal
  sigCh := make(chan os.Signal, 1)
  signal.Notify(sigCh, syscall.SIGINT, syscall.SIGTERM)

  go func() {
    <-sigCh
    log.Println("shutting down...")
    cancel()  // Cancel all contexts
  }()

  // Start workers with cancellable context
  var wg sync.WaitGroup
  for i := 0; i < 10; i++ {
    wg.Add(1)
    go func() {
      defer wg.Done()
      worker(ctx)
    }()
  }

  wg.Wait()  // Wait for all workers to finish
  log.Println("shutdown complete")
}
```

**Detecting goroutine leaks:**

```bash
# Monitor goroutine count
curl http://localhost:8080/debug/vars | jq .goroutines

# Profile goroutines
go tool pprof http://localhost:8080/debug/pprof/goroutine
(pprof) top
(pprof) traces  # Shows where goroutines are blocked

# In tests, use goleak
import "go.uber.org/goleak"

func TestMain(m *testing.M) {
  goleak.VerifyTestMain(m)
}
```

**Common mistakes:**

```go
// WRONG: Checking ctx.Done() only at start
func process(ctx context.Context, items []Item) error {
  if ctx.Err() != nil {
    return ctx.Err()
  }
  // Long loop without further checks!
  for _, item := range items {
    slowOperation(item)
  }
  return nil
}

// WRONG: Ignoring context in HTTP handler
func handler(w http.ResponseWriter, r *http.Request) {
  ctx := r.Context()  // Has timeout/cancellation
  go func() {
    doWork()  // Should pass ctx and check it!
  }()
}

// RIGHT: Pass and check context
func handler(w http.ResponseWriter, r *http.Request) {
  ctx := r.Context()
  resultCh := make(chan Result, 1)

  go func() {
    result, err := doWorkWithContext(ctx)
    if err == nil {
      resultCh <- result
    }
  }()

  select {
  case <-ctx.Done():
    http.Error(w, "request cancelled", http.StatusGatewayTimeout)
  case result := <-resultCh:
    json.NewEncoder(w).Encode(result)
  }
}
```

**When NOT to check context:**

```go
// 1. Very fast operations (<1ms)
// Overhead of select check exceeds benefit
for _, x := range smallSlice {
  trivialOp(x)  // No need to check ctx
}

// 2. Cleanup code that MUST run
defer func() {
  // Don't check ctx here - cleanup must happen
  db.Close()
  file.Close()
}()
```

**Profiling commands:**

```bash
# Check for goroutine growth over time
watch -n 5 'curl -s localhost:8080/debug/vars | jq .goroutines'

# Find where goroutines are stuck
go tool pprof http://localhost:8080/debug/pprof/goroutine
(pprof) web  # Visual graph of goroutine stacks

# Use trace to see goroutine lifetimes
go test -trace=trace.out -run=TestMyFunction
go tool trace trace.out
```

**References:**

- [context package](https://pkg.go.dev/context)
- [Go Concurrency Patterns: Context](https://go.dev/blog/context)
- [goleak - goroutine leak detector](https://github.com/uber-go/goleak)
