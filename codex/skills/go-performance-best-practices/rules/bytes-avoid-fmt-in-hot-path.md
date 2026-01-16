---
title: Prefer strconv Over fmt in Hot Paths
impact: HIGH
impactDescription: 4-5x faster for numeric conversions - avoids reflection and interface boxing
tags: bytes, go, performance, strconv, fmt, conversion
---

## Prefer strconv Over fmt in Hot Paths

`fmt.Sprintf` uses reflection to interpret format verbs, allocates for interface{} boxing, and parses format strings at runtime. `strconv` functions are specialized for each type with no reflection overhead. In hot paths processing millions of values, this difference is substantial.

**Impact**: Significant CPU and allocation savings

- `fmt.Sprintf("%d", n)`: ~120 ns/op, 2 allocations (interface + result)
- `strconv.Itoa(n)`: ~25 ns/op, 1 allocation (result only)
- 4-5x faster for simple conversions
- Eliminates reflection overhead entirely

**Benchmark comparison:**

```go
func BenchmarkFmtSprintf(b *testing.B) {
  for i := 0; i < b.N; i++ {
    _ = fmt.Sprintf("%d", 12345)
  }
}
// 118 ns/op, 2 allocs/op, 24 B/op

func BenchmarkStrconvItoa(b *testing.B) {
  for i := 0; i < b.N; i++ {
    _ = strconv.Itoa(12345)
  }
}
// 26 ns/op, 1 allocs/op, 8 B/op (4.5x faster)

func BenchmarkStrconvAppend(b *testing.B) {
  buf := make([]byte, 0, 32)
  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    buf = strconv.AppendInt(buf[:0], 12345, 10)
  }
}
// 12 ns/op, 0 allocs/op (10x faster, reusing buffer)
```

**Incorrect (fmt in loop):**

```go
func buildIDs(ids []int64) []string {
  result := make([]string, len(ids))
  for i, id := range ids {
    result[i] = fmt.Sprintf("%d", id)  // 2 allocs per iteration
  }
  return result
}
// 10K IDs: 1.2ms, 20K allocations
```

**Correct (strconv.FormatInt):**

```go
func buildIDs(ids []int64) []string {
  result := make([]string, len(ids))
  for i, id := range ids {
    result[i] = strconv.FormatInt(id, 10)  // 1 alloc per iteration
  }
  return result
}
// 10K IDs: 0.3ms, 10K allocations (4x faster)
```

**strconv equivalents for common fmt patterns:**

| fmt.Sprintf     | strconv Equivalent                          | Notes               |
| --------------- | ------------------------------------------- | ------------------- |
| `"%d"` (int)    | `strconv.Itoa(n)`                           | int only            |
| `"%d"` (int64)  | `strconv.FormatInt(n, 10)`                  | any int type        |
| `"%d"` (uint64) | `strconv.FormatUint(n, 10)`                 | any uint type       |
| `"%f"`          | `strconv.FormatFloat(f, 'f', -1, 64)`       | -1 = minimum digits |
| `"%t"`          | `strconv.FormatBool(b)`                     | "true" or "false"   |
| `"%x"`          | `strconv.FormatInt(n, 16)`                  | lowercase hex       |
| `"%X"`          | `strings.ToUpper(strconv.FormatInt(n, 16))` | uppercase hex       |
| `"%b"`          | `strconv.FormatInt(n, 2)`                   | binary              |

**Append variants (zero allocation with buffer):**

```go
func formatNumbers(nums []int64) []byte {
  // Append variants write to existing buffer
  buf := make([]byte, 0, len(nums)*12)

  for i, n := range nums {
    if i > 0 {
      buf = append(buf, ',')
    }
    buf = strconv.AppendInt(buf, n, 10)
  }
  return buf
}

// Available Append functions:
strconv.AppendInt(buf, n, base)     // int64
strconv.AppendUint(buf, n, base)    // uint64
strconv.AppendFloat(buf, f, fmt, prec, bits)  // float
strconv.AppendBool(buf, b)          // bool
strconv.AppendQuote(buf, s)         // quoted string
```

