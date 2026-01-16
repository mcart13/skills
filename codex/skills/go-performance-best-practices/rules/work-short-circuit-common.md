---
title: Short-Circuit Common Cases
impact: MEDIUM
impactDescription: 2-10x faster for typical inputs - skip expensive work when simple check suffices
tags: work, go, performance, optimization, early-return, fast-path
---

## Short-Circuit Common Cases

Most inputs to functions follow common patterns. Empty strings, nil pointers, zero values - these are frequent and can be handled instantly. By checking common cases first and returning early, you skip expensive processing for the majority of calls. This is the "fast path" optimization.

**Impact**: Significant speedup for typical workloads

- Empty check: ~1ns
- Full processing: ~100ns-1ms
- 90% empty inputs: 10x overall speedup
- First check should catch most cases
- Order checks by frequency, then by cost

**Benchmark comparison:**

```go
func BenchmarkNoShortCircuit(b *testing.B) {
  inputs := make([]string, 1000)
  for i := 0; i < 900; i++ {
    inputs[i] = ""  // 90% empty
  }
  for i := 900; i < 1000; i++ {
    inputs[i] = "  some text  "
  }

  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    for _, s := range inputs {
      _ = strings.TrimSpace(strings.ToLower(s))
    }
  }
}
// 45000 ns/op

func BenchmarkWithShortCircuit(b *testing.B) {
  inputs := make([]string, 1000)
  // Same distribution

  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    for _, s := range inputs {
      if s == "" {
        continue  // Fast path
      }
      _ = strings.TrimSpace(strings.ToLower(s))
    }
  }
}
// 8000 ns/op (5x faster)
```

**Incorrect (full processing always):**

```go
func normalize(s string) string {
  s = strings.TrimSpace(s)
  s = strings.ToLower(s)
  return s
}
// Does work even for empty string
```

**Correct (fast path):**

```go
func normalize(s string) string {
  if s == "" {
    return ""
  }
  return strings.ToLower(strings.TrimSpace(s))
}
// Skips all work for empty string
```

**BOMvault example:**

```go
// In vulnerability-enricher, matching CVEs to components
func (m *CVEMatcher) FindVulnerabilities(component *Component) []*Vulnerability {
  // Fast path 1: nil check
  if component == nil {
    return nil
  }

  // Fast path 2: no name means no match possible
  if component.Name == "" {
    return nil
  }

  // Fast path 3: check if package ecosystem even has vulns
  vulnIndex, ok := m.vulnsByEcosystem[component.Ecosystem]
  if !ok {
    return nil  // No vulns for this ecosystem
  }

  // Fast path 4: check if specific package has vulns
  pkgVulns, ok := vulnIndex[component.Name]
  if !ok {
    return nil  // No vulns for this package
  }

  // Slow path: version matching (expensive)
  return m.matchVersions(component.Version, pkgVulns)
}

// Processing 10K components where 80% have no vulns:
// Without fast paths: 5 seconds (version matching for all)
// With fast paths: 1.2 seconds (skip 80% immediately)
```

**Multiple fast paths in order:**

```go
// Order by: frequency (most common first), then cost (cheapest first)
func processRequest(req *Request) (*Response, error) {
  // Fast path 1: nil request (very common in error paths)
  if req == nil {
    return nil, ErrNilRequest
  }

  // Fast path 2: empty payload (common for health checks)
  if len(req.Payload) == 0 {
    return &Response{Status: "ok"}, nil
  }

  // Fast path 3: cached response (moderate frequency, cheap check)
  if cached, ok := cache.Get(req.ID); ok {
    return cached, nil
  }

  // Fast path 4: invalid request (fails validation quickly)
  if err := req.Validate(); err != nil {
    return nil, err
  }

  // Slow path: full processing
  return processFullRequest(req)
}
```

**Guard clauses pattern:**

```go
// WRONG: Nested conditionals
func process(data []byte) error {
  if data != nil {
    if len(data) > 0 {
      if isValid(data) {
        // actual work buried in nesting
        return doWork(data)
      } else {
        return ErrInvalid
      }
    } else {
      return ErrEmpty
    }
  } else {
    return ErrNil
  }
}

// RIGHT: Guard clauses (early returns)
func process(data []byte) error {
  if data == nil {
    return ErrNil
  }
  if len(data) == 0 {
    return ErrEmpty
  }
  if !isValid(data) {
    return ErrInvalid
  }

  // Actual work at same indentation level
  return doWork(data)
}
```

