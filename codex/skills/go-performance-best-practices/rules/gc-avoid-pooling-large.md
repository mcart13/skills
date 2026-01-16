---
title: Avoid Pooling Large or Long-Lived Objects
impact: HIGH
impactDescription: Pool misuse wastes memory - 10 goroutines with 10MB pooled = 100MB held forever
tags: gc, go, performance, pool, memory, antipattern
---

## Avoid Pooling Large or Long-Lived Objects

sync.Pool is designed for short-lived, ephemeral objects that are acquired and released within a single operation. Pooling large objects wastes memory (they persist across GC cycles). Pooling long-lived objects defeats the purpose (GC may drop them before reuse). Use explicit caches for persistent storage.

**Impact**: Prevents memory waste and unexpected behavior

- Large pooled objects: memory held permanently
- Long-lived expectations: GC may drop between uses
- Per-P pools: memory multiplied by GOMAXPROCS
- Better alternatives exist for caching

**Pool memory retention:**

```go
// sync.Pool has per-P (per processor) storage
// GOMAXPROCS=8 means up to 8 copies of each object type

// Pooling 10MB buffers with 8 processors:
// Worst case: 8 * 10MB = 80MB held in pool alone!
```

**Incorrect (pooling large objects):**

```go
// BAD: Pooling 10MB objects
var hugePool = sync.Pool{
  New: func() any { return make([]byte, 10<<20) },
}

func process(data []byte) {
  buf := hugePool.Get().([]byte)
  // ... use buf ...
  hugePool.Put(buf)
}
// With 8 CPUs: 80MB permanently held
```

**Correct (allocate large objects directly):**

```go
func process(data []byte) {
  buf := make([]byte, 10<<20)  // Allocate directly
  // ... use buf ...
  // buf is GC'd after function returns
}
// Memory released after each use
```

**Incorrect (expecting pool for caching):**

```go
// BAD: Using pool for long-term caching
var configPool = sync.Pool{
  New: func() any { return loadConfig() },
}

func getConfig() *Config {
  return configPool.Get().(*Config)
}

// Hours later...
func handleRequest() {
  cfg := getConfig()  // May be nil if GC ran!
}
// Pool items can be dropped anytime
```

**Correct (explicit cache for long-lived):**

```go
// GOOD: Use explicit cache for persistent data
var (
  configMu sync.RWMutex
  config   *Config
)

func getConfig() *Config {
  configMu.RLock()
  defer configMu.RUnlock()
  return config
}

func reloadConfig() {
  cfg := loadConfig()
  configMu.Lock()
  config = cfg
  configMu.Unlock()
}
```

**Size thresholds for pooling:**

| Object Size  | Pool?         | Reason                           |
| ------------ | ------------- | -------------------------------- |
| < 1KB        | Maybe         | Pool overhead may exceed benefit |
| 1KB - 64KB   | Yes           | Sweet spot for pooling           |
| 64KB - 256KB | Careful       | Consider size limits             |
| > 256KB      | No            | Allocate directly                |
| > 1MB        | Definitely No | Major memory waste               |

**BOMvault example:**

```go
// In graph-ingest, processing varying SBOM sizes

// WRONG: Pooling huge SBOM buffers
var sbomPool = sync.Pool{
  New: func() any { return make([]byte, 50<<20) },  // 50MB!
}
// With 8 CPUs: 400MB wasted in pool

// RIGHT: Size-class pools with limits
var (
  smallSBOMPool  = sync.Pool{New: func() any { return make([]byte, 64*1024) }}   // 64KB
  mediumSBOMPool = sync.Pool{New: func() any { return make([]byte, 512*1024) }}  // 512KB
)

func (i *Ingestor) GetBuffer(size int) []byte {
  switch {
  case size <= 64*1024:
    buf := smallSBOMPool.Get().([]byte)
    return buf[:size]
  case size <= 512*1024:
    buf := mediumSBOMPool.Get().([]byte)
    return buf[:size]
  default:
    // Allocate directly for large SBOMs
    return make([]byte, size)
  }
}

func (i *Ingestor) PutBuffer(buf []byte) {
  switch {
  case cap(buf) <= 64*1024:
    smallSBOMPool.Put(buf[:cap(buf)])
  case cap(buf) <= 512*1024:
    mediumSBOMPool.Put(buf[:cap(buf)])
  // Large buffers: let GC handle
  }
}
```

**Alternative: Ring buffer for large reusable objects:**

```go
// When you need a small fixed number of large buffers
type LargeBufferRing struct {
  buffers chan []byte
}

func NewLargeBufferRing(count, size int) *LargeBufferRing {
  r := &LargeBufferRing{
    buffers: make(chan []byte, count),
  }
  for i := 0; i < count; i++ {
    r.buffers <- make([]byte, size)
  }
  return r
}

func (r *LargeBufferRing) Get() []byte {
  return <-r.buffers
}

func (r *LargeBufferRing) Put(buf []byte) {
  r.buffers <- buf[:cap(buf)]
}

// Usage: fixed 4 x 10MB buffers instead of unbounded pool
ring := NewLargeBufferRing(4, 10<<20)
```

**Alternative: Tiered memory management:**

```go
type TieredBufferManager struct {
  // Tier 1: sync.Pool for small/medium
  smallPool  sync.Pool
  mediumPool sync.Pool

  // Tier 2: Fixed ring for large
  largeRing *LargeBufferRing

  // Tier 3: Direct allocation for huge
  // (no pooling, let GC handle)
}

func (m *TieredBufferManager) Get(size int) []byte {
  switch {
  case size <= 4096:
    return m.smallPool.Get().([]byte)[:size]
  case size <= 65536:
    return m.mediumPool.Get().([]byte)[:size]
  case size <= 10<<20:
    return m.largeRing.Get()[:size]
  default:
    return make([]byte, size)  // Allocate directly
  }
}
```

**Pool vs Cache decision tree:**

```
Is object reused within single request/operation?
├── Yes -> sync.Pool is appropriate
└── No (spans multiple requests)
    └── Is object immutable once created?
        ├── Yes -> sync.Map or atomic.Value
        └── No (mutable, needs protection)
            └── Explicit cache with mutex
```

**Monitoring pool effectiveness:**

```go
// Track pool hit rate
type InstrumentedPool struct {
  pool   sync.Pool
  hits   atomic.Int64
  misses atomic.Int64
}

func (p *InstrumentedPool) Get() any {
  v := p.pool.Get()
  if v == nil {
    p.misses.Add(1)
    return p.pool.New()
  }
  p.hits.Add(1)
  return v
}

// If hit rate < 50%, pool may not be beneficial
// If objects are too large, memory cost exceeds savings
```

**When to use explicit cache instead:**

```go
// sync.Map for concurrent read/write caching
var cache sync.Map

func getOrLoad(key string) (*Data, error) {
  if v, ok := cache.Load(key); ok {
    return v.(*Data), nil
  }
  data, err := loadData(key)
  if err != nil {
    return nil, err
  }
  cache.Store(key, data)
  return data, nil
}

// LRU cache for bounded memory
import "github.com/hashicorp/golang-lru/v2"

cache, _ := lru.New[string, *Data](1000)  // Max 1000 entries
```

**References:**

- [sync.Pool documentation](https://pkg.go.dev/sync#Pool)
- [Go sync.Pool internals](https://victoriametrics.com/blog/go-sync-pool/)
- [When to use sync.Pool](https://www.akshaydeo.com/blog/2017/12/23/How-sync.Pool-works/)
