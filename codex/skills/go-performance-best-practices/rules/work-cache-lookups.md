---
title: Cache Repeated Lookups
impact: MEDIUM
impactDescription: O(1) vs O(n) - 10000 lookups in 100-item list is 1M comparisons vs 10K
tags: work, go, performance, map, set, lookup, cache, complexity
---

## Cache Repeated Lookups

Checking membership in a slice is O(n) - you scan until found. With many lookups, this becomes O(n\*m) where m is lookups. A map provides O(1) expected lookup. Convert to map once, then all lookups are constant time regardless of collection size.

**Impact**: Linear to constant time complexity

- Slice lookup: O(n) per lookup
- Map lookup: O(1) expected per lookup
- 1000 lookups in 100-item slice: 100,000 comparisons
- 1000 lookups in 100-item map: 1,000 hash operations
- Critical for allowlists, blocklists, deduplication

**Benchmark comparison:**

```go
func BenchmarkSliceLookup(b *testing.B) {
  items := make([]string, 1000)
  for i := range items {
    items[i] = fmt.Sprintf("item-%d", i)
  }
  target := "item-999"  // Worst case

  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    for _, v := range items {
      if v == target {
        break
      }
    }
  }
}
// 15000 ns/op

func BenchmarkMapLookup(b *testing.B) {
  items := make(map[string]struct{}, 1000)
  for i := 0; i < 1000; i++ {
    items[fmt.Sprintf("item-%d", i)] = struct{}{}
  }
  target := "item-999"

  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    _, _ = items[target]
  }
}
// 25 ns/op (600x faster)
```

**Incorrect (scan every time):**

```go
func isAllowed(id string, allowlist []string) bool {
  for _, v := range allowlist {
    if v == id {
      return true
    }
  }
  return false
}

// Called 10,000 times with 100-item allowlist
// = 1,000,000 string comparisons
```

**Correct (map lookup):**

```go
type AllowList struct {
  set map[string]struct{}
}

func NewAllowList(items []string) *AllowList {
  set := make(map[string]struct{}, len(items))
  for _, item := range items {
    set[item] = struct{}{}
  }
  return &AllowList{set: set}
}

func (a *AllowList) IsAllowed(id string) bool {
  _, ok := a.set[id]
  return ok
}

// Called 10,000 times with 100-item allowlist
// = 10,000 hash lookups (100x fewer operations)
```

**BOMvault example:**

```go
// In vulnerability-enricher, checking if CVE affects component
type ComponentMatcher struct {
  // Map from package name to versions that have vulnerabilities
  affectedVersions map[string]map[string]struct{}
}

func NewComponentMatcher(vulns []*Vulnerability) *ComponentMatcher {
  m := &ComponentMatcher{
    affectedVersions: make(map[string]map[string]struct{}),
  }

  for _, vuln := range vulns {
    for _, affected := range vuln.AffectedPackages {
      if m.affectedVersions[affected.Name] == nil {
        m.affectedVersions[affected.Name] = make(map[string]struct{})
      }
      for _, version := range affected.Versions {
        m.affectedVersions[affected.Name][version] = struct{}{}
      }
    }
  }

  return m
}

func (m *ComponentMatcher) IsAffected(pkg, version string) bool {
  versions, ok := m.affectedVersions[pkg]
  if !ok {
    return false
  }
  _, affected := versions[version]
  return affected
}

// Checking 10K components against 50K vulns with 5 affected versions each:
// Slice scan: O(10K * 50K * 5) = 2.5 billion comparisons
// Map lookup: O(10K * 2) = 20K hash lookups
// Result: seconds vs milliseconds
```

**Set operations with maps:**

```go
// Set type using empty struct (0 bytes)
type StringSet map[string]struct{}

func NewStringSet(items ...string) StringSet {
  set := make(StringSet, len(items))
  for _, item := range items {
    set[item] = struct{}{}
  }
  return set
}

func (s StringSet) Add(item string) {
  s[item] = struct{}{}
}

func (s StringSet) Contains(item string) bool {
  _, ok := s[item]
  return ok
}

func (s StringSet) Remove(item string) {
  delete(s, item)
}

// Set intersection
func (s StringSet) Intersect(other StringSet) StringSet {
  result := make(StringSet)
  for item := range s {
    if other.Contains(item) {
      result.Add(item)
    }
  }
  return result
}

// Set union
func (s StringSet) Union(other StringSet) StringSet {
  result := make(StringSet, len(s)+len(other))
  for item := range s {
    result.Add(item)
  }
  for item := range other {
    result.Add(item)
  }
  return result
}
```

**Deduplication:**