**Slice/map operations:**

```go
// Fast path for slices
func sum(nums []int) int {
  if len(nums) == 0 {
    return 0
  }
  total := 0
  for _, n := range nums {
    total += n
  }
  return total
}

// Fast path for maps
func lookup(m map[string]string, key string) string {
  if m == nil {
    return ""
  }
  return m[key]
}

// Fast path for contains
func contains(items []string, target string) bool {
  if len(items) == 0 {
    return false
  }
  for _, item := range items {
    if item == target {
      return true  // Short-circuit on first match
    }
  }
  return false
}
```

**Boolean logic short-circuiting:**

```go
// Go already short-circuits && and ||
// But you can optimize check order

// WRONG: Expensive check first
if expensiveCheck() && cheapCheck() {
  // ...
}

// RIGHT: Cheap check first (short-circuits expensive)
if cheapCheck() && expensiveCheck() {
  // ...
}

// Example
func isEligible(user *User) bool {
  // Cheap checks first
  return user != nil &&
         user.Active &&           // bool check
         user.Age >= 18 &&        // int comparison
         user.hasValidLicense()   // expensive (may hit DB)
}
```

**When NOT to short-circuit:**

```go
// 1. When short-circuit is more expensive than work
func process(s string) string {
  if len(s) < 10 {  // Extra check
    return s        // for tiny savings
  }
  return strings.ToLower(s)
}
// For very cheap operations, check overhead > savings

// 2. When early return has side effects
func logAndProcess(s string) string {
  log.Printf("Processing: %s", s)  // Want this even for empty
  if s == "" {
    return ""
  }
  return process(s)
}

// 3. When check is as expensive as work
func process(data []byte) {
  if bytes.Contains(data, marker) {  // O(n)
    // ... O(n) work
  }
}
// bytes.Contains scans whole slice - no savings
```

**Gotchas:**

```go
// WRONG: Check that doesn't actually help
func normalize(s string) string {
  if len(s) == 0 {
    return s
  }
  return strings.ToLower(s)
}
// strings.ToLower("") is already O(1) and returns ""

// RIGHT: Check only when it saves work
func normalizeAndValidate(s string) (string, error) {
  if s == "" {
    return "", nil  // Skip validation
  }
  s = strings.ToLower(s)
  if err := validate(s); err != nil {  // Expensive
    return "", err
  }
  return s, nil
}

// WRONG: Redundant checks
func process(s string) {
  if s == "" {
    return
  }
  if len(s) == 0 {  // Redundant!
    return
  }
  // ...
}

// WRONG: Check wrong condition
func process(s string) string {
  if s == "" {
    return ""  // Handles empty
  }
  return strings.TrimSpace(s)
}
// TrimSpace(" ") returns "" but we returned " " early!
// Check should match what you're optimizing
```

**Benchmarking fast paths:**

```go
func BenchmarkWithRealDistribution(b *testing.B) {
  // Create realistic input distribution
  inputs := generateRealisticInputs()

  b.Run("NoFastPath", func(b *testing.B) {
    for i := 0; i < b.N; i++ {
      for _, input := range inputs {
        processNoFastPath(input)
      }
    }
  })

  b.Run("WithFastPath", func(b *testing.B) {
    for i := 0; i < b.N; i++ {
      for _, input := range inputs {
        processWithFastPath(input)
      }
    }
  })
}

// Run with realistic data to measure actual improvement
```

**Profiling to find fast path opportunities:**

```bash
# CPU profile - look for functions called with trivial inputs
go tool pprof -http=:8080 cpu.prof

# Add instrumentation to measure input distributions
type Stats struct {
  Total    atomic.Int64
  Empty    atomic.Int64
  Small    atomic.Int64
  Cached   atomic.Int64
}

func process(s string) {
  stats.Total.Add(1)
  if s == "" {
    stats.Empty.Add(1)
    return
  }
  // ...
}

// Log stats periodically to identify fast path candidates
// If Empty is 80% of Total, fast path is valuable
```

**References:**

- [Effective Go](https://go.dev/doc/effective_go)
- [Go Proverbs - Don't just check errors, handle them gracefully](https://go-proverbs.github.io/)
- [Guard clause pattern](https://refactoring.com/catalog/replaceNestedConditionalWithGuardClauses.html)
