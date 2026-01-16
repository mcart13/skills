---
title: Reset Pooled Objects Before Returning
impact: HIGH
impactDescription: Prevents memory retention - an unreset buffer can hold 10MB forever
tags: gc, go, performance, pool, reset, memory
---

## Reset Pooled Objects Before Returning

Pooled objects retain their internal state, including references to data. A bytes.Buffer that grew to 10MB for one request keeps that 10MB backing array. If not reset, pooled objects can hold references preventing GC of large data structures. Always reset or clear pooled objects.

**Impact**: Prevents memory leaks and bloat

- Unreset buffer: retains peak allocation size
- Reset buffer: allows GC to reclaim oversized backing arrays
- Prevents stale data from leaking between requests
- Critical for security-sensitive data

**Memory retention example:**

```go
// Without reset: pool holds 10MB forever
var pool = sync.Pool{New: func() any { return new(bytes.Buffer) }}

func handleLargeRequest(data []byte) {
  buf := pool.Get().(*bytes.Buffer)
  buf.Write(data)  // data is 10MB, buffer grows
  result := buf.String()
  pool.Put(buf)  // Buffer still has 10MB capacity!
}

func handleSmallRequest(data []byte) {
  buf := pool.Get().(*bytes.Buffer)  // Gets 10MB buffer!
  buf.Write(data)  // data is 100 bytes
  // 10MB - 100B = 9.9999MB wasted
}
```

**Incorrect (no reset):**

```go
var bufPool = sync.Pool{New: func() any { return new(bytes.Buffer) }}

func process(data []byte) string {
  buf := bufPool.Get().(*bytes.Buffer)
  buf.Write(data)
  result := buf.String()
  bufPool.Put(buf)  // WRONG: still contains data, keeps capacity
  return result
}
```

**Correct (reset before put):**

```go
var bufPool = sync.Pool{New: func() any { return new(bytes.Buffer) }}

func process(data []byte) string {
  buf := bufPool.Get().(*bytes.Buffer)
  buf.Reset()  // Clear any previous content
  buf.Write(data)
  result := buf.String()
  bufPool.Put(buf)  // Better: cleared, but still has capacity
  return result
}
```

**Even better (conditionally discard large buffers):**

```go
const maxBufferSize = 64 * 1024  // 64KB threshold

func process(data []byte) string {
  buf := bufPool.Get().(*bytes.Buffer)
  buf.Reset()
  buf.Write(data)
  result := buf.String()

  // Don't return oversized buffers to pool
  if buf.Cap() <= maxBufferSize {
    bufPool.Put(buf)
  }
  // Large buffers are GC'd
  return result
}
// Pool stays around 64KB per buffer, not 10MB
```

**Reset patterns for different types:**

```go
// bytes.Buffer
buf := pool.Get().(*bytes.Buffer)
buf.Reset()  // Clears content, keeps capacity
// ...
pool.Put(buf)

// []byte slice
slice := pool.Get().([]byte)
slice = slice[:0]  // Reset length to 0, keep capacity
// Use: slice = append(slice, data...)
pool.Put(slice)

// strings.Builder
sb := pool.Get().(*strings.Builder)
sb.Reset()  // Clears content
// ...
pool.Put(sb)

// gzip.Writer
gw := pool.Get().(*gzip.Writer)
gw.Reset(newWriter)  // Reset to new destination
// ...
pool.Put(gw)

// Custom struct
type Worker struct {
  buffer []byte
  count  int
  err    error
}

func (w *Worker) Reset() {
  w.buffer = w.buffer[:0]
  w.count = 0
  w.err = nil
}
```

**BOMvault example:**

```go
// In license-enricher, processing license text
var textPool = sync.Pool{
  New: func() any { return new(bytes.Buffer) },
}

const maxPooledBufferSize = 256 * 1024  // 256KB

func (e *Enricher) ExtractLicense(content []byte) (string, error) {
  buf := textPool.Get().(*bytes.Buffer)
  buf.Reset()  // Clear previous content

  // Process license text
  buf.Write(content)
  result := normalizeLicense(buf.String())

  // Only return reasonable-sized buffers to pool
  if buf.Cap() <= maxPooledBufferSize {
    textPool.Put(buf)
  } else {
    // Let GC handle oversized buffers
    log.Printf("discarding oversized buffer: %d bytes", buf.Cap())
  }

  return result, nil
}

// Processing 10K license files (varying sizes):
// Without size check: pool grows to 10MB per buffer
// With size check: pool stays at 256KB per buffer
```

**Security: clearing sensitive data:**

```go
// For buffers that may contain secrets
func processSensitive(secret []byte) string {
  buf := pool.Get().(*bytes.Buffer)
  buf.Reset()
  buf.Write(secret)
  result := hash(buf.Bytes())

  // Zero out before returning
  data := buf.Bytes()
  for i := range data {
    data[i] = 0
  }
  buf.Reset()
  pool.Put(buf)

  return result
}
```

**Monitoring pool memory usage:**

```go
type TrackedPool struct {
  pool      sync.Pool
  allocated atomic.Int64
  inPool    atomic.Int64
}

func (p *TrackedPool) Get() *bytes.Buffer {
  v := p.pool.Get()
  if v == nil {
    buf := new(bytes.Buffer)
    p.allocated.Add(1)
    return buf
  }
  p.inPool.Add(-1)
  return v.(*bytes.Buffer)
}

func (p *TrackedPool) Put(buf *bytes.Buffer) {
  buf.Reset()
  p.inPool.Add(1)
  p.pool.Put(buf)
}

func (p *TrackedPool) Stats() (allocated, inPool int64) {
  return p.allocated.Load(), p.inPool.Load()
}
```

**When reset isn't enough:**

```go
// Some types have internal state that Reset() doesn't clear
// json.Encoder/Decoder cache type info
// gzip.Writer has internal dictionaries

// For these, consider:
// 1. Accept the retained state (usually fine)
// 2. Create new instances for each use
// 3. Implement custom reset that clears more
```

**Profiling retained memory:**

```bash
# Look for large retained buffers
go tool pprof -inuse_space http://localhost:8080/debug/pprof/heap
(pprof) top
(pprof) list process

# Check if pool is holding large objects
# Look for sync.Pool in inuse_objects profile
go tool pprof -inuse_objects mem.prof
```

**References:**

- [sync.Pool documentation](https://pkg.go.dev/sync#Pool)
- [bytes.Buffer.Reset](https://pkg.go.dev/bytes#Buffer.Reset)
- [Memory leaks with sync.Pool](https://www.jtolio.com/2016/03/go-channels-are-bad-and-you-should-feel-bad/)
