---
title: Avoid Busy Loops
impact: MEDIUM
impactDescription: Can consume 100% CPU and starve other goroutines - scheduler nightmare
tags: rt, go, performance, cpu, scheduler, goroutine, spin
---

## Avoid Busy Loops

A busy loop (spin loop) continuously checks a condition without yielding to the scheduler. This wastes CPU cycles, generates heat, and can starve other goroutines. Go's cooperative scheduler relies on goroutines yielding at certain points - a tight loop without yields can monopolize a CPU core.

**Impact**: CPU waste and scheduler starvation

- Busy loop: 100% CPU usage, 0% useful work
- Starves other goroutines on same P (processor)
- Prevents garbage collection checkpoints
- Battery drain on mobile/laptop
- Cloud cost waste (CPU billing)

**CPU usage comparison:**

| Pattern             | CPU Usage | Scheduler Impact   | Battery    |
| ------------------- | --------- | ------------------ | ---------- |
| Busy loop           | 100%      | Starves other work | Drains     |
| `time.Sleep` poll   | ~1%       | Yields but wastes  | Acceptable |
| Channel receive     | 0%        | Optimal            | Minimal    |
| `sync.Cond.Wait()`  | 0%        | Optimal            | Minimal    |
| `runtime.Gosched()` | ~50%      | Yields but spins   | Poor       |

**Incorrect (busy loop with default):**

```go
// This spins at 100% CPU when channel is empty
func drain(ch <-chan int) {
  for {
    select {
    case v := <-ch:
      process(v)
    default:
      // Busy loop! No blocking, immediate retry
    }
  }
}
// CPU: 100% even when no data
```

**Correct (blocking channel receive):**

```go
func drain(ch <-chan int) {
  for v := range ch {
    process(v)
  }
}
// CPU: 0% when waiting, only active when data arrives
```

**Incorrect (polling loop):**

```go
// Polls condition every iteration
func waitForReady(ready *bool) {
  for !*ready {
    // Busy loop!
  }
}
// CPU: 100% while waiting
```

**Correct (use sync primitives):**

```go
func waitForReady(cond *sync.Cond) {
  cond.L.Lock()
  for !ready {
    cond.Wait()  // Releases lock, sleeps until signaled
  }
  cond.L.Unlock()
}
// CPU: 0% while waiting
```

**BOMvault example:**

```go
// In alert-writer, consuming alerts from NATS
type AlertConsumer struct {
  alerts  chan *Alert
  done    chan struct{}
}

// WRONG: Busy loop checking for alerts
func (c *AlertConsumer) ProcessBad() {
  for {
    select {
    case alert := <-c.alerts:
      c.writeAlert(alert)
    case <-c.done:
      return
    default:
      // Spin! 100% CPU when no alerts
    }
  }
}

// RIGHT: Block on channels
func (c *AlertConsumer) ProcessGood() {
  for {
    select {
    case alert := <-c.alerts:
      c.writeAlert(alert)
    case <-c.done:
      return
    }
  }
  // CPU: 0% when waiting for alerts
}

// Processing during low traffic:
// Busy loop: 100% CPU, hot container, $$$ wasted
// Blocking: 0% CPU, cool container, minimal cost
```

**Common busy loop patterns to avoid:**

```go
// Pattern 1: select with default (spinning)
for {
  select {
  case <-ch:
    // ...
  default:
    // SPIN!
  }
}

// Pattern 2: empty for loop
for condition() {
  // No sleep, no channel, no yield
}

// Pattern 3: atomic polling
for atomic.LoadInt32(&flag) == 0 {
  // SPIN!
}

// Pattern 4: mutex trylock spinning
for !mu.TryLock() {
  // SPIN!
}
```

**Correct alternatives:**

