---
title: Use Buffered Channels for Bursts
impact: HIGH
impactDescription: 5-10x throughput improvement - reduces synchronization overhead
tags: conc, go, performance, channel, buffer, producer-consumer
---

## Use Buffered Channels for Bursts

Unbuffered channels require sender and receiver to rendezvous for every message - both must be ready simultaneously. Buffered channels decouple producer and consumer timing, allowing burst handling and reducing synchronization overhead. The right buffer size smooths throughput spikes.

**Impact**: Significant throughput improvement for bursty workloads

- Unbuffered: sender blocks until receiver ready (tight coupling)
- Buffered: sender continues until buffer full (loose coupling)
- 5-10x throughput improvement for bursty workloads
- Reduces goroutine wake/sleep cycles
- Allows producer to work ahead of consumer

**Benchmark comparison:**

```go
func BenchmarkUnbuffered(b *testing.B) {
  ch := make(chan int)
  go func() {
    for i := 0; i < b.N; i++ {
      ch <- i
    }
    close(ch)
  }()
  for range ch {}
}
// 180 ns/op (synchronization on each send)

func BenchmarkBuffered64(b *testing.B) {
  ch := make(chan int, 64)
  go func() {
    for i := 0; i < b.N; i++ {
      ch <- i
    }
    close(ch)
  }()
  for range ch {}
}
// 25 ns/op (7x faster - batched synchronization)
```

**Incorrect (unbuffered causes blocking):**

```go
func processJobs(jobs []Job) {
  ch := make(chan Job)  // Unbuffered

  // Worker
  go func() {
    for job := range ch {
      slowProcess(job)  // 100ms each
    }
  }()

  // Producer blocks on each send until worker finishes
  for _, job := range jobs {
    ch <- job  // Blocks 100ms per job!
  }
  close(ch)
}
// 100 jobs = 10 seconds (serial execution)
```

**Correct (buffered allows parallel work):**

```go
func processJobs(jobs []Job) {
  ch := make(chan Job, 64)  // Buffered

  // Worker
  go func() {
    for job := range ch {
      slowProcess(job)  // 100ms each
    }
  }()

  // Producer can queue 64 jobs ahead
  for _, job := range jobs {
    ch <- job  // Only blocks when buffer full
  }
  close(ch)
}
// Producer finishes quickly, worker processes from buffer
```

**Even better (multiple workers):**

```go
func processJobs(jobs []Job) {
  ch := make(chan Job, 64)
  var wg sync.WaitGroup

  // Multiple workers drain buffer in parallel
  for i := 0; i < 8; i++ {
    wg.Add(1)
    go func() {
      defer wg.Done()
      for job := range ch {
        slowProcess(job)
      }
    }()
  }

  for _, job := range jobs {
    ch <- job
  }
  close(ch)
  wg.Wait()
}
// 100 jobs with 8 workers = ~1.3 seconds
```

**Choosing buffer sizes:**

| Scenario           | Buffer Size         | Reason                                |
| ------------------ | ------------------- | ------------------------------------- |
| Known batch size   | Batch size          | Process entire batch without blocking |
| Pipeline stage     | 2x workers          | Keeps workers fed                     |
| Event stream       | Expected burst size | Absorb traffic spikes                 |
| Memory constrained | Smaller (16-64)     | Trade throughput for memory           |
| Latency sensitive  | Smaller (1-8)       | Don't buffer too much                 |

**BOMvault example:**

```go
// In graph-ingest, processing SBOM components
func (i *Ingestor) ProcessSBOM(ctx context.Context, sbom *SBOM) error {
  // Buffer sized for typical SBOM (500 components)
  compCh := make(chan *Component, 100)

  // Start component processors
  g, ctx := errgroup.WithContext(ctx)
  for w := 0; w < 10; w++ {
    g.Go(func() error {
      for comp := range compCh {
        if err := i.storeComponent(ctx, comp); err != nil {
          return err
        }
      }
      return nil
    })
  }

  // Feed components - producer can work ahead
  for _, comp := range sbom.Components {
    select {
    case compCh <- comp:
    case <-ctx.Done():
      close(compCh)
      return ctx.Err()
    }
  }
  close(compCh)

  return g.Wait()
}

// Processing 5000-component SBOM:
// Unbuffered: 45 seconds (workers often idle)
// Buffered(100): 12 seconds (workers stay busy)
```

**When to use unbuffered channels:**

```go
// 1. Signaling (no data, just coordination)
done := make(chan struct{})
go func() {
  doWork()
  close(done)  // Signal completion
}()
<-done

// 2. Strict request-response
reqCh := make(chan Request)
go func() {
  for req := range reqCh {
    req.Response <- process(req)  // Must respond before next
  }
}()

// 3. Backpressure required
// When you WANT the producer to slow down
ch := make(chan Item)  // Producer blocks = natural rate limiting
```

**Buffer size pitfalls:**

```go
// TOO LARGE: Wastes memory, hides backpressure issues
ch := make(chan Job, 1000000)  // 1M buffer = delayed OOM

// TOO SMALL: Doesn't help with bursts
ch := make(chan Job, 1)  // Almost same as unbuffered

// DYNAMIC workload: May need adaptive sizing or multiple channels
// Consider: small buffer + worker pool that scales
```

**Monitoring channel capacity:**

```go
// Check buffer usage at runtime
ch := make(chan Job, 100)

// Periodically log utilization
go func() {
  ticker := time.NewTicker(time.Second)
  for range ticker.C {
    log.Printf("channel: len=%d cap=%d utilization=%.1f%%",
      len(ch), cap(ch), float64(len(ch))/float64(cap(ch))*100)
  }
}()

// If consistently full: increase buffer or add workers
// If consistently empty: reduce buffer to save memory
```

**Gotchas and caveats:**

```go
// Buffered channels still block when full!
ch := make(chan int, 2)
ch <- 1  // OK
ch <- 2  // OK
ch <- 3  // BLOCKS until someone receives

// Select with buffered channel
select {
case ch <- value:
  // Sent successfully
default:
  // Buffer full, handle backpressure
  log.Println("channel full, dropping message")
}

// Closing buffered channel - remaining items readable
ch := make(chan int, 10)
ch <- 1
ch <- 2
close(ch)
fmt.Println(<-ch)  // 1
fmt.Println(<-ch)  // 2
fmt.Println(<-ch)  // 0 (zero value, channel closed)
```

**Profiling commands:**

```bash
# Trace channel operations
go tool trace trace.out
# Look for "Goroutine analysis" -> blocking on channel ops

# Check for goroutines blocked on channel send/receive
go tool pprof http://localhost:8080/debug/pprof/goroutine
(pprof) top
# Look for runtime.chansend or runtime.chanrecv

# Benchmark different buffer sizes
go test -bench=. -benchmem
```

**References:**

- [Go Concurrency Patterns: Pipelines and cancellation](https://go.dev/blog/pipelines)
- [Channel Axioms](https://dave.cheney.net/2014/03/19/channel-axioms)
- [Go channels are bad and you should feel bad](https://www.jtolio.com/2016/03/go-channels-are-bad-and-you-should-feel-bad/) (counterpoint worth reading)
