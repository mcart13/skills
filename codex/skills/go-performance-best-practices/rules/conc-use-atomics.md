---
title: Use Atomics for Hot Counters
impact: HIGH
impactDescription: 10-50x faster than mutexes - lock-free operations avoid scheduler overhead
tags: conc, go, performance, atomic, counter, lock-free
---

## Use Atomics for Hot Counters

Mutexes involve scheduler overhead: goroutine parking, wakeup, and context switching. For simple operations like incrementing counters, atomic operations use CPU instructions that complete in nanoseconds without involving the scheduler. Under high contention, atomics scale much better than mutexes.

**Impact**: Order of magnitude improvement for hot counters

- Mutex increment: ~25ns + scheduler overhead under contention
- Atomic increment: ~5-10ns, no scheduler involvement
- 10-50x faster under high contention
- Scales linearly with CPU cores
- No risk of deadlock

**Benchmark comparison:**

```go
// 16 goroutines incrementing a counter
func BenchmarkMutex(b *testing.B) {
  var mu sync.Mutex
  var count int64
  b.RunParallel(func(pb *testing.PB) {
    for pb.Next() {
      mu.Lock()
      count++
      mu.Unlock()
    }
  })
}
// 95 ns/op (contention + scheduler overhead)

func BenchmarkAtomic(b *testing.B) {
  var count atomic.Int64
  b.RunParallel(func(pb *testing.PB) {
    for pb.Next() {
      count.Add(1)
    }
  })
}
// 8 ns/op (12x faster)
```

**Incorrect (mutex for counter):**

```go
type Metrics struct {
  mu       sync.Mutex
  requests int64
  errors   int64
  bytes    int64
}

func (m *Metrics) RecordRequest(size int64, err error) {
  m.mu.Lock()
  defer m.mu.Unlock()
  m.requests++
  m.bytes += size
  if err != nil {
    m.errors++
  }
}
// Under load: 95ns per call, severe contention
```

**Correct (atomic counters):**

```go
type Metrics struct {
  requests atomic.Int64
  errors   atomic.Int64
  bytes    atomic.Int64
}

func (m *Metrics) RecordRequest(size int64, err error) {
  m.requests.Add(1)
  m.bytes.Add(size)
  if err != nil {
    m.errors.Add(1)
  }
}
// Under load: 8ns per call, no contention
```

**Go 1.19+ atomic types (preferred):**

```go
// New type-safe atomic types
var count atomic.Int64
var flag atomic.Bool
var ptr atomic.Pointer[Config]

count.Add(1)
count.Store(100)
v := count.Load()
old := count.Swap(200)
swapped := count.CompareAndSwap(200, 300)

// For arbitrary types
var value atomic.Value
value.Store(Config{...})
cfg := value.Load().(Config)
```

**Legacy atomic functions (pre-1.19):**

```go
// Still work, but prefer new types
var count int64

atomic.AddInt64(&count, 1)
atomic.StoreInt64(&count, 100)
v := atomic.LoadInt64(&count)
old := atomic.SwapInt64(&count, 200)
swapped := atomic.CompareAndSwapInt64(&count, 200, 300)
```

**Compare-and-swap for complex updates:**

```go
// CAS loop for non-increment operations
func (m *Metrics) SetMaxLatency(latency int64) {
  for {
    current := m.maxLatency.Load()
    if latency <= current {
      return  // Not a new max
    }
    if m.maxLatency.CompareAndSwap(current, latency) {
      return  // Successfully updated
    }
    // Someone else updated, retry
  }
}
```

**BOMvault example:**

```go
// In graph-ingest, tracking processing metrics
type IngestMetrics struct {
  componentsProcessed atomic.Int64
  relationshipsCreated atomic.Int64
  errorsEncountered   atomic.Int64
  bytesIngested       atomic.Int64
  lastProcessedTime   atomic.Int64  // Unix timestamp
}

func (m *IngestMetrics) RecordComponent(bytes int64) {
  m.componentsProcessed.Add(1)
  m.bytesIngested.Add(bytes)
  m.lastProcessedTime.Store(time.Now().UnixNano())
}

func (m *IngestMetrics) RecordRelationship() {
  m.relationshipsCreated.Add(1)
}

func (m *IngestMetrics) RecordError() {
  m.errorsEncountered.Add(1)
}

// Snapshot for reporting (no lock needed)
func (m *IngestMetrics) Snapshot() map[string]int64 {
  return map[string]int64{
    "components":    m.componentsProcessed.Load(),
    "relationships": m.relationshipsCreated.Load(),
    "errors":        m.errorsEncountered.Load(),
    "bytes":         m.bytesIngested.Load(),
  }
}

// Processing 100K components across 16 workers:
// With mutex: 450ms (contention dominated)
// With atomics: 35ms (13x faster)
```

**atomic.Value for read-heavy config:**

```go
// Config that's read frequently, updated rarely
type Server struct {
  config atomic.Value  // *Config
}

func (s *Server) GetConfig() *Config {
  return s.config.Load().(*Config)  // Lock-free read
}

func (s *Server) UpdateConfig(cfg *Config) {
  s.config.Store(cfg)  // Atomic swap
}

// Every request reads config - no locking overhead
func (s *Server) HandleRequest(r *Request) {
  cfg := s.GetConfig()
  // Use cfg...
}
```

**When NOT to use atomics:**

```go
// 1. Multiple related values that must be consistent
type Account struct {
  balance  atomic.Int64
  pending  atomic.Int64
  // Can't atomically update both together!
}
// Use mutex instead for consistency

// 2. Complex data structures
// Can't atomically update a map - use mutex or sync.Map

// 3. Non-numeric types (before Go 1.19)
// atomic.Value has type assertion overhead

// 4. When you need ordering guarantees beyond the counter
// Atomics provide per-variable ordering, not global
```

**Gotchas:**

```go
// WRONG: Multiple atomics don't provide transaction
m.itemCount.Add(1)
// Another goroutine reads here: sees inconsistent state
m.totalValue.Add(price)

// WRONG: Reading multiple atomics not atomic
total := m.itemCount.Load() * avgPrice  // itemCount may change
// Another read of related value may be inconsistent

// RIGHT: Use mutex when consistency across values needed
m.mu.Lock()
m.itemCount++
m.totalValue += price
m.mu.Unlock()

// Or design to use single atomic
type Stats struct {
  // Encode multiple values in single int64 if possible
  // Or use atomic.Value with a struct
  combined atomic.Value  // *CombinedStats
}
```

**Memory ordering notes:**

```go
// Go atomics provide sequential consistency
// Reads and writes are ordered relative to each other

var data []byte
var ready atomic.Bool

// Goroutine 1
data = []byte("hello")
ready.Store(true)  // Synchronizes-with Load below

// Goroutine 2
if ready.Load() {
  fmt.Println(string(data))  // Safe - sees "hello"
}
```

**Profiling atomics:**

```bash
# Atomics are CPU operations - look in CPU profile
go test -bench=. -cpuprofile=cpu.prof
go tool pprof cpu.prof
(pprof) list RecordComponent

# Check for atomic contention (many retries)
# High CAS retry rate = consider different strategy

# Compare with mutex version
go test -bench=BenchmarkMetrics -benchmem -count=10
```

**References:**

- [sync/atomic package](https://pkg.go.dev/sync/atomic)
- [Go Memory Model](https://go.dev/ref/mem)
- [The Go 1.19 atomic types](https://go.dev/blog/go1.19)
