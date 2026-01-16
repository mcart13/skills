---
title: Tune GOGC for Latency vs Memory
impact: HIGH
impactDescription: GOGC=50 halves peak memory but doubles GC frequency
tags: gc, go, performance, memory, latency, tuning
---

## Tune GOGC for Latency vs Memory

GOGC controls GC triggering: it's the ratio of new heap allocations to live heap that triggers the next GC. Default GOGC=100 means GC runs when heap has grown 100% since last collection. Lower values reduce memory but increase CPU overhead; higher values use more memory but reduce GC pauses.

**Impact**: Direct tradeoff between memory usage and GC overhead

- GOGC=100 (default): heap can grow to 2x live data before GC
- GOGC=50: heap limited to 1.5x live data, 2x GC frequency
- GOGC=200: heap can grow to 3x live data, 0.5x GC frequency
- Each GC pause: typically 0.1-1ms with concurrent GC

**GOGC tradeoffs:**

| GOGC | Peak Memory | GC Frequency | Best For              |
| ---- | ----------- | ------------ | --------------------- |
| 25   | ~1.25x live | 4x normal    | Memory-constrained    |
| 50   | ~1.5x live  | 2x normal    | Balance, containers   |
| 100  | ~2x live    | Normal       | Default, most apps    |
| 200  | ~3x live    | 0.5x normal  | Throughput-focused    |
| 400  | ~5x live    | 0.25x normal | Batch processing      |
| off  | Unbounded   | No GC        | Short-lived processes |

**How GOGC works:**

```go
// GC triggers when:
// heap_live + (heap_live * GOGC/100) <= heap_alloc

// With 100MB live data:
// GOGC=100: GC at 200MB (100 + 100*100/100)
// GOGC=50:  GC at 150MB (100 + 100*50/100)
// GOGC=200: GC at 300MB (100 + 100*200/100)
```

**Incorrect (blindly using defaults):**

```bash
# 256MB container with 100MB live heap
# GOGC=100 allows growth to 200MB
# Spikes can push to 250MB+ = OOM risk
GOGC=100 ./service
```

**Correct (tuned for container):**

```bash
# Limit growth to 150MB with GOGC=50
GOGC=50 ./service
```

**Setting GOGC in code:**

```go
import "runtime/debug"

func main() {
  // Reduce memory usage, accept more GC
  debug.SetGCPercent(50)

  // Or for batch processing - maximize throughput
  debug.SetGCPercent(200)

  serve()
}
```

**Combining GOGC and GOMEMLIMIT:**

```go
// Best practice for containers: use both
func main() {
  // GOMEMLIMIT: hard ceiling
  debug.SetMemoryLimit(400 << 20)  // 400MB

  // GOGC: normal growth rate
  debug.SetGCPercent(100)  // Default is usually fine with GOMEMLIMIT

  // GOMEMLIMIT overrides GOGC as heap approaches limit
  serve()
}

// Recommended settings for different scenarios:
// Memory-constrained: GOMEMLIMIT=X, GOGC=50
// Throughput-focused: GOMEMLIMIT=X, GOGC=200
// Balanced: GOMEMLIMIT=X, GOGC=100 (let GOMEMLIMIT handle ceiling)
```

**BOMvault example:**

```go
// In vulnerability-enricher, processing large CVE lists
func main() {
  // Container: 512MB
  // Expected live heap: 150MB (CVE cache)
  // With GOGC=100: peak could reach 300MB
  // With GOGC=50: peak limited to ~225MB

  debug.SetMemoryLimit(460 << 20)  // 90% of 512MB
  debug.SetGCPercent(50)           // More aggressive GC

  log.Printf("GOGC=%d, GOMEMLIMIT=%d",
    debug.SetGCPercent(-1),
    debug.SetMemoryLimit(-1))

  server.Run()
}

// Processing 50K CVEs:
// GOGC=100: Peak 340MB, 12 GC cycles, 15ms total pause
// GOGC=50: Peak 210MB, 24 GC cycles, 28ms total pause
// Choose based on whether memory or latency matters more
```

**GOGC=off for short-lived processes:**

```go
// For CLI tools that allocate heavily and exit quickly
func main() {
  debug.SetGCPercent(-1)  // Disable GC entirely

  // Process data...
  // All memory freed on process exit

  // WARNING: Only for short-lived processes!
  // Long-running services will OOM
}
```

**Dynamic GOGC adjustment:**

```go
// Adjust based on current load
type AdaptiveGC struct {
  mu       sync.Mutex
  lowLoad  int // GOGC when idle
  highLoad int // GOGC when busy
}

func (a *AdaptiveGC) SetHighLoad() {
  a.mu.Lock()
  defer a.mu.Unlock()
  // When busy: fewer GC pauses, accept more memory
  debug.SetGCPercent(a.highLoad)
}

func (a *AdaptiveGC) SetLowLoad() {
  a.mu.Lock()
  defer a.mu.Unlock()
  // When idle: reclaim memory
  debug.SetGCPercent(a.lowLoad)
}
```

**Measuring GC impact:**

```bash
# Enable GC tracing
GODEBUG=gctrace=1 ./service

# Output format:
# gc 1 @0.012s 2%: 0.026+0.45+0.024 ms clock, 0.21+0.40/0.88/0+0.19 ms cpu, 4->4->0 MB, 5 MB goal, 8 P

# Key fields:
# 2% - GC is 2% of total CPU
# 0.45 ms - mark phase duration
# 4->4->0 MB - heap before, heap after, live data
# 5 MB goal - target heap size
```

**Benchmark to find optimal GOGC:**

```go
func BenchmarkProcessing(b *testing.B) {
  for _, gogc := range []int{25, 50, 100, 200} {
    b.Run(fmt.Sprintf("GOGC=%d", gogc), func(b *testing.B) {
      debug.SetGCPercent(gogc)
      b.ResetTimer()
      for i := 0; i < b.N; i++ {
        processData()
      }
      b.ReportMetric(float64(runtime.MemStats.HeapAlloc), "heap_bytes")
    })
  }
}
```

**When to adjust GOGC:**

| Symptom            | Action                                  |
| ------------------ | --------------------------------------- |
| High memory usage  | Lower GOGC (50-75)                      |
| Too many GC pauses | Raise GOGC (150-200)                    |
| OOM in container   | Lower GOGC + set GOMEMLIMIT             |
| Batch job too slow | Raise GOGC or use GOGC=off              |
| Latency spikes     | Lower GOGC (smaller, more frequent GCs) |

**Profiling commands:**

```bash
# Check GC percentage of CPU
go tool pprof -http=:8080 http://localhost:8080/debug/pprof/profile?seconds=30
# Look for runtime.gcBgMarkWorker, runtime.gcDrain

# Monitor GC frequency
curl http://localhost:8080/debug/vars | jq '.memstats.NumGC'

# Full GC trace
GODEBUG=gctrace=1,gcpacertrace=1 ./service 2>&1 | head -100
```

**References:**

- [A Guide to the Go Garbage Collector](https://go.dev/doc/gc-guide)
- [runtime/debug.SetGCPercent](https://pkg.go.dev/runtime/debug#SetGCPercent)
- [Go GC: Latency Problem Solved](https://blog.twitch.tv/en/2019/04/10/go-memory-ballast-how-i-learnt-to-stop-worrying-and-love-the-heap/)
