---
title: Capture Heap Profiles
impact: CRITICAL
impactDescription: Finds memory allocation hotspots - often more impactful than CPU optimization
tags: prof, go, performance, pprof, memory, heap, gc
---

## Capture Heap Profiles

Heap profiling shows WHERE memory is being allocated, not just HOW MUCH. This is critical because allocation patterns drive GC behavior - and GC pauses cause latency spikes. A heap profile can reveal a single line of code responsible for 80% of your memory churn.

**Impact**: Identifies allocation hotspots for targeted optimization

- Shows exact source lines causing allocations
- Distinguishes between allocation rate (alloc_objects) and memory pressure (inuse_space)
- Reveals hidden allocations from JSON, logging, string ops, etc.
- Essential for reducing GC pressure in high-throughput services

**Quick start (benchmark profiling):**

```bash
# Generate memory profile during benchmark
go test -bench=BenchmarkProcess -memprofile=mem.prof

# Analyze allocations (number of objects allocated)
go tool pprof -alloc_objects mem.prof
(pprof) top 10          # Top allocators by object count

# Analyze memory pressure (bytes allocated)
go tool pprof -alloc_space mem.prof
(pprof) top 10          # Top allocators by bytes

# Web UI with flame graph
go tool pprof -http=:8080 mem.prof
```

**Production profiling (HTTP server):**

```bash
# Current heap state (what's in memory now)
go tool pprof http://localhost:8080/debug/pprof/heap

# Total allocations since start (even if freed)
curl -s 'http://localhost:8080/debug/pprof/heap?debug=1' | head -100
```

**Four heap profile views:**

| View            | pprof Flag       | Shows                   | Use When                  |
| --------------- | ---------------- | ----------------------- | ------------------------- |
| `alloc_objects` | `-alloc_objects` | Total objects allocated | Reducing GC frequency     |
| `alloc_space`   | `-alloc_space`   | Total bytes allocated   | Reducing memory traffic   |
| `inuse_objects` | `-inuse_objects` | Currently live objects  | Finding memory leaks      |
| `inuse_space`   | `-inuse_space`   | Currently used memory   | Reducing memory footprint |

**Programmatic heap profiling:**

```go
import (
  "os"
  "runtime"
  "runtime/pprof"
)

func captureHeapProfile(filename string) error {
  f, err := os.Create(filename)
  if err != nil {
    return err
  }
  defer f.Close()

  // Ensure heap stats are up-to-date
  runtime.GC()

  return pprof.WriteHeapProfile(f)
}

// Call after specific operations to isolate allocations:
// captureHeapProfile("before_process.prof")
// processLargeDataset()
// captureHeapProfile("after_process.prof")
// go tool pprof -diff_base=before_process.prof after_process.prof
```

**Reading heap profile output:**

```
(pprof) top 10 -alloc_objects
Showing nodes accounting for 1234567 objects, 85% of 1452341 total
      flat  flat%   sum%        cum   cum%
   523456 36.03% 36.03%    523456 36.03%  encoding/json.Unmarshal
   234567 16.15% 52.18%    234567 16.15%  fmt.Sprintf
   156789 10.80% 62.98%    345678 23.80%  strings.Split
```

**Red flags in heap profiles:**

| Pattern                  | Problem                         | Solution                  |
| ------------------------ | ------------------------------- | ------------------------- |
| High `json.Unmarshal`    | JSON creates many small objects | jsoniter, sonic, code gen |
| High `fmt.Sprintf`       | Format strings allocate         | strconv, strings.Builder  |
| High `strings.Split`     | Creates slice + strings         | strings.Index loops       |
| High `[]byte(string)`    | String/byte conversion          | Stay in one domain        |
| High `append`            | Slice growth                    | Preallocate with make     |
| High `runtime.makeslice` | Many slice allocations          | Preallocate, reuse        |

**BOMvault example:**

```go
// In graph-ingest, profile SBOM component extraction
func profileComponentExtraction() {
  // Generate realistic load
  sboms := loadTestSBOMs(100)

  // Capture baseline
  runtime.GC()
  pprof.WriteHeapProfile(mustCreate("before.prof"))

  // Process SBOMs
  for _, sbom := range sboms {
    extractComponents(sbom)
  }

  // Capture after processing
  runtime.GC()
  pprof.WriteHeapProfile(mustCreate("after.prof"))
}

// Analyze:
// go tool pprof -diff_base=before.prof after.prof
//
// Finding: 68% of allocations from json.Unmarshal
// Solution: Use streaming JSON decoder with pre-allocated buffers
//
// Before: 45000 allocs/SBOM, 2.3MB allocated
// After:  1200 allocs/SBOM, 156KB allocated (37x fewer allocs)
```

**Finding memory leaks:**

```bash
# Take heap snapshots at intervals
curl -o t0.prof http://localhost:8080/debug/pprof/heap
sleep 300
curl -o t5.prof http://localhost:8080/debug/pprof/heap
sleep 300
curl -o t10.prof http://localhost:8080/debug/pprof/heap

# Compare: what's growing?
go tool pprof -diff_base=t0.prof t10.prof
(pprof) top -inuse_space

# Look for objects with inuse > alloc (impossible to free)
# Common causes: global caches, unclosed channels, goroutine leaks
```

**Common leak patterns:**

```go
// Leak: Goroutine leak (blocked on channel forever)
func leak() {
  ch := make(chan int)
  go func() {
    val := <-ch  // Blocks forever if ch is never written/closed
    process(val)
  }()
  // ch never written to, goroutine leaks
}

// Leak: Slice header retains large backing array
func leak(data []byte) []byte {
  return data[:10]  // Retains entire backing array
}

// Fixed: Copy small slice
func noLeak(data []byte) []byte {
  small := make([]byte, 10)
  copy(small, data[:10])
  return small
}

// Leak: Map entries never deleted
var cache = make(map[string][]byte)  // Grows forever
```

**When to use each profile type:**

| Symptom                | Profile Type                      |
| ---------------------- | --------------------------------- |
| High GC frequency      | `alloc_objects`                   |
| High memory bandwidth  | `alloc_space`                     |
| Memory grows over time | `inuse_space` (compare over time) |
| OOM kills              | `inuse_space` at peak             |
| GC pauses (STW)        | `inuse_objects` (live heap size)  |

**Heap profiling settings:**

```go
// Adjust sampling rate (default: 512KB)
runtime.MemProfileRate = 1  // Profile every allocation (slow!)
runtime.MemProfileRate = 512 * 1024  // Default: sample ~every 512KB
```

**References:**

- [runtime/pprof documentation](https://pkg.go.dev/runtime/pprof)
- [Go memory management](https://go.dev/blog/ismmkeynote)
- [Finding memory leaks in Go](https://medium.com/golangspec/finding-memory-leaks-in-go-programs-c84a8a0f4f93)