```go
// WRONG: O(n^2) deduplication
func dedupeSlowly(items []string) []string {
  result := make([]string, 0)
  for _, item := range items {
    found := false
    for _, r := range result {
      if r == item {
        found = true
        break
      }
    }
    if !found {
      result = append(result, item)
    }
  }
  return result
}
// 10K items = 50M comparisons

// RIGHT: O(n) deduplication
func dedupe(items []string) []string {
  seen := make(map[string]struct{}, len(items))
  result := make([]string, 0, len(items))
  for _, item := range items {
    if _, ok := seen[item]; !ok {
      seen[item] = struct{}{}
      result = append(result, item)
    }
  }
  return result
}
// 10K items = 10K hash operations
```

**When to use slice instead of map:**

```go
// 1. Very small collections (< 10 items)
// Map overhead exceeds linear scan benefit
small := []string{"a", "b", "c"}
for _, v := range small {  // OK - only 3 iterations max
  if v == target {
    return true
  }
}

// 2. Single lookup (no repeated access)
// Building map is wasted work
if slices.Contains(list, target) {  // Go 1.21+
  // ...
}

// 3. Need ordered iteration
// Maps have random iteration order
ordered := []string{"first", "second", "third"}
for _, v := range ordered {
  process(v)
}

// 4. Memory-constrained and sparse access
// Map has overhead per entry
```

**Integer sets:**

```go
// For dense integer ranges, consider bitset
type BitSet struct {
  bits []uint64
}

func NewBitSet(max int) *BitSet {
  return &BitSet{
    bits: make([]uint64, (max+63)/64),
  }
}

func (b *BitSet) Set(i int) {
  b.bits[i/64] |= 1 << (i % 64)
}

func (b *BitSet) Contains(i int) bool {
  return b.bits[i/64]&(1<<(i%64)) != 0
}

// For sparse integers, use map
type IntSet map[int]struct{}
```

**LRU cache for computed values:**

```go
import "github.com/hashicorp/golang-lru/v2"

// Cache expensive computations
type ExpensiveComputer struct {
  cache *lru.Cache[string, *Result]
}

func NewExpensiveComputer(size int) *ExpensiveComputer {
  cache, _ := lru.New[string, *Result](size)
  return &ExpensiveComputer{cache: cache}
}

func (c *ExpensiveComputer) Compute(key string) *Result {
  if result, ok := c.cache.Get(key); ok {
    return result  // Cache hit: O(1)
  }

  result := expensiveOperation(key)  // Cache miss: do work
  c.cache.Add(key, result)
  return result
}
```

**Gotchas:**

```go
// WRONG: Building map for single lookup
func containsOnce(items []string, target string) bool {
  set := make(map[string]struct{}, len(items))
  for _, item := range items {
    set[item] = struct{}{}  // O(n) to build
  }
  _, ok := set[target]  // O(1) to lookup
  return ok
}
// Total: O(n) - same as linear scan, but with allocation overhead!

// RIGHT: Linear scan for single lookup
func containsOnce(items []string, target string) bool {
  for _, item := range items {
    if item == target {
      return true
    }
  }
  return false
}

// WRONG: Using map[string]bool
set := make(map[string]bool)
set["item"] = true
// Wastes 1 byte per entry

// RIGHT: Using map[string]struct{}
set := make(map[string]struct{})
set["item"] = struct{}{}
// 0 bytes per entry (key only)

// WRONG: Not preallocating map
set := make(map[string]struct{})  // Will grow and rehash
for _, item := range largeSlice {
  set[item] = struct{}{}
}

// RIGHT: Preallocate
set := make(map[string]struct{}, len(largeSlice))
for _, item := range largeSlice {
  set[item] = struct{}{}
}
```

**Thread-safe lookup cache:**

```go
import "sync"

type SafeSet struct {
  mu   sync.RWMutex
  data map[string]struct{}
}

func NewSafeSet() *SafeSet {
  return &SafeSet{data: make(map[string]struct{})}
}

func (s *SafeSet) Contains(key string) bool {
  s.mu.RLock()
  defer s.mu.RUnlock()
  _, ok := s.data[key]
  return ok
}

func (s *SafeSet) Add(key string) {
  s.mu.Lock()
  defer s.mu.Unlock()
  s.data[key] = struct{}{}
}

// For read-heavy workloads, sync.Map may be better
var safeSet sync.Map

func contains(key string) bool {
  _, ok := safeSet.Load(key)
  return ok
}
```

**Profiling lookup performance:**

```bash
# CPU profile for lookup-heavy code
go tool pprof -http=:8080 cpu.prof
# Look for time in runtime.mapaccess*, range loops

# Allocation profile
go tool pprof -alloc_objects heap.prof
# High map allocations = building maps repeatedly

# Benchmark different approaches
go test -bench=BenchmarkLookup -benchmem

# Compare complexity visually
# Plot time vs collection size
```

**References:**

- [Effective Go - Maps](https://go.dev/doc/effective_go#maps)
- [Go maps in action](https://go.dev/blog/maps)
- [hashicorp/golang-lru](https://github.com/hashicorp/golang-lru)
