---
title: Set GOMAXPROCS Once
impact: MEDIUM
impactDescription: Changing mid-flight causes scheduler stop-the-world - 10ms+ pause per change
tags: rt, go, performance, runtime, scheduler, cpu, container
---

## Set GOMAXPROCS Once

GOMAXPROCS controls how many OS threads can execute Go code simultaneously. Changing it at runtime causes a stop-the-world pause while the scheduler reorganizes. In containers, Go defaults to host CPU count, not container limit - causing over-subscription and cache thrashing.

**Impact**: Scheduler efficiency and container compatibility

- Changing GOMAXPROCS: ~10ms pause (stop-the-world)
- Wrong value in containers: CPU throttling, poor performance
- Too high: cache thrashing, context switch overhead
- Too low: underutilization of available CPUs
- Set once at startup, use automaxprocs in containers

**GOMAXPROCS impact:**

| Setting                | Effect            | Symptoms                  |
| ---------------------- | ----------------- | ------------------------- |
| Host CPUs in container | Over-subscription | Throttling, high latency  |
| Too low                | Under-utilization | Low throughput, idle CPUs |
| Too high               | Cache thrashing   | High context switches     |
| Changed at runtime     | Scheduler pause   | Latency spikes            |
| Container CPU limit    | Optimal           | Best performance          |

**Incorrect (per-request GOMAXPROCS):**

```go
func handler(w http.ResponseWriter, r *http.Request) {
  // WRONG: Causes scheduler pause on every request!
  runtime.GOMAXPROCS(8)
  doWork()
}
// Each call: ~10ms pause, affects all goroutines
```

**Correct (startup GOMAXPROCS):**

```go
func main() {
  // Set once at startup
  runtime.GOMAXPROCS(runtime.NumCPU())
  server.ListenAndServe()
}
```

**Container-aware GOMAXPROCS:**

```go
import _ "go.uber.org/automaxprocs"

func main() {
  // automaxprocs automatically sets GOMAXPROCS
  // based on container CPU quota (cgroup limits)
  server.ListenAndServe()
}

// Output: GOMAXPROCS=4 based on container CPU quota
```

**Manual container detection:**

```go
import (
  "os"
  "runtime"
  "strconv"
  "strings"
)

func init() {
  if quota := getContainerCPUQuota(); quota > 0 {
    runtime.GOMAXPROCS(quota)
  }
}

func getContainerCPUQuota() int {
  // cgroup v2
  if data, err := os.ReadFile("/sys/fs/cgroup/cpu.max"); err == nil {
    parts := strings.Fields(string(data))
    if len(parts) >= 2 && parts[0] != "max" {
      quota, _ := strconv.Atoi(parts[0])
      period, _ := strconv.Atoi(parts[1])
      if period > 0 {
        return quota / period
      }
    }
  }

  // cgroup v1
  quota, err1 := os.ReadFile("/sys/fs/cgroup/cpu/cpu.cfs_quota_us")
  period, err2 := os.ReadFile("/sys/fs/cgroup/cpu/cpu.cfs_period_us")
  if err1 == nil && err2 == nil {
    q, _ := strconv.Atoi(strings.TrimSpace(string(quota)))
    p, _ := strconv.Atoi(strings.TrimSpace(string(period)))
    if q > 0 && p > 0 {
      return q / p
    }
  }

  return 0  // Not in container or no limit
}
```

**BOMvault example:**

```go
// In vulnerability-enricher service, running in 2-CPU container
import (
  _ "go.uber.org/automaxprocs"
  "runtime"
)

func main() {
  // automaxprocs sets GOMAXPROCS=2 from container limit
  log.Printf("GOMAXPROCS=%d", runtime.GOMAXPROCS(0))

  // Start service with correct CPU utilization
  server.Run()
}

// On 64-core host with 2 CPU container limit:
// Without automaxprocs: GOMAXPROCS=64, severe throttling
// With automaxprocs: GOMAXPROCS=2, optimal performance

// Performance impact:
// Wrong GOMAXPROCS: p99 latency 500ms (throttled)
// Correct GOMAXPROCS: p99 latency 50ms (no throttling)
```

**When changing GOMAXPROCS is OK:**

```go
// 1. At startup before any real work
func main() {
  runtime.GOMAXPROCS(customValue)
  // ... rest of startup
}

// 2. In tests
func TestWithDifferentProcs(t *testing.T) {
  old := runtime.GOMAXPROCS(1)
  defer runtime.GOMAXPROCS(old)
  // ... test with single proc
}

// 3. Batch processing phase changes (rare, careful)
func processBatch() {
  // Single-threaded phase for consistency
  old := runtime.GOMAXPROCS(1)
  serialProcess()
  runtime.GOMAXPROCS(old)

  // Parallel phase
  parallelProcess()
}
// Still causes pauses - avoid in production
```

