---
title: Set GOMEMLIMIT for Container Memory
impact: HIGH
impactDescription: Prevents OOM kills in containers - GC becomes aware of actual memory limit
tags: gc, go, performance, memory, container, kubernetes
---

## Set GOMEMLIMIT for Container Memory

By default, the Go runtime has no knowledge of container memory limits. It may grow heap until the container is OOM-killed. GOMEMLIMIT (Go 1.19+) tells the runtime a soft memory ceiling, causing more aggressive GC as it approaches the limit rather than triggering OOM.

**Impact**: Prevents container OOM kills and memory spikes

- Without limit: heap grows until OOM kill
- With limit: GC runs more frequently near limit
- Soft limit: may exceed temporarily, but GC prioritizes reclaiming
- Critical for containerized services with memory limits
- Recommended: 80-90% of container memory limit

**Container memory behavior:**

| Scenario        | Heap at 50% | Heap at 80%   | Heap at 100%       |
| --------------- | ----------- | ------------- | ------------------ |
| No GOMEMLIMIT   | Normal GC   | Normal GC     | OOM Kill           |
| With GOMEMLIMIT | Normal GC   | Aggressive GC | Very aggressive GC |

**Incorrect (container unaware):**

```go
// Container has 512MB limit, Go doesn't know
func main() {
  serve()  // May grow to 600MB and get OOM killed
}
```

**Correct (memory limit set):**

```go
import "runtime/debug"

func main() {
  // Set to 90% of container limit (512MB * 0.9 = 460MB)
  debug.SetMemoryLimit(460 << 20)
  serve()
}
```

**Environment variable (preferred for containers):**

```dockerfile
# In Dockerfile or Kubernetes deployment
ENV GOMEMLIMIT=460MiB

# Or in Kubernetes
env:
  - name: GOMEMLIMIT
    value: "460MiB"
```

**Auto-calculate from cgroup (production pattern):**

```go
import (
  "os"
  "runtime/debug"
  "strconv"
)

func init() {
  // Read container memory limit from cgroup
  limit, err := readCgroupMemoryLimit()
  if err == nil && limit > 0 {
    // Use 90% of limit for Go heap
    debug.SetMemoryLimit(int64(float64(limit) * 0.9))
  }
}

func readCgroupMemoryLimit() (int64, error) {
  // cgroup v2
  data, err := os.ReadFile("/sys/fs/cgroup/memory.max")
  if err != nil {
    // cgroup v1 fallback
    data, err = os.ReadFile("/sys/fs/cgroup/memory/memory.limit_in_bytes")
  }
  if err != nil {
    return 0, err
  }
  s := strings.TrimSpace(string(data))
  if s == "max" || s == "9223372036854771712" {
    return 0, nil  // No limit set
  }
  return strconv.ParseInt(s, 10, 64)
}
```

**Using automaxprocs + automemlimit:**

```go
import (
  _ "go.uber.org/automaxprocs"
  _ "github.com/KimMachineGun/automemlimit"
)

func main() {
  // automaxprocs: sets GOMAXPROCS to container CPU limit
  // automemlimit: sets GOMEMLIMIT to container memory limit
  serve()
}
```

**BOMvault example:**

```go
// In graph-ingest, running in 1GB container
func main() {
  // Container limit: 1GB
  // Reserve 10% for non-heap (goroutine stacks, etc)
  debug.SetMemoryLimit(900 << 20)  // 900MB

  // Alternative: use environment variable in Kubernetes
  // env:
  //   - name: GOMEMLIMIT
  //     value: "900MiB"

  log.Printf("GOMEMLIMIT set to %d bytes", debug.SetMemoryLimit(-1))

  server.Run()
}

// Processing large SBOMs:
// Without GOMEMLIMIT: OOM killed at ~1.2GB
// With GOMEMLIMIT=900MB: GC kicks in, stays under 950MB
```

**How GOMEMLIMIT affects GC:**

```go
// GOMEMLIMIT creates a "memory goal" that influences GOGC
// As heap approaches limit, effective GOGC decreases

// Example with GOMEMLIMIT=500MB:
// - Heap at 100MB: GOGC=100 (normal)
// - Heap at 300MB: GOGC effectively ~66 (more frequent GC)
// - Heap at 450MB: GOGC effectively ~11 (very frequent GC)
// - Heap at 490MB: GC runs almost continuously

// The formula:
// effectiveGOGC = GOGC * (1 - heapSize/GOMEMLIMIT)
```

**Choosing the right limit:**

| Container Memory | GOMEMLIMIT | Notes                      |
| ---------------- | ---------- | -------------------------- |
| 256MB            | 200-230MB  | Small service, tight limit |
| 512MB            | 400-460MB  | Typical microservice       |
| 1GB              | 800-900MB  | Data processing service    |
| 2GB+             | 80-90%     | More headroom is fine      |

**Why not 100%:**

```go
// Leave headroom for:
// - Goroutine stacks (2KB-1MB each, outside heap)
// - Runtime metadata
// - CGO allocations
// - File descriptors, network buffers
// - Memory fragmentation

// 80-90% is safe; 95%+ risks OOM on spikes
```

**Monitoring memory with GOMEMLIMIT:**

```go
import "runtime/metrics"

func getMemoryMetrics() {
  // Read runtime/metrics for detailed GC stats
  samples := make([]metrics.Sample, 3)
  samples[0].Name = "/gc/heap/goal:bytes"
  samples[1].Name = "/memory/classes/total:bytes"
  samples[2].Name = "/gc/cycles/total:gc-cycles"

  metrics.Read(samples)

  log.Printf("Heap goal: %d", samples[0].Value.Uint64())
  log.Printf("Total memory: %d", samples[1].Value.Uint64())
  log.Printf("GC cycles: %d", samples[2].Value.Uint64())
}
```

**When NOT to set GOMEMLIMIT:**

```go
// 1. No container/VM memory limit
// Setting arbitrary limit can hurt performance

// 2. Batch jobs that should use all memory
// Short-lived processes that exit quickly

// 3. Already using GOGC=off
// Can't combine "no GC" with memory limit effectively

// 4. Very small limits (<50MB)
// Go needs minimum ~10-20MB for runtime itself
```

**Profiling memory behavior:**

```bash
# Check current GOMEMLIMIT
go tool pprof -http=:8080 http://localhost:8080/debug/pprof/heap
# Look at "GOMEMLIMIT" in the header

# Monitor heap size approaching limit
curl http://localhost:8080/debug/vars | jq '.memstats.HeapAlloc'

# Enable GC tracing
GODEBUG=gctrace=1 ./service
# Output shows GC frequency and heap size
```

**References:**

- [runtime/debug.SetMemoryLimit](https://pkg.go.dev/runtime/debug#SetMemoryLimit)
- [A Guide to the Go Garbage Collector](https://go.dev/doc/gc-guide)
- [GOMEMLIMIT proposal](https://github.com/golang/go/issues/48409)
- [automemlimit](https://github.com/KimMachineGun/automemlimit)
