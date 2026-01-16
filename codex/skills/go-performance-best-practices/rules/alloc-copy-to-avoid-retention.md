---
title: Copy Small Sub-Slices to Avoid Retention
impact: HIGH
impactDescription: Prevents memory leaks - a 10-byte slice can retain a 10MB backing array
tags: alloc, go, performance, slice, memory, leak
---

## Copy Small Sub-Slices to Avoid Retention

A slice is a view into a backing array. When you create a sub-slice, the new slice shares the same backing array - even if you only need 10 bytes from a 10MB array, the entire array stays in memory until all slices referencing it are garbage collected.

**Impact**: Prevents memory leaks and reduces memory footprint

- A 10-byte sub-slice of a 10MB array retains 10MB
- Common in HTTP handlers, file processing, parsing
- Copying to a new array allows the large array to be GC'd
- Critical for long-lived data extracted from temporary buffers

**Memory leak example:**

```go
// LEAK: Reading files and keeping small portions
func extractHeaders(files []string) [][]byte {
  var headers [][]byte
  for _, f := range files {
    data, _ := os.ReadFile(f)  // 10MB file
    header := data[:64]         // First 64 bytes
    headers = append(headers, header)
  }
  return headers
  // Result: 100 files = 1GB retained (should be 6.4KB)
}
```

**Incorrect (sub-slice retains entire backing array):**

```go
func getPrefix(data []byte) []byte {
  return data[:10]  // Returns view into original array
}
// If data is 10MB, caller holds reference to 10MB
```

**Correct (copy to new, smaller allocation):**

```go
func getPrefix(data []byte) []byte {
  prefix := make([]byte, 10)
  copy(prefix, data[:10])
  return prefix
}
// Caller holds reference to 10-byte array only
```

**Alternative using append:**

```go
func getPrefix(data []byte) []byte {
  return append([]byte(nil), data[:10]...)
}
// append(nil, ...) allocates exactly the needed size
// Slightly less explicit but works
```

**Diagnosing retained memory:**

```bash
# Heap profile shows unexpectedly large inuse_space
go tool pprof -inuse_space http://localhost:8080/debug/pprof/heap
(pprof) top
# Look for functions that shouldn't hold much memory

# Use -inuse_objects to find many small slices holding large arrays
go tool pprof -inuse_objects mem.prof
```

**Common patterns that cause retention:**

```go
// 1. HTTP body parsing
func handler(w http.ResponseWriter, r *http.Request) {
  body, _ := io.ReadAll(r.Body)  // Read entire body
  id := body[0:36]                // Extract UUID
  processID(id)                   // body (potentially large) retained
}

// Fixed:
func handler(w http.ResponseWriter, r *http.Request) {
  body, _ := io.ReadAll(r.Body)
  id := make([]byte, 36)
  copy(id, body[:36])
  processID(id)  // Only 36 bytes retained
}

// 2. String interning from large buffers
func parseConfig(data []byte) string {
  // Find value between quotes
  start := bytes.Index(data, []byte(`"`)) + 1
  end := bytes.Index(data[start:], []byte(`"`)) + start
  return string(data[start:end])  // SAFE: string() copies
}
// Note: string([]byte) always copies, so this is actually safe!

// 3. Slice from large read buffer
var buffer = make([]byte, 64*1024)  // Reused read buffer

func readMessage() []byte {
  n, _ := conn.Read(buffer)
  return buffer[:n]  // BAD: returns view into shared buffer
}

// Fixed:
func readMessage() []byte {
  n, _ := conn.Read(buffer)
  msg := make([]byte, n)
  copy(msg, buffer[:n])
  return msg
}
```

**BOMvault example:**

```go
// In license-enricher, extracting license text from large files
func extractLicenseHeader(content []byte) []byte {
  // Find first 500 bytes or until blank line
  end := bytes.Index(content, []byte("\n\n"))
  if end == -1 || end > 500 {
    end = 500
  }
  if end > len(content) {
    end = len(content)
  }

  // WRONG: Would retain entire file content
  // return content[:end]

  // CORRECT: Copy to new allocation
  header := make([]byte, end)
  copy(header, content[:end])
  return header
}

// Processing 1000 source files (avg 50KB each):
// Without copy: 50MB retained
// With copy: 500KB retained (100x reduction)
```

**When NOT to copy:**

- Data is short-lived (processed and discarded immediately)
- Sub-slice is large (>25% of original) - copying wastes memory
- Source data will be retained anyway
- Performance critical path where allocation matters more than memory

**Rule of thumb:**

```go
// Copy if:
// - Sub-slice size << backing array size (10x smaller or more)
// - Sub-slice will outlive the source data
// - Source is from I/O buffer, file read, network response

// Don't copy if:
// - Sub-slice is temporary (used and discarded)
// - Sub-slice is similar size to source
// - Already in a tight allocation-sensitive loop
```

**Detecting in code review:**

```go
// Red flags - functions returning sub-slices of input:
func processLarge(data []byte) []byte {
  // ... processing ...
  return data[start:end]  // <-- Likely problem if data is large
}

// Green flags - explicit copying:
func processLarge(data []byte) []byte {
  // ... processing ...
  result := make([]byte, end-start)
  copy(result, data[start:end])
  return result
}
```

**References:**

- [Go slices: usage and internals](https://go.dev/blog/slices-intro)
- [Memory leaks in Go](https://go101.org/article/memory-leaking.html)
- [Common Go mistakes: Slice memory retention](https://100go.co/28-slice-memory-leak/)
