---
title: Use sync.Pool for Ephemeral Buffers
impact: HIGH
impactDescription: 10-50x fewer allocations - reuses objects across GC cycles
tags: gc, go, performance, pool, allocation, buffer
---

## Use sync.Pool for Ephemeral Buffers

Allocating large buffers on every request creates GC pressure. sync.Pool maintains a cache of recently-used objects that can be reused, dramatically reducing allocation rate. The pool is cleared during GC, so it's designed for ephemeral objects - not long-term caching.

**Impact**: Order of magnitude reduction in allocations

- Without pool: allocate + GC every request
- With pool: reuse existing allocation
- 10-50x fewer allocations for buffer-heavy workloads
- Reduces GC pause time and frequency
- Critical for high-throughput services

**Benchmark comparison:**

```go
var bufPool = sync.Pool{
  New: func() any { return make([]byte, 64*1024) },
}

func BenchmarkAllocate(b *testing.B) {
  for i := 0; i < b.N; i++ {
    buf := make([]byte, 64*1024)
    _ = buf
  }
}
// 2500 ns/op, 1 alloc/op, 65536 B/op

func BenchmarkPool(b *testing.B) {
  for i := 0; i < b.N; i++ {
    buf := bufPool.Get().([]byte)
    bufPool.Put(buf)
  }
}
// 45 ns/op, 0 allocs/op, 0 B/op (55x faster)
```

**Incorrect (allocate per request):**

```go
func handleRequest(data []byte) []byte {
  buf := make([]byte, 64*1024)  // Allocates 64KB every request
  n := process(data, buf)
  return buf[:n]
}
// 10K requests/sec = 640MB/sec allocations
```

**Correct (pooled buffers):**

```go
var bufPool = sync.Pool{
  New: func() any { return make([]byte, 64*1024) },
}

func handleRequest(data []byte) []byte {
  buf := bufPool.Get().([]byte)
  buf = buf[:cap(buf)]  // Reset length to capacity

  n := process(data, buf)

  // Copy result (buf returns to pool)
  result := make([]byte, n)
  copy(result, buf[:n])

  bufPool.Put(buf)
  return result
}
// 10K requests/sec = only allocates results, not work buffers
```

**Common pooled types:**

```go
// bytes.Buffer pool
var bufferPool = sync.Pool{
  New: func() any { return new(bytes.Buffer) },
}

func getBuffer() *bytes.Buffer {
  buf := bufferPool.Get().(*bytes.Buffer)
  buf.Reset()  // Clear previous content
  return buf
}

func putBuffer(buf *bytes.Buffer) {
  bufferPool.Put(buf)
}

// Slice pool with size classes
var (
  smallPool = sync.Pool{New: func() any { return make([]byte, 1024) }}
  mediumPool = sync.Pool{New: func() any { return make([]byte, 16*1024) }}
  largePool = sync.Pool{New: func() any { return make([]byte, 64*1024) }}
)

func getBuffer(size int) []byte {
  switch {
  case size <= 1024:
    return smallPool.Get().([]byte)[:size]
  case size <= 16*1024:
    return mediumPool.Get().([]byte)[:size]
  default:
    return largePool.Get().([]byte)[:size]
  }
}
```

**BOMvault example:**

```go
// In graph-ingest, processing SBOM JSON
var jsonPool = sync.Pool{
  New: func() any {
    // Typical SBOM JSON is 100KB-1MB
    buf := make([]byte, 256*1024)
    return &buf
  },
}

func (i *Ingestor) ProcessSBOM(ctx context.Context, r io.Reader) (*SBOM, error) {
  bufPtr := jsonPool.Get().(*[]byte)
  buf := *bufPtr
  buf = buf[:0]

  // Read into pooled buffer
  n, err := io.ReadAll(io.LimitReader(r, 10<<20))  // 10MB max
  if err != nil {
    jsonPool.Put(bufPtr)
    return nil, err
  }

  // Parse JSON (makes its own copy of strings)
  var sbom SBOM
  if err := json.Unmarshal(n, &sbom); err != nil {
    jsonPool.Put(bufPtr)
    return nil, err
  }

  jsonPool.Put(bufPtr)
  return &sbom, nil
}

// Processing 1000 SBOMs:
// Without pool: 1000 allocations, 250MB allocated
// With pool: ~10 allocations (pool refills), 2.5MB allocated
```

**Pool for gzip writers (expensive to create):**

```go
var gzipPool = sync.Pool{
  New: func() any {
    w, _ := gzip.NewWriterLevel(nil, gzip.BestSpeed)
    return w
  },
}

func compress(data []byte) ([]byte, error) {
  var buf bytes.Buffer
  w := gzipPool.Get().(*gzip.Writer)
  w.Reset(&buf)

  _, err := w.Write(data)
  if err != nil {
    return nil, err
  }
  err = w.Close()
  gzipPool.Put(w)

  return buf.Bytes(), err
}

// gzip.NewWriter allocation: ~32KB internal buffers
// With pool: reuse those buffers across requests
```

**Pool lifecycle and GC interaction:**

```go
// sync.Pool behavior:
// 1. Items may be removed at any GC cycle
// 2. No guarantee how long items survive
// 3. New() called when pool is empty
// 4. Per-P (processor) pools for lock-free fast path

// Don't rely on pool for:
// - Long-term caching
// - Objects that must persist
// - Unique instances

// Pool is ideal for:
// - Work buffers
// - Temporary scratch space
// - Encoder/decoder objects
// - Anything allocated per-request
```

**When NOT to use sync.Pool:**

```go
// 1. Small objects (<1KB)
// Pool overhead may exceed allocation cost
small := make([]byte, 100)  // Just allocate

// 2. Objects with cleanup needs
// Pool doesn't call finalizers or cleanup
// Can't pool *sql.Conn, file handles, etc.

// 3. Objects used across goroutines
// Pool is for get-use-put in same scope
// Don't pass pooled objects to other goroutines

// 4. Long-lived caching
// Use sync.Map or explicit cache instead
```

**Gotchas:**

```go
// WRONG: Keeping reference after Put
buf := pool.Get().(*bytes.Buffer)
pool.Put(buf)
buf.Write(data)  // RACE: another goroutine may have the buffer!

// WRONG: Pooling objects with pointers to external data
type BadPool struct {
  data *SomeExternalThing  // Retains reference
}
pool.Put(&BadPool{data: external})  // Memory leak!

// WRONG: Not resetting before use
buf := pool.Get().(*bytes.Buffer)
buf.Write(newData)  // May contain old data!
// Fix: buf.Reset() first

// RIGHT: Always copy data out before Put
buf := pool.Get().(*bytes.Buffer)
buf.Write(data)
result := make([]byte, buf.Len())
copy(result, buf.Bytes())
pool.Put(buf)
return result
```

**Profiling pool effectiveness:**

```bash
# Check allocation rate before/after
go test -bench=. -benchmem

# Look for sync.Pool in profiles
go tool pprof -alloc_objects mem.prof
(pprof) top
# Should see sync.(*Pool).Get/Put instead of make()

# Monitor pool hits vs misses (requires custom metrics)
```

**References:**

- [sync.Pool documentation](https://pkg.go.dev/sync#Pool)
- [Go sync.Pool internals](https://www.akshaydeo.com/blog/2017/12/23/How-sync.Pool-works/)
- [High Performance Go Workshop](https://dave.cheney.net/high-performance-go-workshop/dotgo-paris.html)