```go
// Alternative 1: Remove default (blocking select)
for {
  select {
  case v := <-ch:
    process(v)
  case <-ctx.Done():
    return
  }
}

// Alternative 2: Use time.Sleep if polling needed
for condition() {
  time.Sleep(10 * time.Millisecond)  // Yield to scheduler
}

// Alternative 3: Use sync.Cond for signaling
cond.L.Lock()
for !condition() {
  cond.Wait()
}
cond.L.Unlock()

// Alternative 4: Use channel for flag
<-readyCh  // Blocks until signaled

// Alternative 5: Context with timeout
ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
defer cancel()
select {
case <-readyCh:
  // ready
case <-ctx.Done():
  // timeout
}
```

**When busy loop is acceptable:**

```go
// 1. Spin locks for very short critical sections (expert only)
type spinLock uint32

func (l *spinLock) Lock() {
  for !atomic.CompareAndSwapUint32((*uint32)(l), 0, 1) {
    runtime.Gosched()  // At least yield!
  }
}

// 2. Benchmarking (intentionally measuring tight loops)
func BenchmarkTightLoop(b *testing.B) {
  for i := 0; i < b.N; i++ {
    // intentional tight loop for measurement
  }
}

// 3. Very short waits with known bounded time
// (prefer time.Sleep even here)
deadline := time.Now().Add(100 * time.Microsecond)
for time.Now().Before(deadline) {
  runtime.Gosched()
}
```

**Detecting busy loops:**

```go
// High CPU in pprof but no useful work visible
// Look for functions with high self time but no I/O

// Symptoms:
// - CPU usage stays at N*100% (N = GOMAXPROCS)
// - Low throughput despite high CPU
// - Other goroutines starved
// - GC can't run (no preemption points)
```

**runtime.Gosched() is not a fix:**

```go
// WRONG: Adding Gosched to busy loop
for !ready {
  runtime.Gosched()  // Still spinning, just slower
}
// CPU: ~50% instead of 100%, still wasteful

// RIGHT: Use proper synchronization
<-readyCh  // CPU: 0%
```

**Gotchas:**

```go
// WRONG: Assuming select without default blocks
for {
  select {
  case v, ok := <-ch:
    if !ok {
      return  // Channel closed
    }
    process(v)
  }
}
// This DOES block correctly - no default means blocking

// WRONG: Using time.After in loop (allocates each iteration)
for {
  select {
  case <-ch:
    // ...
  case <-time.After(time.Second):  // Allocates timer every loop!
    // ...
  }
}

// RIGHT: Reuse timer
timer := time.NewTimer(time.Second)
defer timer.Stop()
for {
  select {
  case <-ch:
    if !timer.Stop() {
      <-timer.C
    }
    timer.Reset(time.Second)
  case <-timer.C:
    timer.Reset(time.Second)
    // ...
  }
}
```

**Worker pool without busy loop:**

```go
// RIGHT: Workers block on job channel
func worker(jobs <-chan Job, results chan<- Result) {
  for job := range jobs {  // Blocks when no jobs
    results <- process(job)
  }
}

func pool(numWorkers int, jobs <-chan Job) <-chan Result {
  results := make(chan Result, numWorkers)
  var wg sync.WaitGroup
  for i := 0; i < numWorkers; i++ {
    wg.Add(1)
    go func() {
      defer wg.Done()
      worker(jobs, results)
    }()
  }
  go func() {
    wg.Wait()
    close(results)
  }()
  return results
}
```

**Profiling CPU for busy loops:**

```bash
# CPU profile - busy loop shows high self time
go tool pprof -http=:8080 http://localhost:8080/debug/pprof/profile?seconds=30

# Look for:
# - Functions with high "self" time
# - No syscall or I/O in hot path
# - runtime.selectgo not visible (no channel waits)

# Trace for scheduler issues
go tool trace trace.out
# Look for:
# - Goroutines never blocking
# - P (processor) never idle
# - Long spans without preemption

# Quick check: top shows high CPU but low throughput
top -pid $(pgrep myservice)
```

**References:**

- [Effective Go - Concurrency](https://go.dev/doc/effective_go#concurrency)
- [Go scheduler internals](https://www.ardanlabs.com/blog/2018/08/scheduling-in-go-part2.html)
- [sync.Cond documentation](https://pkg.go.dev/sync#Cond)
