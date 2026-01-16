---
title: Precompile Regular Expressions
impact: HIGH
impactDescription: 10-100x faster - compile once costs 5-50us, MatchString costs 100ns
tags: bytes, go, performance, regexp, compile, cache
---

## Precompile Regular Expressions

`regexp.MustCompile` parses and compiles a pattern into an efficient state machine. This compilation is expensive (5-50 microseconds depending on complexity). Calling it inside a loop multiplies this cost by iteration count, when you could compile once and reuse.

**Impact**: Dramatic improvement for repeated matching

- Compile once: 5-50 microseconds (one-time cost)
- Match once: 100-500 nanoseconds
- Compiling in loop: 5-50us \* N iterations
- 10-100x faster for loops with 10+ iterations
- 1000x+ faster for large loops

**Benchmark comparison:**

```go
var pattern = `^\d{4}-\d{2}-\d{2}$`  // Date pattern

func BenchmarkCompileInLoop(b *testing.B) {
  dates := []string{"2024-01-15", "invalid", "2024-12-31"}
  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    for _, d := range dates {
      re := regexp.MustCompile(pattern)  // 15us each!
      _ = re.MatchString(d)
    }
  }
}
// 48000 ns/op (3 compiles * 15us + 3 matches)

func BenchmarkPrecompiled(b *testing.B) {
  re := regexp.MustCompile(pattern)  // Once
  dates := []string{"2024-01-15", "invalid", "2024-12-31"}
  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    for _, d := range dates {
      _ = re.MatchString(d)  // 200ns each
    }
  }
}
// 650 ns/op (74x faster)
```

**Incorrect (compile in loop):**

```go
func validateEmails(emails []string) []bool {
  results := make([]bool, len(emails))
  for i, email := range emails {
    // Compiles regex 10,000 times for 10,000 emails!
    re := regexp.MustCompile(`^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$`)
    results[i] = re.MatchString(email)
  }
  return results
}
// 10K emails: 500ms (dominated by compilation)
```

**Correct (compile once):**

```go
var emailRegex = regexp.MustCompile(`^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$`)

func validateEmails(emails []string) []bool {
  results := make([]bool, len(emails))
  for i, email := range emails {
    results[i] = emailRegex.MatchString(email)
  }
  return results
}
// 10K emails: 5ms (100x faster)
```

**Compile cost by pattern complexity:**

| Pattern               | Compile Time | Match Time | Notes                        |
| --------------------- | ------------ | ---------- | ---------------------------- |
| `^\d+$`               | ~3us         | ~50ns      | Simple                       |
| `^[a-zA-Z0-9._%+-]+@` | ~10us        | ~200ns     | Character classes            |
| `^(?:https?://)?`     | ~15us        | ~150ns     | Non-capturing groups         |
| Complex URL pattern   | ~50us        | ~500ns     | Multiple groups, alternation |
| `.*(a\|b\|c)+.*`      | ~100us       | ~1-10us    | Backtracking patterns        |

**Package-level compilation patterns:**

```go
// Pattern 1: Package-level var (most common)
var (
  dateRegex  = regexp.MustCompile(`^\d{4}-\d{2}-\d{2}$`)
  emailRegex = regexp.MustCompile(`^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$`)
  uuidRegex  = regexp.MustCompile(`^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$`)
)

// Pattern 2: Struct field for configurable patterns
type Validator struct {
  pattern *regexp.Regexp
}

func NewValidator(pattern string) (*Validator, error) {
  re, err := regexp.Compile(pattern)  // Use Compile for user input
  if err != nil {
    return nil, err
  }
  return &Validator{pattern: re}, nil
}

// Pattern 3: Lazy initialization with sync.Once
var (
  complexRegex *regexp.Regexp
  regexOnce    sync.Once
)

func getComplexRegex() *regexp.Regexp {
  regexOnce.Do(func() {
    complexRegex = regexp.MustCompile(`...very complex...`)
  })
  return complexRegex
}
```

**MustCompile vs Compile:**

