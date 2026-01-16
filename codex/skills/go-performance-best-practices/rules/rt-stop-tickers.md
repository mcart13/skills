---
title: Stop Tickers
impact: MEDIUM
impactDescription: Leaked tickers hold goroutines and timers forever - 1000 leaks = 1000 goroutines
tags: rt, go, performance, timer, ticker, leak, goroutine, resource
---

## Stop Tickers

time.NewTicker creates a goroutine that sends to the ticker's channel at regular intervals. If not stopped, this goroutine runs forever, consuming memory and CPU. Unlike time.Timer, tickers don't stop automatically after firing - they keep ticking until explicitly stopped.

**Impact**: Resource leak over time

- Each unstopped ticker: 1 goroutine leaked
- Goroutine: ~2KB stack minimum
- Timer resources held by runtime
- 1000 leaked tickers: 2MB+ memory, timer wheel bloat
- Eventually: OOM or performance degradation

**Resource usage:**

| Resource        | Per Ticker | 1000 Leaked Tickers |
| --------------- | ---------- | ------------------- |
| Goroutine stack | ~2KB       | ~2MB                |
| Timer entry     | ~100 bytes | ~100KB              |
| Channel         | ~100 bytes | ~100KB              |
| **Total**       | ~2.2KB     | ~2.2MB              |

**Incorrect (ticker leak):**

```go
func periodicTask() {
  t := time.NewTicker(time.Second)
  for range t.C {
    doWork()
    if shouldStop() {
      return  // Ticker still running!
    }
  }
}
// Ticker goroutine leaked, runs forever
```

**Correct (ticker stopped):**

```go
func periodicTask() {
  t := time.NewTicker(time.Second)
  defer t.Stop()  // Always stop on exit
  for range t.C {
    doWork()
    if shouldStop() {
      return  // defer runs, ticker stopped
    }
  }
}
```

**BOMvault example:**

```go
// In vulnerability-enricher, periodic CVE refresh
type CVERefresher struct {
  interval time.Duration
  client   *NVDClient
  done     chan struct{}
}

// WRONG: Ticker leak on context cancellation
func (r *CVERefresher) StartBad(ctx context.Context) {
  ticker := time.NewTicker(r.interval)
  // No defer ticker.Stop()!

  for {
    select {
    case <-ticker.C:
      r.refreshCVEs()
    case <-ctx.Done():
      return  // Ticker keeps ticking!
    }
  }
}

// RIGHT: Properly stopped ticker
func (r *CVERefresher) StartGood(ctx context.Context) {
  ticker := time.NewTicker(r.interval)
  defer ticker.Stop()

  for {
    select {
    case <-ticker.C:
      r.refreshCVEs()
    case <-ctx.Done():
      return  // defer stops ticker
    }
  }
}

// Over 1 hour with 1 request/minute creating refreshers:
// Without Stop: 60 leaked goroutines
// With Stop: 0 leaked goroutines
```

**Common ticker leak patterns:**

```go
// Pattern 1: Return without stop
func process() {
  t := time.NewTicker(time.Second)
  for range t.C {
    if done {
      return  // LEAK!
    }
  }
}

// Pattern 2: Break without stop
func process() {
  t := time.NewTicker(time.Second)
  for range t.C {
    if done {
      break  // LEAK!
    }
  }
  // Ticker still running here
}

// Pattern 3: Panic path
func process() {
  t := time.NewTicker(time.Second)
  setup()  // May panic!
  defer t.Stop()  // Never reached if setup panics
  // ...
}

// Pattern 4: Error return path
func process() error {
  t := time.NewTicker(time.Second)
  if err := validate(); err != nil {
    return err  // LEAK! defer not set yet
  }
  defer t.Stop()
  // ...
}
```

**Correct patterns:**

```go
// Pattern 1: defer immediately after creation
func process() {
  t := time.NewTicker(time.Second)
  defer t.Stop()  // First thing after creation
  for range t.C {
    if done {
      return  // Safe: defer runs
    }
  }
}

// Pattern 2: Named return for complex flows
func process() (err error) {
  t := time.NewTicker(time.Second)
  defer t.Stop()

  if err = validate(); err != nil {
    return  // Safe: defer runs
  }
  // ...
  return nil
}

// Pattern 3: Explicit stop in select
func process(ctx context.Context) {
  t := time.NewTicker(time.Second)
  defer t.Stop()

  for {
    select {
    case <-t.C:
      work()
    case <-ctx.Done():
      return  // Safe: defer runs
    }
  }
}
```

