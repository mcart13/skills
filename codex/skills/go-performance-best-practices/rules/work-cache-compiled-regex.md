---
title: Cache Compiled Regex
impact: MEDIUM
impactDescription: 10-100x faster matching - compilation cost is 1000x+ more than matching
tags: work, go, performance, regex, compile, cache
---

## Cache Compiled Regex

Regex compilation involves parsing the pattern, building an NFA/DFA, and allocating state machines. This is expensive - often 1000x or more than the actual matching operation. Compiling the same pattern repeatedly in hot paths is pure waste. Compile once at initialization, reuse forever.

**Impact**: Order of magnitude improvement for regex-heavy code

- Compilation: ~1-10 microseconds per pattern
- Matching: ~100-1000 nanoseconds
- Ratio: compilation is 10-100x more expensive
- Hot path with regex: massive CPU waste if recompiling
- Cache at init or first use, never per-call

**Benchmark comparison:**

```go
var pattern = `^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$`

func BenchmarkCompileEveryTime(b *testing.B) {
  for i := 0; i < b.N; i++ {
    re := regexp.MustCompile(pattern)
    _ = re.MatchString("test@example.com")
  }
}
// 15000 ns/op, 25 allocs/op

func BenchmarkCachedRegex(b *testing.B) {
  re := regexp.MustCompile(pattern)
  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    _ = re.MatchString("test@example.com")
  }
}
// 150 ns/op, 0 allocs/op (100x faster)
```

**Incorrect (compile each time):**

```go
func IsValidEmail(email string) bool {
  // Compiles pattern every call - 100x overhead!
  re := regexp.MustCompile(`^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$`)
  return re.MatchString(email)
}
// 1000 validations = 1000 compilations = slow
```

**Correct (compile once):**

```go
var emailRegex = regexp.MustCompile(`^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$`)

func IsValidEmail(email string) bool {
  return emailRegex.MatchString(email)
}
// 1000 validations = 0 compilations = fast
```

**BOMvault example:**

```go
// In license-enricher, parsing SPDX license identifiers
var (
  // SPDX license pattern: MIT, Apache-2.0, GPL-3.0-or-later, etc.
  spdxLicenseRegex = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9.-]*[A-Za-z0-9]$`)

  // Version extraction: Apache-2.0 -> 2.0
  versionRegex = regexp.MustCompile(`-(\d+(?:\.\d+)*)(?:-|$)`)

  // License modifier: GPL-3.0-or-later -> or-later
  modifierRegex = regexp.MustCompile(`-(or-later|only|with-[A-Za-z0-9-]+)$`)
)

func (e *Enricher) ParseLicenseIdentifier(id string) (*LicenseInfo, error) {
  if !spdxLicenseRegex.MatchString(id) {
    return nil, fmt.Errorf("invalid SPDX identifier: %s", id)
  }

  info := &LicenseInfo{ID: id}

  if matches := versionRegex.FindStringSubmatch(id); len(matches) > 1 {
    info.Version = matches[1]
  }

  if matches := modifierRegex.FindStringSubmatch(id); len(matches) > 1 {
    info.Modifier = matches[1]
  }

  return info, nil
}

// Processing 50K license identifiers:
// Compile every time: 12 seconds
// Cached regexes: 0.15 seconds (80x faster)
```

**Multiple regex patterns:**

```go
// Group related patterns
type LicensePatterns struct {
  SPDX      *regexp.Regexp
  Version   *regexp.Regexp
  Modifier  *regexp.Regexp
  Exception *regexp.Regexp
}

var licensePatterns = &LicensePatterns{
  SPDX:      regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9.-]*$`),
  Version:   regexp.MustCompile(`-(\d+(?:\.\d+)*)`),
  Modifier:  regexp.MustCompile(`-(or-later|only)`),
  Exception: regexp.MustCompile(` WITH ([A-Za-z0-9-]+)$`),
}

func parseLicense(id string) *License {
  return &License{
    Valid:     licensePatterns.SPDX.MatchString(id),
    Version:   licensePatterns.Version.FindStringSubmatch(id),
    Modifier:  licensePatterns.Modifier.FindString(id),
    Exception: licensePatterns.Exception.FindStringSubmatch(id),
  }
}
```

**Lazy initialization pattern:**

```go
import "sync"

var (
  complexPatternOnce sync.Once
  complexPattern     *regexp.Regexp
)

func getComplexPattern() *regexp.Regexp {
  complexPatternOnce.Do(func() {
    // Only compiles if/when needed
    complexPattern = regexp.MustCompile(`...complex pattern...`)
  })
  return complexPattern
}

func match(s string) bool {
  return getComplexPattern().MatchString(s)
}
```