**BOMvault example:**

```go
// In vulnerability-enricher, formatting CVSS scores
func formatCVSSScores(vulns []Vulnerability) []string {
  scores := make([]string, len(vulns))

  for i, v := range vulns {
    // BAD: fmt.Sprintf("%.1f", v.CVSSScore)
    // GOOD: strconv with precision
    scores[i] = strconv.FormatFloat(v.CVSSScore, 'f', 1, 64)
  }
  return scores
}

// In graph-ingest, building component IDs
func buildComponentKey(accountID int64, hash string) string {
  // BAD: fmt.Sprintf("%d:%s", accountID, hash)
  // GOOD: strings.Builder with strconv
  var sb strings.Builder
  sb.Grow(20 + 1 + len(hash))
  sb.WriteString(strconv.FormatInt(accountID, 10))
  sb.WriteByte(':')
  sb.WriteString(hash)
  return sb.String()
}

// Processing 100K vulnerabilities:
// With fmt.Sprintf: 450ms, 400K allocations
// With strconv: 90ms, 100K allocations
```

**When fmt IS appropriate:**

```go
// 1. Complex format strings (multiple items, alignment)
msg := fmt.Sprintf("%-20s: %8d (%6.2f%%)", name, count, pct)

// 2. Error messages (clarity > performance)
return fmt.Errorf("failed to process %s: %w", item, err)

// 3. Debug logging (not in hot path)
log.Printf("processed %d items in %v", count, duration)

// 4. User-facing output (formatted once)
fmt.Printf("Result: %v\n", result)

// 5. When you need %v for complex types
fmt.Sprintf("%+v", complexStruct)
```

**When NOT to use strconv:**

```go
// DON'T: Use strconv when fmt is clearer
// Bad (hard to read)
s := strconv.FormatInt(id, 10) + ":" + strconv.FormatInt(version, 10) + "/" + name

// Good (clearer)
s := fmt.Sprintf("%d:%d/%s", id, version, name)

// DON'T: Use strconv for error messages
// Hot path optimization doesn't apply to error paths
return fmt.Errorf("invalid ID %d", id)  // Fine, errors are rare
```

**Parsing (reverse direction):**

```go
// strconv parsing is also faster than fmt.Sscanf
n, err := strconv.Atoi(s)           // string -> int
n, err := strconv.ParseInt(s, 10, 64)  // string -> int64
f, err := strconv.ParseFloat(s, 64)    // string -> float64
b, err := strconv.ParseBool(s)         // string -> bool

// vs fmt.Sscanf (slower, uses reflection)
var n int
fmt.Sscanf(s, "%d", &n)
```

**Combined pattern for high-throughput:**

```go
// Maximum performance: pre-allocated buffer + Append
func serializeMetrics(metrics []Metric) []byte {
  // Pre-calculate size: each metric ~40 bytes
  buf := make([]byte, 0, len(metrics)*40)

  for _, m := range metrics {
    buf = append(buf, m.Name...)
    buf = append(buf, ':')
    buf = strconv.AppendInt(buf, m.Value, 10)
    buf = append(buf, ' ')
    buf = strconv.AppendInt(buf, m.Timestamp, 10)
    buf = append(buf, '\n')
  }
  return buf
}
// Zero allocations in the loop!
```

**Profiling commands:**

```bash
# Find fmt usage in hot paths
go tool pprof -alloc_objects cpu.prof
(pprof) list formatNumbers

# Look for fmt.Sprintf in flame graph
go tool pprof -http=:8080 cpu.prof
# Navigate to fmt package calls

# Compare before/after
go test -bench=BenchmarkFormat -benchmem -count=5
```

**References:**

- [strconv package](https://pkg.go.dev/strconv)
- [fmt vs strconv performance](https://go.dev/blog/strings)
- [High-performance Go workshop](https://dave.cheney.net/high-performance-go-workshop/dotgo-paris.html)
