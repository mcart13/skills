---
title: Preallocate Slice Capacity
impact: HIGH
impactDescription: 4-10x faster, 80-95% fewer allocations for known-size slices
tags: alloc, go, performance, slice, memory
---

## Preallocate Slice Capacity

When you know (or can estimate) the final size of a slice, preallocate it with `make([]T, 0, n)`. Without preallocation, Go's slice growth algorithm doubles capacity until ~1024 elements, then grows by ~25% - causing multiple allocations and copies as the slice grows.

**Impact**: Dramatic reduction in allocations and time

- Exact preallocation: 5 allocs/op -> 1 alloc/op (typical)
- Time improvement: 4-10x faster for slices with 100+ elements
- Memory: Eliminates intermediate arrays that become garbage
- GC: Fewer allocations = less GC pressure

**Benchmark data (from real-world benchmarks):**

| Slice Size    | No Prealloc        | Prealloc         | Improvement     |
| ------------- | ------------------ | ---------------- | --------------- |
| 10 elements   | 5 allocs, 3327 ns  | 1 alloc, 7 ns    | **475x faster** |
| 100 elements  | 8 allocs, 510 ns   | 1 alloc, 111 ns  | **4.6x faster** |
| 1000 elements | 11 allocs, 4800 ns | 1 alloc, 1050 ns | **4.6x faster** |

**Incorrect (append without capacity - O(log n) allocations):**

```go
func transform(input []Item) []Result {
  var out []Result  // nil slice, capacity 0
  for _, item := range input {
    out = append(out, process(item))  // Triggers realloc at 1, 2, 4, 8, 16...
  }
  return out
}
// For 1000 items: ~11 allocations, copies 1000 + 512 + 256 + ... elements
```

**Correct (preallocated capacity - O(1) allocations):**

```go
func transform(input []Item) []Result {
  out := make([]Result, 0, len(input))  // Allocate once with exact capacity
  for _, item := range input {
    out = append(out, process(item))  // Never reallocates
  }
  return out
}
// For 1000 items: 1 allocation, 0 copies
```

**Alternative: Direct assignment for 1:1 transformations:**

```go
func transform(input []Item) []Result {
  out := make([]Result, len(input))  // Set length AND capacity
  for i, item := range input {
    out[i] = process(item)  // Direct assignment, no bounds check with range
  }
  return out
}
// Slightly faster: no append overhead, but requires index access
```

**When you have an estimate (not exact size):**

```go
// When filtering, estimate based on expected selectivity
func filter(input []Item) []Result {
  // Expect ~50% to match
  out := make([]Result, 0, len(input)/2)
  for _, item := range input {
    if item.ShouldInclude() {
      out = append(out, process(item))
    }
  }
  return out
}
// Overestimate is usually fine - excess capacity doesn't hurt much
// Underestimate still helps: reduces from 11 allocs to maybe 2-3
```

**How Go slice growth works:**

```go
// Simplified growth algorithm (Go 1.18+)
func growSlice(cap, needed int) int {
  newCap := cap
  doubleCap := cap + cap
  if needed > doubleCap {
    newCap = needed
  } else if cap < 256 {
    newCap = doubleCap  // Double for small slices
  } else {
    // Grow by 25% + some extra for large slices
    for newCap < needed {
      newCap += (newCap + 3*256) / 4
    }
  }
  return newCap
}
```

**BOMvault example:**

```go
// In license-enricher, processing components from SBOM
func processComponents(sbom *SBOM) []ProcessedComponent {
  // SBOM component count is known
  results := make([]ProcessedComponent, 0, len(sbom.Components))

  for _, comp := range sbom.Components {
    if result, ok := enrichComponent(comp); ok {
      results = append(results, result)
    }
  }
  return results
}

// Before: 12 allocs/op for 500-component SBOM
// After: 1 alloc/op (12x fewer allocations)
```

**When NOT to preallocate:**

- Unknown final size with high variance (might waste memory)
- Very small slices (<8 elements) - compiler often stack-allocates
- Slice will be passed to `append` that might need to grow anyway
- Memory is more constrained than CPU

**How to diagnose:**

```bash
# Find slice growth in profiles
go tool pprof -alloc_objects mem.prof
(pprof) top
# Look for: runtime.growslice, runtime.makeslice

# Benchmark comparison
func BenchmarkNoPrealloc(b *testing.B) {
  for i := 0; i < b.N; i++ {
    var s []int
    for j := 0; j < 1000; j++ {
      s = append(s, j)
    }
  }
}

func BenchmarkPrealloc(b *testing.B) {
  for i := 0; i < b.N; i++ {
    s := make([]int, 0, 1000)
    for j := 0; j < 1000; j++ {
      s = append(s, j)
    }
  }
}
```

**Common mistakes:**

| Mistake                                        | Problem                                                       |
| ---------------------------------------------- | ------------------------------------------------------------- |
| `make([]T, n)` when you want `make([]T, 0, n)` | Creates slice with n zero values, append adds MORE elements   |
| Preallocating with wrong type                  | `make([]interface{}, n)` still allocates for each boxed value |
| Over-preallocating consistently                | Wastes memory, hurts cache locality                           |
| Preallocating then re-slicing                  | `s = s[:0]` is fine, but `s = nil` wastes the allocation      |

**Reusing slices:**

```go
// Good pattern: reset capacity without reallocating
func processMany(batches [][]Item) {
  results := make([]Result, 0, 1000)  // Allocate once

  for _, batch := range batches {
    results = results[:0]  // Reset length, keep capacity
    for _, item := range batch {
      results = append(results, process(item))
    }
    sendResults(results)
  }
}
```

**References:**

- [Go slices: usage and internals](https://go.dev/blog/slices-intro)
- [The Impact of Pre-allocating Slice Memory](https://oilbeater.com/en/2024/03/04/golang-slice-performance/)
- [Memory Preallocation Guide](https://goperf.dev/01-common-patterns/mem-prealloc/)