**Dynamic patterns (user input):**

```go
import "sync"

type PatternCache struct {
  mu       sync.RWMutex
  patterns map[string]*regexp.Regexp
}

func NewPatternCache() *PatternCache {
  return &PatternCache{
    patterns: make(map[string]*regexp.Regexp),
  }
}

func (c *PatternCache) Get(pattern string) (*regexp.Regexp, error) {
  // Fast path: read lock
  c.mu.RLock()
  if re, ok := c.patterns[pattern]; ok {
    c.mu.RUnlock()
    return re, nil
  }
  c.mu.RUnlock()

  // Slow path: compile and cache
  c.mu.Lock()
  defer c.mu.Unlock()

  // Double-check after acquiring write lock
  if re, ok := c.patterns[pattern]; ok {
    return re, nil
  }

  re, err := regexp.Compile(pattern)
  if err != nil {
    return nil, err
  }

  c.patterns[pattern] = re
  return re, nil
}

// Usage
var patternCache = NewPatternCache()

func matchUserPattern(pattern, input string) (bool, error) {
  re, err := patternCache.Get(pattern)
  if err != nil {
    return false, err
  }
  return re.MatchString(input), nil
}
```

**When regex alternatives are faster:**

```go
// Simple prefix check - don't use regex
// WRONG
var prefixRe = regexp.MustCompile(`^CVE-`)
prefixRe.MatchString(s)

// RIGHT - 10x faster
strings.HasPrefix(s, "CVE-")

// Simple contains - don't use regex
// WRONG
var containsRe = regexp.MustCompile(`error`)
containsRe.MatchString(s)

// RIGHT - 5x faster
strings.Contains(s, "error")

// Character class check - don't use regex
// WRONG
var digitRe = regexp.MustCompile(`^\d+$`)
digitRe.MatchString(s)

// RIGHT - 3x faster
func isDigits(s string) bool {
  for _, c := range s {
    if c < '0' || c > '9' {
      return false
    }
  }
  return len(s) > 0
}
```

**MustCompile vs Compile:**

```go
// MustCompile: panics on invalid pattern
// Use for known-good patterns at init time
var validPattern = regexp.MustCompile(`\d+`)  // Safe: known pattern

// Compile: returns error for invalid pattern
// Use for user-provided or dynamic patterns
func matchUserRegex(pattern, input string) (bool, error) {
  re, err := regexp.Compile(pattern)
  if err != nil {
    return false, fmt.Errorf("invalid pattern: %w", err)
  }
  return re.MatchString(input), nil
}
```

**Gotchas:**

```go
// WRONG: MustCompile in function (compiles every call)
func match(s string) bool {
  re := regexp.MustCompile(`\d+`)  // Compiles every call!
  return re.MatchString(s)
}

// WRONG: Panic risk with user input
func match(pattern, s string) bool {
  re := regexp.MustCompile(pattern)  // May panic!
  return re.MatchString(s)
}

// WRONG: Not handling compile errors
func match(pattern, s string) bool {
  re, _ := regexp.Compile(pattern)  // Ignoring error!
  return re.MatchString(s)           // Nil pointer panic if invalid
}

// RIGHT: Handle errors for dynamic patterns
func match(pattern, s string) (bool, error) {
  re, err := regexp.Compile(pattern)
  if err != nil {
    return false, err
  }
  return re.MatchString(s), nil
}
```

**Thread safety:**

```go
// regexp.Regexp is safe for concurrent use
// No mutex needed for matching operations
var re = regexp.MustCompile(`\d+`)

func handler(w http.ResponseWriter, r *http.Request) {
  // Safe: multiple goroutines can match concurrently
  if re.MatchString(r.URL.Path) {
    // ...
  }
}
```

**Profiling regex performance:**

```bash
# CPU profile showing regex compilation
go tool pprof -http=:8080 cpu.prof
# Look for: regexp.compile, regexp.(*compiler).*

# Allocation profile
go tool pprof -alloc_objects http://localhost:8080/debug/pprof/heap
# High allocations in regexp.* = recompiling

# Benchmark specific regex
go test -bench=. -benchmem -run=^$ ./...
# Compare cached vs uncached patterns

# Test regex performance
go test -run=^$ -bench=BenchmarkRegex -cpuprofile=cpu.prof
go tool pprof -top cpu.prof
```

**References:**

- [regexp package](https://pkg.go.dev/regexp)
- [regexp syntax](https://pkg.go.dev/regexp/syntax)
- [RE2 - the underlying engine](https://github.com/google/re2/wiki/Syntax)
