# Go Performance Best Practices

**Version 0.2.0**  
Codex  
January 2026

> **Note:**  
> This document is mainly for agents and LLMs to follow when maintaining,  
> generating, or refactoring Go codebases. Humans  
> may also find it useful, but guidance here is optimized for automation  
> and consistency by AI-assisted workflows.

---

## Abstract

Performance optimization guide for Go codebases with 41 rules across 8 categories. Focuses on measurement, allocation, strings/bytes, concurrency, GC tuning, I/O, and work avoidance. Each rule includes concise rationale, bad/good examples, and references to official Go documentation.

---

## Table of Contents

1. [Measurement & Profiling](#1-measurement-profiling) — **CRITICAL**
   - 1.1 [Use testing.B for Benchmarks](#11-use-testing-b-for-benchmarks)
   - 1.2 [Report Allocations](#12-report-allocations)
   - 1.3 [Reset Timers Around Setup](#13-reset-timers-around-setup)
   - 1.4 [Capture CPU Profiles](#14-capture-cpu-profiles)
   - 1.5 [Capture Heap Profiles](#15-capture-heap-profiles)
2. [Allocation & Data Structures](#2-allocation-data-structures) — **HIGH**
   - 2.1 [Preallocate Slice Capacity](#21-preallocate-slice-capacity)
   - 2.2 [Preallocate Map Capacity](#22-preallocate-map-capacity)
   - 2.3 [Copy Small Sub-Slices](#23-copy-small-sub-slices)
   - 2.4 [Use copy for Bulk Moves](#24-use-copy-for-bulk-moves)
   - 2.5 [Avoid string/[]byte Conversions](#25-avoid-string-byte-conversions)
   - 2.6 [Use Zero-Value Buffers](#26-use-zero-value-buffers)
3. [Strings, Bytes & Encoding](#3-strings-bytes-encoding) — **HIGH**
   - 3.1 [Use strings.Builder](#31-use-strings-builder)
   - 3.2 [Use bytes.Buffer](#32-use-bytes-buffer)
   - 3.3 [Grow Buffers When Size Is Known](#33-grow-buffers-when-size-is-known)
   - 3.4 [Prefer strconv Over fmt in Hot Paths](#34-prefer-strconv-over-fmt-in-hot-paths)
   - 3.5 [Precompile Regular Expressions](#35-precompile-regular-expressions)
4. [Concurrency & Synchronization](#4-concurrency-synchronization) — **HIGH**
   - 4.1 [Limit Goroutine Fan-Out](#41-limit-goroutine-fan-out)
   - 4.2 [Use Buffered Channels for Bursts](#42-use-buffered-channels-for-bursts)
   - 4.3 [Make Goroutines Cancellable](#43-make-goroutines-cancellable)
   - 4.4 [Reduce Lock Contention](#44-reduce-lock-contention)
   - 4.5 [Use Atomics for Hot Counters](#45-use-atomics-for-hot-counters)
   - 4.6 [Pass Context Through Call Chains](#46-pass-context-through-call-chains)
5. [GC & Memory Limits](#5-gc-memory-limits) — **HIGH**
   - 5.1 [Set a Memory Limit](#51-set-a-memory-limit)
   - 5.2 [Tune GOGC for Latency/Memory](#52-tune-gogc-for-latency-memory)
   - 5.3 [Use sync.Pool for Ephemeral Buffers](#53-use-sync-pool-for-ephemeral-buffers)
   - 5.4 [Reset Pooled Objects](#54-reset-pooled-objects)
   - 5.5 [Avoid Pooling Large or Long-Lived Objects](#55-avoid-pooling-large-or-long-lived-objects)
6. [I/O & Networking](#6-i-o-networking) — **HIGH**
   - 6.1 [Use Buffered I/O](#61-use-buffered-i-o)
   - 6.2 [Stream Large Bodies](#62-stream-large-bodies)
   - 6.3 [Reuse http.Client](#63-reuse-http-client)
   - 6.4 [Tune http.Transport](#64-tune-http-transport)
   - 6.5 [Set Server Timeouts](#65-set-server-timeouts)
7. [Runtime & Scheduling](#7-runtime-scheduling) — **MEDIUM**
   - 7.1 [Avoid Busy Loops](#71-avoid-busy-loops)
   - 7.2 [Stop Tickers](#72-stop-tickers)
   - 7.3 [Set GOMAXPROCS Once](#73-set-gomaxprocs-once)
   - 7.4 [Use Timeout Contexts](#74-use-timeout-contexts)
8. [Work Avoidance & Caching](#8-work-avoidance-caching) — **MEDIUM**
   - 8.1 [Cache Compiled Regex](#81-cache-compiled-regex)
   - 8.2 [Cache Repeated Lookups](#82-cache-repeated-lookups)
   - 8.3 [Batch Small Writes](#83-batch-small-writes)
   - 8.4 [Precompute Templates](#84-precompute-templates)
   - 8.5 [Short-Circuit Common Cases](#85-short-circuit-common-cases)

---

## 1. Measurement & Profiling

**Impact: CRITICAL**

Measure before optimizing. Go's benchmark and profiling tools identify real hot paths.

### 1.1 Use testing.B for Benchmarks

**Impact: CRITICAL**

`testing.B` lets Go pick iterations and integrate with `go test -bench`.

**Incorrect (ad-hoc timing):**

```go
func main() {
  start := time.Now()
  for i := 0; i < 1_000_000; i++ {
    Work()
  }
  fmt.Println(time.Since(start))
}
```

**Correct (testing.B benchmark):**

```go
func BenchmarkWork(b *testing.B) {
  for i := 0; i < b.N; i++ {
    Work()
  }
}
```

Reference: [testing package](https://pkg.go.dev/testing)

### 1.2 Report Allocations

**Impact: CRITICAL**

`b.ReportAllocs()` surfaces allocation regressions in benchmarks.

**Incorrect (allocations hidden):**

```go
func BenchmarkEncode(b *testing.B) {
  for i := 0; i < b.N; i++ {
    _ = Encode(val)
  }
}
```

**Correct (allocations reported):**

```go
func BenchmarkEncode(b *testing.B) {
  b.ReportAllocs()
  for i := 0; i < b.N; i++ {
    _ = Encode(val)
  }
}
```

Reference: [testing package](https://pkg.go.dev/testing)

### 1.3 Reset Timers Around Setup

**Impact: CRITICAL**

`ResetTimer` and `StopTimer` isolate the hot path under test.

**Incorrect (setup counted):**

```go
func BenchmarkParse(b *testing.B) {
  for i := 0; i < b.N; i++ {
    data := loadBig()
    Parse(data)
  }
}
```

**Correct (setup excluded):**

```go
func BenchmarkParse(b *testing.B) {
  data := loadBig()
  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    Parse(data)
  }
}
```

Reference: [testing package](https://pkg.go.dev/testing)

### 1.4 Capture CPU Profiles

**Impact: CRITICAL**

Use pprof to capture CPU profiles in realistic workloads.

**Incorrect (no CPU profile):**

```go
func run() {
  doWork()
}
```

**Correct (CPU profile recorded):**

```go
func run() {
  f, _ := os.Create("cpu.pprof")
  defer f.Close()
  pprof.StartCPUProfile(f)
  defer pprof.StopCPUProfile()
  doWork()
}
```

Reference: [Profiling Go Programs](https://go.dev/blog/profiling-go-programs)

### 1.5 Capture Heap Profiles

**Impact: CRITICAL**

Use pprof heap profiles to locate allocation hotspots.

**Incorrect (no heap profile):**

```go
func run() {
  doWork()
}
```

**Correct (heap profile recorded):**

```go
func run() {
  f, _ := os.Create("heap.pprof")
  defer f.Close()
  pprof.WriteHeapProfile(f)
  doWork()
}
```

Reference: [runtime/pprof](https://pkg.go.dev/runtime/pprof)

## 2. Allocation & Data Structures

**Impact: HIGH**

Allocation-heavy code increases GC pressure. Preallocate and use slice/map primitives effectively.

### 2.1 Preallocate Slice Capacity

**Impact: HIGH**

Preallocating avoids repeated growth and copying in append loops.

**Incorrect (append without capacity):**

```go
var out []int
for _, v := range in {
  out = append(out, f(v))
}
```

**Correct (preallocated capacity):**

```go
out := make([]int, 0, len(in))
for _, v := range in {
  out = append(out, f(v))
}
```

Reference: [Go slices blog](https://go.dev/blog/slices-intro)

### 2.2 Preallocate Map Capacity

**Impact: HIGH**

Map capacity hints reduce rehash work when size is known.

**Incorrect (default map):**

```go
m := map[string]int{}
for _, k := range keys {
  m[k] = 1
}
```

**Correct (capacity hint):**

```go
m := make(map[string]int, len(keys))
for _, k := range keys {
  m[k] = 1
}
```

Reference: [builtin make](https://pkg.go.dev/builtin#make)

### 2.3 Copy Small Sub-Slices

**Impact: HIGH**

A subslice keeps the full array alive; copy when you only need a small part.

**Incorrect (subslice retains big array):**

```go
small := big[:10]
return small
```

**Correct (copy small slice):**

```go
small := make([]byte, 10)
copy(small, big[:10])
return small
```

Reference: [Go slices blog](https://go.dev/blog/slices-intro)

### 2.4 Use copy for Bulk Moves

**Impact: HIGH**

Use the built-in `copy` for efficient bulk memory moves.

**Incorrect (manual loop):**

```go
for i := 0; i < len(src); i++ {
  dst[i] = src[i]
}
```

**Correct (copy builtin):**

```go
copy(dst, src)
```

Reference: [builtin copy](https://pkg.go.dev/builtin#copy)

### 2.5 Avoid string/[]byte Conversions

**Impact: HIGH**

Use strings or bytes APIs consistently to avoid extra allocations.

**Incorrect (byte conversion):**

```go
if bytes.Contains([]byte(s), []byte("x")) {
  hits++
}
```

**Correct (string API):**

```go
if strings.Contains(s, "x") {
  hits++
}
```

Reference: [strings package](https://pkg.go.dev/strings)

### 2.6 Use Zero-Value Buffers

**Impact: HIGH**

Zero values avoid extra allocations for simple buffer setup.

**Incorrect (heap allocate buffer):**

```go
buf := new(bytes.Buffer)
_ = buf
```

**Correct (zero-value buffer):**

```go
var buf bytes.Buffer
_ = buf
```

Reference: [bytes.Buffer](https://pkg.go.dev/bytes)

## 3. Strings, Bytes & Encoding

**Impact: HIGH**

Hot-path string and byte manipulation benefits from buffer reuse and explicit growth.

### 3.1 Use strings.Builder

**Impact: HIGH**

`strings.Builder` avoids repeated allocations from concatenation.

**Incorrect (string concatenation):**

```go
s := ""
for _, part := range parts {
  s += part
}
_ = s
```

**Correct (strings.Builder):**

```go
var b strings.Builder
for _, part := range parts {
  b.WriteString(part)
}
_ = b.String()
```

Reference: [strings.Builder](https://pkg.go.dev/strings)

### 3.2 Use bytes.Buffer

**Impact: HIGH**

`bytes.Buffer` implements io.Writer and grows efficiently.

**Incorrect (manual byte slices):**

```go
var out []byte
for _, part := range parts {
  out = append(out, part...)
}
_ = out
```

**Correct (bytes.Buffer):**

```go
var buf bytes.Buffer
for _, part := range parts {
  buf.Write(part)
}
_ = buf.Bytes()
```

Reference: [bytes.Buffer](https://pkg.go.dev/bytes)

### 3.3 Grow Buffers When Size Is Known

**Impact: HIGH**

Call `Grow` when you know approximate output size.

**Incorrect (no pre-grow):**

```go
var b strings.Builder
for _, part := range parts {
  b.WriteString(part)
}
```

**Correct (buffer grown):**

```go
var b strings.Builder
b.Grow(1024)
for _, part := range parts {
  b.WriteString(part)
}
```

Reference: [strings.Builder](https://pkg.go.dev/strings)

### 3.4 Prefer strconv Over fmt in Hot Paths

**Impact: HIGH**

Use `strconv` for numeric conversions in tight loops.

**Incorrect (fmt in loop):**

```go
for _, id := range ids {
  _ = fmt.Sprintf("%d", id)
}
```

**Correct (strconv conversion):**

```go
for _, id := range ids {
  _ = strconv.Itoa(id)
}
```

Reference: [strconv package](https://pkg.go.dev/strconv)

### 3.5 Precompile Regular Expressions

**Impact: HIGH**

`regexp.MustCompile` should be called once, not per iteration.

**Incorrect (compile inside loop):**

```go
for _, line := range lines {
  if regexp.MustCompile(pattern).MatchString(line) {
    hits++
  }
}
```

**Correct (compiled once):**

```go
re := regexp.MustCompile(pattern)
for _, line := range lines {
  if re.MatchString(line) {
    hits++
  }
}
```

Reference: [regexp package](https://pkg.go.dev/regexp)

## 4. Concurrency & Synchronization

**Impact: HIGH**

Unbounded concurrency and lock contention create tail latency. Use bounded work and appropriate locks.

### 4.1 Limit Goroutine Fan-Out

**Impact: HIGH**

Use worker pools or semaphores to limit parallelism.

**Incorrect (unbounded goroutines):**

```go
for _, job := range jobs {
  go process(job)
}
```

**Correct (bounded concurrency):**

```go
sem := make(chan struct{}, 8)
for _, job := range jobs {
  sem <- struct{}{}
  job := job
  go func() {
    defer func() { <-sem }()
    process(job)
  }()
}
```

Reference: [Go pipelines blog](https://go.dev/blog/pipelines)

### 4.2 Use Buffered Channels for Bursts

**Impact: HIGH**

Buffered channels smooth producer/consumer spikes and reduce contention.

**Incorrect (unbuffered channel):**

```go
ch := make(chan Job)
for _, j := range jobs {
  ch <- j
}
```

**Correct (buffered channel):**

```go
ch := make(chan Job, 64)
for _, j := range jobs {
  ch <- j
}
```

Reference: [Go pipelines blog](https://go.dev/blog/pipelines)

### 4.3 Make Goroutines Cancellable

**Impact: HIGH**

Context cancellation prevents goroutine leaks and wasted work.

**Incorrect (no cancellation):**

```go
go func() {
  for v := range ch {
    process(v)
  }
}()
```

**Correct (context-aware):**

```go
go func(ctx context.Context) {
  for {
    select {
    case <-ctx.Done():
      return
    case v := <-ch:
      process(v)
    }
  }
}(ctx)
```

Reference: [context package](https://pkg.go.dev/context)

### 4.4 Reduce Lock Contention

**Impact: HIGH**

RWMutex allows concurrent reads and reduces write contention.

**Incorrect (single mutex):**

```go
type Cache struct {
  mu sync.Mutex
  m map[string]int
}
func (c *Cache) Get(k string) int {
  c.mu.Lock()
  defer c.mu.Unlock()
  return c.m[k]
}
```

**Correct (rwmutex):**

```go
type Cache struct {
  mu sync.RWMutex
  m map[string]int
}
func (c *Cache) Get(k string) int {
  c.mu.RLock()
  v := c.m[k]
  c.mu.RUnlock()
  return v
}
```

Reference: [sync package](https://pkg.go.dev/sync)

### 4.5 Use Atomics for Hot Counters

**Impact: HIGH**

Use `sync/atomic` for frequently incremented counters.

**Incorrect (mutex for counter):**

```go
mu.Lock()
count++
mu.Unlock()
```

**Correct (atomic add):**

```go
atomic.AddInt64(&count, 1)
```

Reference: [sync/atomic package](https://pkg.go.dev/sync/atomic)

### 4.6 Pass Context Through Call Chains

**Impact: HIGH**

Context propagation prevents wasted work under timeouts.

**Incorrect (context ignored):**

```go
func Fetch(url string) error {
  return do(url)
}
```

**Correct (context passed):**

```go
func Fetch(ctx context.Context, url string) error {
  return do(ctx, url)
}
```

Reference: [context package](https://pkg.go.dev/context)

## 5. GC & Memory Limits

**Impact: HIGH**

GC pressure and memory limits dominate tail latency in Go services. Tune GC based on workload.

### 5.1 Set a Memory Limit

**Impact: HIGH**

The runtime respects a soft memory limit to avoid OOM and reduce spikes.

**Incorrect (no memory limit):**

```go
func main() {
  serve()
}
```

**Correct (memory limit set):**

```go
func main() {
  debug.SetMemoryLimit(512 << 20)
  serve()
}
```

Reference: [runtime/debug SetMemoryLimit](https://pkg.go.dev/runtime/debug)

### 5.2 Tune GOGC for Latency/Memory

**Impact: HIGH**

The GC guide explains how GOGC affects heap growth and GC frequency.

**Incorrect (untuned GOGC):**

```bash
GOGC=100 ./service
```

**Correct (tuned GOGC):**

```bash
GOGC=50 ./service
```

Reference: [GC guide](https://go.dev/doc/gc-guide)

### 5.3 Use sync.Pool for Ephemeral Buffers

**Impact: HIGH**

`sync.Pool` is designed for temporary objects that can be dropped anytime.

**Incorrect (alloc per request):**

```go
func render(s string) []byte {
  buf := make([]byte, 0, 64*1024)
  buf = append(buf, s...)
  return buf
}
```

**Correct (pooled buffers):**

```go
var bufPool = sync.Pool{New: func() any { return make([]byte, 0, 64*1024) }}

func render(s string) []byte {
  buf := bufPool.Get().([]byte)
  buf = buf[:0]
  buf = append(buf, s...)
  out := append([]byte(nil), buf...)
  bufPool.Put(buf)
  return out
}
```

Reference: [sync.Pool](https://pkg.go.dev/sync)

### 5.4 Reset Pooled Objects

**Impact: HIGH**

Resetting pooled buffers avoids retaining large backing arrays.

**Incorrect (pool retains big buffer):**

```go
buf := pool.Get().(*bytes.Buffer)
// use buf
pool.Put(buf)
```

**Correct (buffer reset):**

```go
buf := pool.Get().(*bytes.Buffer)
buf.Reset()
// use buf
pool.Put(buf)
```

Reference: [sync.Pool](https://pkg.go.dev/sync)

### 5.5 Avoid Pooling Large or Long-Lived Objects

**Impact: HIGH**

`sync.Pool` items may be dropped at any time; avoid pooling large long-lived objects.

**Incorrect (pooling long-lived):**

```go
pool.Put(bigBuffer)
// reused hours later
```

**Correct (pool only ephemeral):**

```go
// keep long-lived buffers in explicit caches
```

Reference: [sync.Pool](https://pkg.go.dev/sync)

## 6. I/O & Networking

**Impact: HIGH**

I/O dominates latency in most services. Use buffering, streaming, and reusable clients.

### 6.1 Use Buffered I/O

**Impact: HIGH**

Wrap Readers and Writers with bufio for more efficient I/O.

**Incorrect (unbuffered writes):**

```go
for _, line := range lines {
  w.Write([]byte(line + "\n"))
}
```

**Correct (buffered writer):**

```go
bw := bufio.NewWriter(w)
for _, line := range lines {
  bw.WriteString(line)
  bw.WriteByte('
')
}
bw.Flush()
```

Reference: [bufio package](https://pkg.go.dev/bufio)

### 6.2 Stream Large Bodies

**Impact: HIGH**

Streaming reduces peak memory and latency for large responses.

**Incorrect (read all then write):**

```go
data, _ := io.ReadAll(r)
_, _ = w.Write(data)
```

**Correct (stream with io.Copy):**

```go
_, _ = io.Copy(w, r)
```

Reference: [io package](https://pkg.go.dev/io)

### 6.3 Reuse http.Client

**Impact: HIGH**

Clients are safe for concurrent use and should be reused.

**Incorrect (new client per request):**

```go
func fetch(url string) (*http.Response, error) {
  c := &http.Client{}
  return c.Get(url)
}
```

**Correct (shared client):**

```go
var httpClient = &http.Client{}

func fetch(url string) (*http.Response, error) {
  return httpClient.Get(url)
}
```

Reference: [net/http package](https://pkg.go.dev/net/http)

### 6.4 Tune http.Transport

**Impact: HIGH**

Transport settings control connection reuse and concurrency.

**Incorrect (default transport):**

```go
client := &http.Client{}
```

**Correct (tuned transport):**

```go
client := &http.Client{
  Transport: &http.Transport{
    MaxIdleConns: 100,
    MaxIdleConnsPerHost: 100,
  },
}
```

Reference: [net/http Transport](https://pkg.go.dev/net/http)

### 6.5 Set Server Timeouts

**Impact: HIGH**

Set ReadHeaderTimeout and IdleTimeout to bound resource usage.

**Incorrect (no timeouts):**

```go
srv := &http.Server{Addr: ":8080"}
```

**Correct (timeouts set):**

```go
srv := &http.Server{
  Addr: ":8080",
  ReadHeaderTimeout: 5 * time.Second,
  IdleTimeout: 60 * time.Second,
}
```

Reference: [net/http Server](https://pkg.go.dev/net/http)

## 7. Runtime & Scheduling

**Impact: MEDIUM**

Scheduling behavior and timers can waste CPU. Prefer blocking on channels over busy loops.

### 7.1 Avoid Busy Loops

**Impact: MEDIUM**

Busy loops waste CPU and starve other goroutines.

**Incorrect (busy loop):**

```go
for {
  select {
  case v := <-ch:
    use(v)
  default:
  }
}
```

**Correct (channel receive):**

```go
for v := range ch {
  use(v)
}
```

Reference: [Effective Go](https://go.dev/doc/effective_go)

### 7.2 Stop Tickers

**Impact: MEDIUM**

Tickers hold resources until stopped; stop them when done.

**Incorrect (ticker leak):**

```go
t := time.NewTicker(time.Second)
for range t.C {
  work()
}
```

**Correct (ticker stopped):**

```go
t := time.NewTicker(time.Second)
defer t.Stop()
for range t.C {
  work()
}
```

Reference: [time package](https://pkg.go.dev/time)

### 7.3 Set GOMAXPROCS Once

**Impact: MEDIUM**

Changing GOMAXPROCS repeatedly can cause scheduler churn.

**Incorrect (per-request GOMAXPROCS):**

```go
func handler(w http.ResponseWriter, r *http.Request) {
  runtime.GOMAXPROCS(8)
  // work
}
```

**Correct (startup GOMAXPROCS):**

```go
func main() {
  runtime.GOMAXPROCS(runtime.NumCPU())
  // start server
}
```

Reference: [runtime package](https://pkg.go.dev/runtime)

### 7.4 Use Timeout Contexts

**Impact: MEDIUM**

Use `context.WithTimeout` for per-request deadlines.

**Incorrect (no timeouts):**

```go
func Fetch(ctx context.Context, url string) error {
  return do(ctx, url)
}
```

**Correct (timeout context):**

```go
func Fetch(ctx context.Context, url string) error {
  ctx, cancel := context.WithTimeout(ctx, 2*time.Second)
  defer cancel()
  return do(ctx, url)
}
```

Reference: [context package](https://pkg.go.dev/context)

## 8. Work Avoidance & Caching

**Impact: MEDIUM**

Avoid repeated work in hot paths by caching derived data and minimizing per-request setup.

### 8.1 Cache Compiled Regex

**Impact: MEDIUM**

Regex compilation is expensive; cache the compiled value.

**Incorrect (compile each time):**

```go
func match(s string) bool {
  re := regexp.MustCompile(pattern)
  return re.MatchString(s)
}
```

**Correct (compile once):**

```go
var re = regexp.MustCompile(pattern)
func match(s string) bool {
  return re.MatchString(s)
}
```

Reference: [regexp package](https://pkg.go.dev/regexp)

### 8.2 Cache Repeated Lookups

**Impact: MEDIUM**

Maps provide O(1) expected lookup for repeated membership checks.

**Incorrect (scan every time):**

```go
func isAllowed(id string, list []string) bool {
  for _, v := range list {
    if v == id {
      return true
    }
  }
  return false
}
```

**Correct (map lookup):**

```go
func buildSet(list []string) map[string]struct{} {
  set := make(map[string]struct{}, len(list))
  for _, v := range list {
    set[v] = struct{}{}
  }
  return set
}
func isAllowed(id string, set map[string]struct{}) bool {
  _, ok := set[id]
  return ok
}
```

Reference: [Effective Go](https://go.dev/doc/effective_go)

### 8.3 Batch Small Writes

**Impact: MEDIUM**

Coalesce small writes into a buffer to reduce I/O overhead.

**Incorrect (many small writes):**

```go
w.Write([]byte(header))
w.Write([]byte(body))
w.Write([]byte(footer))
```

**Correct (batched writes):**

```go
var buf bytes.Buffer
buf.WriteString(header)
buf.WriteString(body)
buf.WriteString(footer)
w.Write(buf.Bytes())
```

Reference: [bytes.Buffer](https://pkg.go.dev/bytes)

### 8.4 Precompute Templates

**Impact: MEDIUM**

Template parsing is expensive; parse at init and reuse.

**Incorrect (parse per request):**

```go
func render(w io.Writer, data any) {
  tmpl := template.Must(template.New("page").Parse(src))
  _ = tmpl.Execute(w, data)
}
```

**Correct (parse once):**

```go
var tmpl = template.Must(template.New("page").Parse(src))
func render(w io.Writer, data any) {
  _ = tmpl.Execute(w, data)
}
```

Reference: [text/template](https://pkg.go.dev/text/template)

### 8.5 Short-Circuit Common Cases

**Impact: MEDIUM**

Fast-path checks reduce work in common cases.

**Incorrect (full processing always):**

```go
func normalize(s string) string {
  s = strings.TrimSpace(s)
  return strings.ToLower(s)
}
```

**Correct (fast path):**

```go
func normalize(s string) string {
  if s == "" {
    return s
  }
  s = strings.TrimSpace(s)
  return strings.ToLower(s)
}
```

Reference: [strings package](https://pkg.go.dev/strings)
