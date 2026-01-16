---
title: Use copy() for Bulk Moves
impact: HIGH
impactDescription: 2-5x faster than manual loops - uses optimized memmove
tags: alloc, go, performance, copy, memory
---

## Use copy() for Bulk Moves

The built-in `copy()` function uses runtime-optimized memory operations (often delegating to `memmove`) that are significantly faster than manual element-by-element copying. The compiler can also recognize and optimize `copy()` calls in ways it cannot for loops.

**Impact**: Faster and cleaner bulk data movement

- 2-5x faster than manual loops for slices > 8 elements
- Uses optimized assembly/intrinsics for memory movement
- Handles overlapping slices correctly (memmove semantics)
- Returns the number of elements copied (useful for partial copies)

**Incorrect (manual loop - slow and verbose):**

```go
func cloneSlice(src []byte) []byte {
  dst := make([]byte, len(src))
  for i := 0; i < len(src); i++ {
    dst[i] = src[i]  // Bounds check on each iteration
  }
  return dst
}
// Compiler cannot always optimize this to memmove
```

**Correct (copy builtin - fast and clear):**

```go
func cloneSlice(src []byte) []byte {
  dst := make([]byte, len(src))
  copy(dst, src)  // Uses runtime.memmove
  return dst
}
// Single optimized call, no per-element overhead
```

**Alternative using append (also optimized):**

```go
func cloneSlice(src []byte) []byte {
  return append([]byte(nil), src...)
}
// append to nil allocates exact size and uses optimized copy
// More concise but slightly less explicit
```

**Copy semantics:**

```go
// copy(dst, src) returns min(len(dst), len(src))
// It copies that many elements

dst := make([]byte, 5)
src := []byte{1, 2, 3, 4, 5, 6, 7, 8}
n := copy(dst, src)  // n = 5, dst = [1 2 3 4 5]

// Partial copy into existing slice
buffer := make([]byte, 100)
header := []byte("HTTP/1.1 200 OK\r\n")
n := copy(buffer, header)
// buffer[:n] contains header, rest is zeros
```

**Overlapping slices:**

```go
// copy() handles overlapping memory correctly
data := []byte{1, 2, 3, 4, 5}

// Shift left (overlapping dst and src)
copy(data[0:], data[1:])  // data = [2, 3, 4, 5, 5]

// Shift right requires temp or reverse copy
// This is WRONG: copy(data[1:], data[0:])  // corrupts data
// Use append or manual reverse iteration instead
```

**Performance comparison:**

```go
func BenchmarkManualCopy(b *testing.B) {
  src := make([]byte, 1000)
  dst := make([]byte, 1000)
  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    for j := range src {
      dst[j] = src[j]
    }
  }
}
// ~450 ns/op

func BenchmarkBuiltinCopy(b *testing.B) {
  src := make([]byte, 1000)
  dst := make([]byte, 1000)
  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    copy(dst, src)
  }
}
// ~90 ns/op (5x faster)
```

**BOMvault example:**

```go
// In graph-ingest, copying SBOM bytes for storage
func storeWithBackup(original []byte) {
  // Create independent copy for backup storage
  backup := make([]byte, len(original))
  copy(backup, original)

  // Now original can be modified without affecting backup
  storage.PutBackup(backup)

  // Process original
  processInPlace(original)
}
```

**When copy() is especially valuable:**

- Large slices (> 64 bytes) - memmove shines
- Hot paths - every ns/op matters
- Overlapping memory - correctness guaranteed
- Replacing manual loops - cleaner code

**Common copy patterns:**

```go
// Clone a slice
clone := append([]byte(nil), original...)
// or
clone := make([]byte, len(original))
copy(clone, original)

// Prepend to a slice
result := make([]byte, len(prefix)+len(data))
copy(result, prefix)
copy(result[len(prefix):], data)

// Insert into a slice
result := make([]byte, len(slice)+len(insert))
copy(result, slice[:pos])
copy(result[pos:], insert)
copy(result[pos+len(insert):], slice[pos:])
```

**When manual loops are needed:**

- Transformation during copy (e.g., uppercasing)
- Sparse copy (skip certain elements)
- Type conversion during copy
- Non-slice data structures

**References:**

- [builtin copy documentation](https://pkg.go.dev/builtin#copy)
- [Runtime memmove implementation](https://github.com/golang/go/blob/master/src/runtime/memmove_amd64.s)
