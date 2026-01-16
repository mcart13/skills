---
title: Report Allocations in Benchmarks
impact: CRITICAL
impactDescription: Allocations correlate 10-100x more with latency than raw CPU time
tags: prof, go, performance, benchmark, allocations, gc
---

## Report Allocations in Benchmarks

Every heap allocation eventually triggers garbage collection. In Go, GC pause times scale with live heap size, and GC frequency scales with allocation rate. A function that's "fast" in ns/op but allocates heavily will cause latency spikes under load. Always call `b.ReportAllocs()` to surface allocation counts.

**Impact**: Allocation tracking reveals hidden performance costs

- Each allocation = future GC work (mark, sweep, compaction)
- High-throughput services see 10-100x latency impact from allocation-heavy code
- Reducing allocations from 10/op to 1/op often matters more than cutting ns/op in half
- Memory allocation itself costs ~25-100ns per allocation

**Incorrect (allocations hidden - false sense of performance):**

```go
func BenchmarkEncode(b *testing.B) {
  for i := 0; i < b.N; i++ {
    _ = json.Marshal(data)
  }
}
// Output: BenchmarkEncode-8   500000   2400 ns/op
// Looks fast! But wait...
```

**Correct (allocations reported - true picture):**

```go
func BenchmarkEncode(b *testing.B) {
  b.ReportAllocs()  // Always include this
  for i := 0; i < b.N; i++ {
    _ = json.Marshal(data)
  }
}
// Output: BenchmarkEncode-8   500000   2400 ns/op   1024 B/op   8 allocs/op
// Now we see the real cost: 8 allocations per call!
```

**Alternative: Use `-benchmem` flag:**

```bash
# These are equivalent:
go test -bench=. -benchmem           # Flag on command line
# vs
b.ReportAllocs()                      # In code

# Using -benchmem is convenient but b.ReportAllocs() is explicit
```

**Why allocations matter more than CPU time:**

```go
// Example: Two implementations with identical ns/op

// Implementation A: 1000 ns/op, 0 allocs/op
func processA(data []byte) int {
  sum := 0
  for _, b := range data {
    sum += int(b)
  }
  return sum
}

// Implementation B: 1000 ns/op, 5 allocs/op
func processB(data []byte) int {
  parts := strings.Split(string(data), ",")  // 3 allocs
  result := make([]int, len(parts))           // 1 alloc
  for i, p := range parts {
    result[i], _ = strconv.Atoi(p)
  }
  return sum(result)                          // 1 alloc for sum
}

// Under 10K req/sec load:
// A: Consistent 1ms p99 latency
// B: 1ms p50, but 15ms p99 due to GC pauses every ~100ms
```

**Allocation benchmarks for common operations:**

| Operation               | B/op   | allocs/op | Notes                           |
| ----------------------- | ------ | --------- | ------------------------------- |
| `fmt.Sprintf("%d", n)`  | 16-24  | 2         | Use `strconv.Itoa()`            |
| `json.Marshal(small)`   | 64-128 | 2-4       | Consider `jsoniter` or code gen |
| `string([]byte)`        | len+24 | 1         | Avoid in hot paths              |
| `append(nil, slice...)` | len    | 1         | Preallocate if possible         |
| `regexp.MustCompile()`  | ~8KB   | 50+       | Compile once at init            |

**How to diagnose allocation issues:**

```bash
# Find allocation hotspots with pprof
go test -bench=BenchmarkEncode -memprofile=mem.prof
go tool pprof -alloc_objects mem.prof
(pprof) top 10
(pprof) list FunctionName

# Look for these patterns in pprof output:
# - High flat% in runtime.mallocgc
# - Many samples in runtime.gcBgMarkWorker
# - Frequent calls to runtime.newobject
```

**BOMvault example:**

```go
// In vulnerability-enricher, benchmark CVE parsing
func BenchmarkParseCVE(b *testing.B) {
  b.ReportAllocs()
  raw := loadTestCVE()  // Load once before loop

  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    _, _ = ParseCVE(raw)
  }
}

// Before optimization: 5200 ns/op, 2048 B/op, 24 allocs/op
// After using sync.Pool: 1800 ns/op, 128 B/op, 2 allocs/op
// 3x faster, but more importantly: 12x fewer allocations
```

**When high allocations are acceptable:**

- Startup/initialization code (runs once)
- Error paths (rare execution)
- User-facing CLI tools (not high-throughput)
- When readability significantly suffers from optimization

**Common mistakes:**

| Mistake                           | Reality                                                             |
| --------------------------------- | ------------------------------------------------------------------- |
| "0 allocs/op so it's fast"        | Allocation count doesn't include stack allocations or reused memory |
| "High B/op but low allocs"        | Large allocations are often fine; many small allocations are worse  |
| "I'll optimize allocations later" | Allocation patterns are hard to change once code is established     |

**References:**

- [Go GC Guide](https://go.dev/doc/gc-guide)
- [Allocation efficiency in high-performance Go services](https://segment.com/blog/allocation-efficiency-in-high-performance-go-services/)
- [Understanding allocations in Go](https://medium.com/eureka-engineering/understanding-allocations-in-go-stack-heap-memory-9a2631b5035d)
