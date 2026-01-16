---
title: Use testing.B for Benchmarks
impact: CRITICAL
impactDescription: Foundation for all optimization - without measurement, you're guessing
tags: prof, go, performance, benchmark, testing
---

## Use testing.B for Benchmarks

Go's `testing.B` framework provides statistically rigorous measurement with automatic iteration tuning, allocation tracking, and seamless integration with pprof. Ad-hoc timing with `time.Now()` misses compiler optimizations, lacks allocation visibility, and produces unreproducible results.

**Impact**: Foundation for all optimization work

- `testing.B` automatically adjusts iterations until results stabilize (typically 1-2 seconds)
- Provides nanoseconds/op, bytes/op, and allocs/op in a single run
- Integrates with `go test -cpuprofile`, `-memprofile`, and `-trace`
- Results are comparable across runs and machines

**Incorrect (ad-hoc timing - misses critical information):**

```go
func main() {
  start := time.Now()
  for i := 0; i < 1_000_000; i++ {
    Work()
  }
  fmt.Println(time.Since(start))
}
// Problems:
// - Compiler may optimize away Work() if result unused
// - No allocation data
// - Fixed iteration count may be too few or too many
// - Can't generate pprof profiles
```

**Correct (testing.B benchmark):**

```go
func BenchmarkWork(b *testing.B) {
  b.ReportAllocs()
  for i := 0; i < b.N; i++ {
    result = Work() // Store result to prevent optimization
  }
}
// Run: go test -bench=BenchmarkWork -benchmem
// Output: BenchmarkWork-8   1234567   850 ns/op   128 B/op   2 allocs/op
```

**Essential benchmark commands:**

```bash
# Basic benchmark with allocation reporting
go test -bench=. -benchmem

# Compare before/after with benchstat
go test -bench=. -count=10 > old.txt
# ... make changes ...
go test -bench=. -count=10 > new.txt
benchstat old.txt new.txt

# Generate CPU profile for pprof analysis
go test -bench=BenchmarkWork -cpuprofile=cpu.prof
go tool pprof -http=:8080 cpu.prof

# Generate memory allocation profile
go test -bench=BenchmarkWork -memprofile=mem.prof
go tool pprof -alloc_objects mem.prof

# Execution trace for goroutine analysis
go test -bench=BenchmarkWork -trace=trace.out
go tool trace trace.out
```

**When NOT to use testing.B:**

- One-off timing during development (use `time` command or `time.Since()` for quick checks)
- When you need wall-clock time including startup/teardown (benchmarks measure hot paths)
- Integration tests with external dependencies (use tracing or metrics instead)

**Prevent compiler optimization pitfalls:**

```go
// BAD: Compiler may optimize away the entire loop
func BenchmarkBad(b *testing.B) {
  for i := 0; i < b.N; i++ {
    _ = compute(i)  // Result discarded - compiler may skip compute()
  }
}

// GOOD: Use package-level variable to prevent optimization
var sink int  // Package-level prevents optimization

func BenchmarkGood(b *testing.B) {
  var local int
  for i := 0; i < b.N; i++ {
    local = compute(i)
  }
  sink = local  // Store at end, not in loop
}
```

**BOMvault example:**

```go
// In license-enricher, benchmark SPDX license matching
func BenchmarkSPDXMatch(b *testing.B) {
  enricher := scanner.NewSPDXEnricher()
  _ = enricher.LoadFromJSON(testLicensesJSON)

  b.ReportAllocs()
  b.ResetTimer()

  for i := 0; i < b.N; i++ {
    sink = enricher.Match("MIT License")
  }
}
// Results: 450 ns/op, 0 B/op, 0 allocs/op (after caching)
```

**Common mistakes:**

| Mistake                      | Why It's Wrong                                              |
| ---------------------------- | ----------------------------------------------------------- |
| Using `b.N` as input data    | `b.N` changes between runs - use fixed test data            |
| Allocating in benchmark loop | Include setup before `b.ResetTimer()`                       |
| Not using `-count=N`         | Single runs have high variance; use `-count=10`             |
| Ignoring allocs/op           | Allocations drive GC pressure, often matter more than ns/op |

**References:**

- [testing.B documentation](https://pkg.go.dev/testing#B)
- [How to write Go benchmarks](https://dave.cheney.net/2013/06/30/how-to-write-benchmarks-in-go)
- [benchstat for comparing results](https://pkg.go.dev/golang.org/x/perf/cmd/benchstat)
