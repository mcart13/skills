---
title: Capture CPU Profiles
impact: CRITICAL
impactDescription: Identifies exactly which functions consume CPU - 80% of time is typically in 20% of code
tags: prof, go, performance, pprof, cpu
---

## Capture CPU Profiles

CPU profiling reveals where your program spends execution time. Without profiling, optimization is guesswork - you'll often optimize code that doesn't matter while missing the actual bottleneck. Go's pprof makes CPU profiling trivial: one flag generates a profile you can visualize as a flame graph.

**Impact**: Targets optimization effort precisely

- 80% of CPU time is typically in 20% of the code
- Identifies unexpected hotspots (encoding, logging, reflection)
- Shows call chains: not just WHAT is slow, but WHY it's being called
- Prevents wasted effort optimizing cold code

**Quick start (benchmark profiling):**

```bash
# Generate profile during benchmark
go test -bench=BenchmarkProcess -cpuprofile=cpu.prof

# Interactive analysis
go tool pprof cpu.prof
(pprof) top 20          # Top 20 functions by CPU time
(pprof) list Process    # Source-level breakdown of Process function
(pprof) web             # Open flame graph in browser

# Web UI (best for exploration)
go tool pprof -http=:8080 cpu.prof
```

**Production profiling (HTTP server):**

```go
import (
  "net/http"
  _ "net/http/pprof"  // Registers handlers at /debug/pprof/
)

func main() {
  // pprof endpoints automatically available:
  // - /debug/pprof/profile?seconds=30 (CPU profile)
  // - /debug/pprof/heap (memory profile)
  // - /debug/pprof/goroutine (goroutine stacks)
  // - /debug/pprof/trace?seconds=5 (execution trace)

  http.ListenAndServe(":8080", nil)
}
```

**Capture profile from production:**

```bash
# 30-second CPU profile from running server
go tool pprof http://localhost:8080/debug/pprof/profile?seconds=30

# Compare before/after a change
go tool pprof -diff_base=baseline.prof current.prof
```

**Programmatic profiling (for non-HTTP services):**

```go
import (
  "os"
  "runtime/pprof"
)

func main() {
  // Start CPU profile
  f, err := os.Create("cpu.prof")
  if err != nil {
    log.Fatal(err)
  }
  defer f.Close()

  if err := pprof.StartCPUProfile(f); err != nil {
    log.Fatal(err)
  }
  defer pprof.StopCPUProfile()

  // Your workload here
  doWork()
}
```

**Reading pprof output:**

```
(pprof) top 10
Showing nodes accounting for 2.5s, 83% of 3s total
      flat  flat%   sum%        cum   cum%
     1.2s 40.00% 40.00%      1.5s 50.00%  encoding/json.Marshal
     0.5s 16.67% 56.67%      0.5s 16.67%  runtime.mallocgc
     0.3s 10.00% 66.67%      0.3s 10.00%  strings.Contains
```

| Column  | Meaning                                         |
| ------- | ----------------------------------------------- |
| `flat`  | Time spent IN this function (excluding callees) |
| `flat%` | Percentage of total CPU time                    |
| `sum%`  | Cumulative percentage (running total)           |
| `cum`   | Time spent in this function AND its callees     |
| `cum%`  | Cumulative percentage including callees         |

**Red flags in CPU profiles:**

| Pattern                   | Problem                 | Solution                         |
| ------------------------- | ----------------------- | -------------------------------- |
| High `runtime.mallocgc`   | Too many allocations    | Reduce allocs, use sync.Pool     |
| High `encoding/json`      | JSON marshaling is slow | Use jsoniter, code gen, or avoid |
| High `reflect.*`          | Reflection-heavy code   | Use code generation              |
| High `runtime.chanrecv`   | Channel contention      | Buffered channels, batching      |
| High `sync.(*Mutex).Lock` | Lock contention         | RWMutex, sharding, atomics       |

**BOMvault example:**

```go
// In license-enricher, profile the SBOM processing pipeline
func profilePipeline() {
  f, _ := os.Create("pipeline.prof")
  defer f.Close()
  pprof.StartCPUProfile(f)
  defer pprof.StopCPUProfile()

  // Process 1000 SBOMs
  for i := 0; i < 1000; i++ {
    processor.ProcessSBOM(testSBOMs[i%len(testSBOMs)])
  }
}

// Run and analyze:
// go run main.go  # generates pipeline.prof
// go tool pprof -http=:8080 pipeline.prof

// Example findings:
// - 35% in json.Unmarshal -> switch to jsoniter
// - 22% in regexp.(*Regexp).MatchString -> precompile regexps
// - 15% in database/sql.(*DB).Query -> batch queries
```

**When NOT to capture CPU profiles:**

- Startup/initialization only (profile steady-state workloads)
- Short-running programs < 1 second (insufficient samples)
- When memory/allocations are the actual issue (use heap profile instead)

**Common mistakes:**

| Mistake                | Problem                                            |
| ---------------------- | -------------------------------------------------- |
| Profiling cold code    | Profile under realistic load                       |
| Very short profiles    | Need 10+ seconds for statistical significance      |
| Profiling debug builds | Use `go build` or `go test -bench`, not `go run`   |
| Exposing pprof in prod | Put behind authentication or internal-only network |

**Integration with continuous profiling:**

```go
// For production services, use continuous profiling
// (Datadog, Google Cloud Profiler, Pyroscope, etc.)

import "cloud.google.com/go/profiler"

func main() {
  if err := profiler.Start(profiler.Config{
    Service:        "license-enricher",
    ServiceVersion: version,
    ProjectID:      "bomvault-prod",
  }); err != nil {
    log.Printf("profiler failed to start: %v", err)
  }

  // Service runs normally, profiles collected automatically
}
```

**References:**

- [Profiling Go Programs (Go Blog)](https://go.dev/blog/pprof)
- [pprof package documentation](https://pkg.go.dev/runtime/pprof)
- [Practical Go: Real world advice for writing maintainable Go programs](https://dave.cheney.net/practical-go/presentations/gophercon-singapore-2019.html#_profiling)