**Environment variable alternative:**

```bash
# Set via environment (before program starts)
GOMAXPROCS=4 ./myservice

# Or in Dockerfile
ENV GOMAXPROCS=4

# Or in Kubernetes
env:
  - name: GOMAXPROCS
    value: "4"

# Let automaxprocs handle it automatically
# (no env var needed, reads cgroup)
```

**GOMAXPROCS vs NumCPU:**

```go
// NumCPU: logical CPUs on machine (or container sees host CPUs!)
cpus := runtime.NumCPU()

// GOMAXPROCS(0): current setting without changing
current := runtime.GOMAXPROCS(0)

// Default: GOMAXPROCS = NumCPU (since Go 1.5)
// Problem: In container, NumCPU = host CPUs, not container limit!

// Container with 2 CPU limit on 64 core host:
// runtime.NumCPU() = 64  // WRONG!
// automaxprocs = 2       // CORRECT
```

**Gotchas:**

```go
// WRONG: Assuming NumCPU is correct in containers
func main() {
  runtime.GOMAXPROCS(runtime.NumCPU())  // May be way too high!
  // ...
}

// RIGHT: Use automaxprocs
import _ "go.uber.org/automaxprocs"
func main() {
  // Automatically correct
}

// WRONG: Setting to 1 for "simplicity"
runtime.GOMAXPROCS(1)
// Serializes all Go code, wastes multi-core CPU

// WRONG: Setting very high "to be safe"
runtime.GOMAXPROCS(100)
// 100 OS threads competing, context switch overhead

// WRONG: Dynamic adjustment based on load
go func() {
  for {
    if highLoad {
      runtime.GOMAXPROCS(16)  // Pause!
    } else {
      runtime.GOMAXPROCS(4)   // Pause!
    }
    time.Sleep(time.Second)
  }
}()
// Constant pauses, terrible for latency
```

**Checking current setting:**

```go
// Read without modifying
current := runtime.GOMAXPROCS(0)
log.Printf("GOMAXPROCS=%d, NumCPU=%d", current, runtime.NumCPU())

// Expose in health endpoint
func healthHandler(w http.ResponseWriter, r *http.Request) {
  json.NewEncoder(w).Encode(map[string]interface{}{
    "gomaxprocs": runtime.GOMAXPROCS(0),
    "numcpu":     runtime.NumCPU(),
    "numgoroutine": runtime.NumGoroutine(),
  })
}
```

**Debugging GOMAXPROCS issues:**

```bash
# Check if GOMAXPROCS matches container limit
kubectl exec -it pod -- /bin/sh -c 'cat /sys/fs/cgroup/cpu.max'
# Or for cgroup v1:
# cat /sys/fs/cgroup/cpu/cpu.cfs_quota_us
# cat /sys/fs/cgroup/cpu/cpu.cfs_period_us

# Check what service sees
curl localhost:8080/health | jq '.gomaxprocs, .numcpu'

# Monitor CPU throttling in container
kubectl top pod mypod
# If CPU usage >> container limit, GOMAXPROCS is too high

# Profile scheduler latency
GODEBUG=schedtrace=1000 ./myservice 2>&1 | head -20
# Shows scheduler statistics every 1000ms
```

**automaxprocs output:**

```go
import _ "go.uber.org/automaxprocs"

// Logs at startup:
// 2024/01/15 10:00:00 maxprocs: Updating GOMAXPROCS=2: determined from CPU quota

// Customize logging:
import "go.uber.org/automaxprocs/maxprocs"

func main() {
  undo, err := maxprocs.Set(maxprocs.Logger(log.Printf))
  if err != nil {
    log.Printf("automaxprocs error: %v", err)
  }
  defer undo()
  // ...
}
```

**Profiling GOMAXPROCS impact:**

```bash
# Compare latency with different settings
GOMAXPROCS=2 ./benchmark
GOMAXPROCS=4 ./benchmark
GOMAXPROCS=8 ./benchmark

# Trace scheduler behavior
go tool trace trace.out
# Look at "Procs" timeline for utilization

# Check for throttling (Linux)
cat /sys/fs/cgroup/cpu/cpu.stat
# nr_throttled, throttled_time indicate problems

# CPU profile should show even distribution across Ps
go tool pprof -http=:8080 cpu.prof
# Look at per-processor breakdown
```

**References:**

- [runtime.GOMAXPROCS](https://pkg.go.dev/runtime#GOMAXPROCS)
- [automaxprocs](https://github.com/uber-go/automaxprocs)
- [Go scheduler design](https://go.dev/src/runtime/proc.go)
- [Container CPU limits](https://www.kernel.org/doc/Documentation/scheduler/sched-bwc.txt)