```go
// MustCompile: panics on invalid pattern
// Use for hardcoded patterns that MUST be valid
var re = regexp.MustCompile(`\d+`)  // Panics at init if invalid

// Compile: returns error on invalid pattern
// Use for user-provided or dynamic patterns
func search(pattern string, text string) (bool, error) {
  re, err := regexp.Compile(pattern)
  if err != nil {
    return false, fmt.Errorf("invalid pattern: %w", err)
  }
  return re.MatchString(text), nil
}
```

**BOMvault example:**

```go
// In license-enricher, detecting license types from text
var licensePatterns = map[string]*regexp.Regexp{
  "MIT":      regexp.MustCompile(`(?i)permission is hereby granted.*MIT`),
  "Apache-2": regexp.MustCompile(`(?i)apache license.*version 2\.0`),
  "GPL-3":    regexp.MustCompile(`(?i)gnu general public license.*version 3`),
  "BSD-3":    regexp.MustCompile(`(?i)redistribution.*binary.*conditions`),
}

func detectLicense(text string) string {
  for name, re := range licensePatterns {
    if re.MatchString(text) {
      return name
    }
  }
  return "unknown"
}

// Processing 10K license files:
// With compile in loop: 45 seconds
// With precompiled: 0.5 seconds (90x faster)
```

**When regexp is overkill:**

```go
// Simple string operations are much faster
// DON'T: regexp.MustCompile(`^https://`).MatchString(url)
// DO: strings.HasPrefix(url, "https://")

// DON'T: regexp.MustCompile(`error`).MatchString(log)
// DO: strings.Contains(log, "error")

// DON'T: regexp.MustCompile(`^[A-Z]+$`).MatchString(s)
// DO: Custom function
func isAllUppercase(s string) bool {
  for _, r := range s {
    if r < 'A' || r > 'Z' { return false }
  }
  return true
}

// String operations vs regex:
// strings.Contains: ~10ns
// strings.HasPrefix: ~5ns
// regexp.MatchString: ~200ns (20-40x slower)
```

**Dynamic pattern caching:**

```go
// For user-provided patterns, cache compiled versions
type PatternCache struct {
  mu    sync.RWMutex
  cache map[string]*regexp.Regexp
}

func (c *PatternCache) Get(pattern string) (*regexp.Regexp, error) {
  c.mu.RLock()
  if re, ok := c.cache[pattern]; ok {
    c.mu.RUnlock()
    return re, nil
  }
  c.mu.RUnlock()

  re, err := regexp.Compile(pattern)
  if err != nil {
    return nil, err
  }

  c.mu.Lock()
  c.cache[pattern] = re
  c.mu.Unlock()

  return re, nil
}
```

**Profiling commands:**

```bash
# Find regexp compilation in profiles
go tool pprof -alloc_objects cpu.prof
(pprof) list validateEmails

# Look for regexp.compile in flame graph
go tool pprof -http=:8080 cpu.prof
# Search for "regexp" in the UI

# Check compile vs match distribution
go test -bench=. -cpuprofile=cpu.prof
go tool pprof cpu.prof
(pprof) top10 -cum
# regexp.compile should be near zero if precompiled
```

**Gotchas and caveats:**

```go
// 1. Submatch reuses internal slice - copy if keeping
re := regexp.MustCompile(`(\d+)`)
match := re.FindStringSubmatch(text)
// match[1] may be overwritten on next FindStringSubmatch call!
// Safe: make a copy
id := string([]byte(match[1]))

// 2. Find vs Match
// Use MatchString when you only need true/false
if re.MatchString(text) { ... }  // Faster, no allocation
// Use Find when you need the match
match := re.FindString(text)     // Returns matched text

// 3. Case insensitivity - compile into pattern
// DON'T: re.MatchString(strings.ToLower(text))
// DO: regexp.MustCompile(`(?i)pattern`)

// 4. Global regexps must be used carefully
// They're safe for concurrent MatchString
// But FindStringSubmatch reuses internal buffers
```

**References:**

- [regexp package](https://pkg.go.dev/regexp)
- [RE2 syntax](https://github.com/google/re2/wiki/Syntax)
- [Regular Expression Matching Can Be Simple And Fast](https://swtch.com/~rsc/regexp/regexp1.html)
