---
title: Reset Timers to Exclude Setup
impact: CRITICAL
impactDescription: Accurate measurement - setup can be 10-1000x slower than the hot path
tags: prof, go, performance, benchmark, timing
---

## Reset Timers to Exclude Setup

Benchmarks measure your hot path, not setup code. Loading test data, creating connections, or initializing data structures can take milliseconds while your actual function takes microseconds. Use `b.ResetTimer()` after setup and `b.StopTimer()`/`b.StartTimer()` for per-iteration setup.

**Impact**: Accurate measurement of actual performance

- Setup code can be 10-1000x slower than the code you're measuring
- Without timer reset, results are dominated by setup noise
- Per-iteration setup (if needed) should use `StopTimer()`/`StartTimer()`
- Sub-benchmarks (`b.Run()`) automatically reset timers

**Incorrect (setup time included - misleading results):**

```go
func BenchmarkParse(b *testing.B) {
  b.ReportAllocs()
  for i := 0; i < b.N; i++ {
    data := loadTestFile()  // 50ms to load file
    Parse(data)              // 500ns to parse
  }
}
// Output: 50000500 ns/op - completely wrong!
// We're measuring file I/O, not parsing
```

**Correct (setup excluded with ResetTimer):**

```go
func BenchmarkParse(b *testing.B) {
  // Setup: load once before timing
  data := loadTestFile()  // 50ms, but only once

  b.ReportAllocs()
  b.ResetTimer()  // Start timing from here

  for i := 0; i < b.N; i++ {
    Parse(data)
  }
}
// Output: 500 ns/op - accurate!
```

**Per-iteration setup (when each iteration needs fresh data):**

```go
func BenchmarkWriteToDB(b *testing.B) {
  db := setupTestDB()
  defer db.Close()

  b.ReportAllocs()
  b.ResetTimer()

  for i := 0; i < b.N; i++ {
    b.StopTimer()
    record := generateUniqueRecord(i)  // Setup for this iteration
    b.StartTimer()

    db.Write(record)
  }
}
// Note: StopTimer/StartTimer have ~200ns overhead per call
// Only use when per-iteration setup is truly necessary
```

**Using sub-benchmarks for cleaner organization:**

```go
func BenchmarkProcessor(b *testing.B) {
  // Shared setup
  processor := NewProcessor()

  b.Run("SmallInput", func(b *testing.B) {
    data := make([]byte, 100)
    // Timer automatically reset at start of sub-benchmark
    b.ReportAllocs()
    for i := 0; i < b.N; i++ {
      processor.Process(data)
    }
  })

  b.Run("LargeInput", func(b *testing.B) {
    data := make([]byte, 1_000_000)
    b.ReportAllocs()
    for i := 0; i < b.N; i++ {
      processor.Process(data)
    }
  })
}
// Run: go test -bench=BenchmarkProcessor/SmallInput
```

**ReportMetric for custom measurements:**

```go
func BenchmarkThroughput(b *testing.B) {
  data := generateTestData(1_000_000)  // 1MB
  b.ResetTimer()

  for i := 0; i < b.N; i++ {
    Process(data)
  }

  // Report throughput as custom metric
  b.SetBytes(int64(len(data)))  // Enables MB/s reporting
}
// Output: 1234 ns/op   812.35 MB/s
```

**BOMvault example:**

```go
// In graph-ingest, benchmark SBOM parsing
func BenchmarkSBOMParse(b *testing.B) {
  // Load real SBOM files from testdata
  smallSBOM := loadTestSBOM("testdata/small.json")   // 10KB
  largeSBOM := loadTestSBOM("testdata/large.json")   // 5MB

  b.Run("Small", func(b *testing.B) {
    b.ReportAllocs()
    b.SetBytes(int64(len(smallSBOM)))
    for i := 0; i < b.N; i++ {
      _, _ = parseSBOM(smallSBOM)
    }
  })

  b.Run("Large", func(b *testing.B) {
    b.ReportAllocs()
    b.SetBytes(int64(len(largeSBOM)))
    for i := 0; i < b.N; i++ {
      _, _ = parseSBOM(largeSBOM)
    }
  })
}
// Small: 15000 ns/op   667.00 MB/s   4096 B/op   12 allocs/op
// Large: 45000000 ns/op   111.00 MB/s   2097152 B/op   8500 allocs/op
```

**When to use each timer function:**

| Function         | Use When                                                  |
| ---------------- | --------------------------------------------------------- |
| `b.ResetTimer()` | After one-time setup before the benchmark loop            |
| `b.StopTimer()`  | Before per-iteration setup (expensive to call repeatedly) |
| `b.StartTimer()` | After per-iteration setup, before measured code           |
| `b.Run(name, f)` | For sub-benchmarks (automatically resets timer)           |
| `b.SetBytes(n)`  | When measuring throughput (enables MB/s)                  |

**Common mistakes:**

| Mistake                                        | Problem                                                         |
| ---------------------------------------------- | --------------------------------------------------------------- |
| `ResetTimer()` inside loop                     | Resets on every iteration, b.N never converges                  |
| Heavy work in `StopTimer()` section            | Still counts toward wall-clock time, affects iteration count    |
| Not using sub-benchmarks                       | Single benchmark hides variance between different inputs        |
| Forgetting `ResetTimer()` after parallel setup | `b.RunParallel()` needs timer reset before the parallel section |

**Parallel benchmarks:**

```go
func BenchmarkParallelProcess(b *testing.B) {
  processor := NewProcessor()  // Shared across goroutines
  data := loadTestData()

  b.ResetTimer()
  b.RunParallel(func(pb *testing.PB) {
    // Each goroutine gets its own pb
    for pb.Next() {
      processor.Process(data)
    }
  })
}
// Tests concurrent performance, scales with GOMAXPROCS
```

**References:**

- [testing.B documentation](https://pkg.go.dev/testing#B)
- [Writing table-driven benchmarks](https://dave.cheney.net/2019/05/07/prefer-table-driven-tests)
- [Benchmarking Go programs](https://go.dev/blog/pprof)