**Timer vs Ticker:**

```go
// Timer: fires once, then stops
timer := time.NewTimer(time.Second)
<-timer.C  // Receives once, timer is now stopped
// No leak even without Stop()

// Ticker: fires repeatedly, never stops
ticker := time.NewTicker(time.Second)
<-ticker.C  // Receives, but ticker continues
<-ticker.C  // Receives again
// MUST call ticker.Stop()

// However, both should call Stop() for cleanliness
// Timer.Stop() returns false if already fired
// Ticker.Stop() releases resources
```

**time.Tick vs time.NewTicker:**

```go
// time.Tick - NEVER use in functions (no way to stop!)
func bad() {
  for range time.Tick(time.Second) {  // Can't stop this!
    work()
  }
}
// This is only OK for infinite loops in main()

// time.NewTicker - use this instead
func good() {
  t := time.NewTicker(time.Second)
  defer t.Stop()
  for range t.C {
    work()
  }
}

// go vet warns about time.Tick in non-main functions
// $ go vet ./...
// call to time.Tick leaks the underlying ticker
```

**Resetting tickers:**

```go
// Go 1.15+: Reset method
func process(ctx context.Context, interval time.Duration) {
  t := time.NewTicker(interval)
  defer t.Stop()

  for {
    select {
    case <-t.C:
      // Dynamic interval adjustment
      newInterval := calculateInterval()
      t.Reset(newInterval)
      work()
    case <-ctx.Done():
      return
    }
  }
}
```

**Detecting ticker leaks:**

```go
// 1. Monitor goroutine count
import "runtime"

func monitorGoroutines() {
  ticker := time.NewTicker(10 * time.Second)
  defer ticker.Stop()
  for range ticker.C {
    log.Printf("Goroutines: %d", runtime.NumGoroutine())
  }
}
// Growing count over time = likely leaks

// 2. pprof goroutine profile
// Look for goroutines stuck in time.Ticker.loop
go tool pprof http://localhost:8080/debug/pprof/goroutine

// 3. goleak in tests
import "go.uber.org/goleak"

func TestMain(m *testing.M) {
  goleak.VerifyTestMain(m)
}
```

**Gotchas:**

```go
// WRONG: Stop doesn't drain the channel
t := time.NewTicker(time.Second)
time.Sleep(2 * time.Second)  // Two ticks queued
t.Stop()
// Channel may still have pending ticks!

// RIGHT: Drain after stop if needed
t := time.NewTicker(time.Second)
time.Sleep(2 * time.Second)
t.Stop()
// Drain any pending ticks
select {
case <-t.C:
default:
}

// WRONG: Using stopped ticker
t := time.NewTicker(time.Second)
t.Stop()
<-t.C  // Blocks forever! Channel never closed

// RIGHT: Don't receive after stop
t := time.NewTicker(time.Second)
defer t.Stop()
for {
  select {
  case <-t.C:
    // ...
  case <-done:
    return  // Stop via defer, don't receive more
  }
}
```

**Ticker in struct:**

```go
// Struct with ticker should have cleanup method
type Worker struct {
  ticker *time.Ticker
  done   chan struct{}
}

func NewWorker(interval time.Duration) *Worker {
  return &Worker{
    ticker: time.NewTicker(interval),
    done:   make(chan struct{}),
  }
}

func (w *Worker) Start() {
  go func() {
    defer w.ticker.Stop()  // Clean up when goroutine exits
    for {
      select {
      case <-w.ticker.C:
        w.doWork()
      case <-w.done:
        return
      }
    }
  }()
}

func (w *Worker) Stop() {
  close(w.done)  // Signals goroutine to exit
}
```

**Profiling ticker leaks:**

```bash
# Check goroutine count over time
watch -n5 'curl -s localhost:8080/debug/vars | jq .cmdline,.goroutines'

# Profile goroutines - look for time.Ticker related stacks
go tool pprof http://localhost:8080/debug/pprof/goroutine
(pprof) top
(pprof) list NewTicker

# Look for:
# runtime.gopark (blocked on channel)
# time.(*Ticker).Reset or time.sendTime
# Many identical stacks = leaked tickers

# Use goleak in tests
go test -v ./... 2>&1 | grep -i leak
```

**References:**

- [time.Ticker documentation](https://pkg.go.dev/time#Ticker)
- [time.Tick documentation](https://pkg.go.dev/time#Tick)
- [goleak - goroutine leak detector](https://github.com/uber-go/goleak)
