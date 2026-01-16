---
title: Use get_unchecked Only with Proven Bounds
impact: MEDIUM
impactDescription: 5-30% faster in tight loops, eliminates bounds checks when indices are mathematically guaranteed
tags: unsafe, bounds-check, get_unchecked, indexing, performance
---

## Use get_unchecked Only with Proven Bounds

Bounds checking adds a comparison and branch on every array access. In tight loops where indices are mathematically guaranteed valid (e.g., iterating `0..len`), `get_unchecked` can provide measurable speedups - but it's unsafe and undefined behavior if bounds are violated. The compiler often eliminates bounds checks automatically; only use `get_unchecked` after profiling proves it's a bottleneck.

**Impact**: get_unchecked vs checked indexing:

- Bounds check cost: ~0.5-2ns per access
- Tight loop (1M iterations): 1-5ms overhead
- Typical speedup: 5-30% in hot loops
- Risk: UB if bounds violated (program is UNSOUND)
- Mitigation: LLVM often removes bounds checks automatically

**How bounds checking works:**

```
BOUNDS-CHECKED ACCESS (slice[i]):
┌─────────────────────────────────────────────────────────────┐
│  1. Load slice.len()                                        │
│  2. Compare: i < len?                                       │
│     ├── YES: Load slice.ptr + i * element_size             │
│     └── NO:  panic!("index out of bounds")                 │
│                                                             │
│  In hot loops, this compare+branch happens EVERY iteration  │
└─────────────────────────────────────────────────────────────┘

UNCHECKED ACCESS (slice.get_unchecked(i)):
┌─────────────────────────────────────────────────────────────┐
│  1. Load slice.ptr + i * element_size                       │
│                                                             │
│  No comparison, no branch. If i >= len: UNDEFINED BEHAVIOR  │
│  Memory corruption, crashes, security vulnerabilities       │
└─────────────────────────────────────────────────────────────┘

LLVM OPTIMIZATION (often automatic!):
┌─────────────────────────────────────────────────────────────┐
│  for i in 0..slice.len() {      // LLVM sees: i < len       │
│      slice[i]                   // LLVM proves: always valid│
│  }                              // Bounds check REMOVED     │
└─────────────────────────────────────────────────────────────┘
```

**Incorrect (unchecked without proof):**

```rust
// WRONG: No guarantee that i is in bounds
fn sum_bad(slice: &[i32], indices: &[usize]) -> i32 {
    let mut total = 0;
    for &i in indices {
        unsafe { total += *slice.get_unchecked(i); }  // UB if i >= slice.len()!
    }
    total
}
// If indices contains ANY invalid index: memory corruption, crashes, exploits

// WRONG: Off-by-one errors are common
fn process_bad(data: &[u8]) {
    for i in 0..=data.len() {  // <= instead of <
        unsafe { println!("{}", data.get_unchecked(i)); }  // UB on last iteration!
    }
}

// WRONG: Not considering concurrent modification
fn concurrent_bad(vec: &mut Vec<i32>, i: usize) {
    if i < vec.len() {
        // Some code that might push/pop...
        vec.push(42);
        // Now i might be out of bounds!
        unsafe { *vec.get_unchecked_mut(i) = 0; }  // UB!
    }
}
```

**Correct (bounds mathematically guaranteed):**

```rust
// CORRECT: Loop bounds guarantee validity
fn sum_good(slice: &[i32]) -> i32 {
    let mut total = 0;
    for i in 0..slice.len() {  // i is ALWAYS < slice.len()
        unsafe { total += *slice.get_unchecked(i); }
    }
    total
}
// Note: This pattern is often auto-optimized by LLVM anyway

// CORRECT: Pre-validated indices
fn sum_validated(slice: &[i32], indices: &[usize]) -> i32 {
    // Validate ALL indices FIRST
    let max_idx = indices.iter().max().copied().unwrap_or(0);
    assert!(indices.is_empty() || max_idx < slice.len(), "index out of bounds");

    let mut total = 0;
    for &i in indices {
        // Now we know all indices are valid
        unsafe { total += *slice.get_unchecked(i); }
    }
    total
}

// CORRECT: Using slice patterns for bounds proof
fn process_pairs(slice: &[i32]) -> i32 {
    let mut sum = 0;
    let len = slice.len();
    let pairs = len / 2;

    for i in 0..pairs {
        // i < pairs means 2*i + 1 < len
        unsafe {
            sum += slice.get_unchecked(2 * i) + slice.get_unchecked(2 * i + 1);
        }
    }
    sum
}

// CORRECT: Encapsulate with documented invariants
/// Safety: indices must all be < slice.len()
unsafe fn sum_unchecked_inner(slice: &[i32], indices: &[usize]) -> i32 {
    indices.iter().map(|&i| *slice.get_unchecked(i)).sum()
}

fn sum_safe_wrapper(slice: &[i32], indices: &[usize]) -> i32 {
    // Validate bounds once
    for &i in indices {
        assert!(i < slice.len(), "index {} out of bounds for len {}", i, slice.len());
    }
    // Then use unchecked
    unsafe { sum_unchecked_inner(slice, indices) }
}
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};

fn bench_indexing(c: &mut Criterion) {
    let data: Vec<i32> = (0..10_000).collect();

    c.bench_function("checked_indexing", |b| {
        b.iter(|| {
            let mut sum = 0i32;
            for i in 0..data.len() {
                sum = sum.wrapping_add(data[i]);  // Bounds checked
            }
            black_box(sum)
        })
    });

    c.bench_function("unchecked_indexing", |b| {
        b.iter(|| {
            let mut sum = 0i32;
            for i in 0..data.len() {
                unsafe { sum = sum.wrapping_add(*data.get_unchecked(i)); }
            }
            black_box(sum)
        })
    });

    c.bench_function("iterator", |b| {
        b.iter(|| {
            let sum: i32 = data.iter().sum();
            black_box(sum)
        })
    });
}
// Typical results:
// checked_indexing:   [8.2 µs 8.5 µs 8.8 µs]
// unchecked_indexing: [7.1 µs 7.3 µs 7.5 µs] (~15% faster)
// iterator:           [7.0 µs 7.2 µs 7.4 µs] (same as unchecked!)
//
// LESSON: Iterators are usually as fast as unchecked and 100% safe!
```

**When get_unchecked actually helps:**

```rust
// CASE 1: Random access with pre-validated indices
fn lookup_many(table: &[Entry], indices: &[usize]) -> Vec<&Entry> {
    // After validation, unchecked can help
    debug_assert!(indices.iter().all(|&i| i < table.len()));
    indices.iter()
        .map(|&i| unsafe { table.get_unchecked(i) })
        .collect()
}

// CASE 2: Known-size buffer operations
fn process_chunk(chunk: &[u8; 16]) -> u32 {
    // Indices 0-15 are always valid for [u8; 16]
    unsafe {
        let a = *chunk.get_unchecked(0) as u32;
        let b = *chunk.get_unchecked(4) as u32;
        let c = *chunk.get_unchecked(8) as u32;
        let d = *chunk.get_unchecked(12) as u32;
        a + b + c + d
    }
}

// CASE 3: SIMD-like manual unrolling
fn dot_product_unrolled(a: &[f32], b: &[f32]) -> f32 {
    assert_eq!(a.len(), b.len());
    let len = a.len();
    let chunks = len / 4;
    let mut sum = 0.0;

    for i in 0..chunks {
        let base = i * 4;
        unsafe {
            sum += a.get_unchecked(base + 0) * b.get_unchecked(base + 0);
            sum += a.get_unchecked(base + 1) * b.get_unchecked(base + 1);
            sum += a.get_unchecked(base + 2) * b.get_unchecked(base + 2);
            sum += a.get_unchecked(base + 3) * b.get_unchecked(base + 3);
        }
    }

    // Handle remainder safely
    for i in (chunks * 4)..len {
        sum += a[i] * b[i];
    }
    sum
}
```

**When NOT to use get_unchecked:**

```rust
// 1. When iterators work (almost always!)
// Iterators compile to the same code and are safe
for &val in slice.iter() { ... }  // Use this!
for i in 0..slice.len() { unsafe { slice.get_unchecked(i) } }  // Don't!

// 2. When indices come from untrusted input
fn user_request(data: &[u8], user_index: usize) {
    // NEVER trust user input with get_unchecked
    data.get(user_index).map(|b| process(b));  // Safe
}

// 3. When the loop is not hot
fn setup_once(config: &[Setting]) {
    // Bounds checks in startup code don't matter
    for i in 0..config.len() {
        apply_setting(&config[i]);  // Fine
    }
}

// 4. When LLVM already optimizes it
fn already_optimized(slice: &[i32]) -> i32 {
    let mut sum = 0;
    for i in 0..slice.len() {
        sum += slice[i];  // LLVM removes bounds check!
    }
    sum
}
// Check assembly to verify

// 5. Complex index calculations
fn complex_index(data: &[u8], x: usize, y: usize, width: usize) {
    let i = y * width + x;  // Easy to mess up
    data.get(i).map(|b| process(b));  // Safer
}
```

**Checking if LLVM removed bounds checks:**

```bash
# Compile with optimizations and emit assembly
RUSTFLAGS="--emit=asm" cargo build --release

# Look for panic strings (bounds checks remain)
grep "index out of bounds" target/release/deps/*.s

# Or use cargo-show-asm
cargo install cargo-show-asm
cargo asm my_crate::my_function --rust

# Look for these patterns in assembly:
# - cmp + jae (compare + jump if above/equal = bounds check)
# - call to panic handler
# - "index out of bounds" string reference
```

**Debug assertions for unchecked code:**

```rust
/// Unchecked indexing with debug-mode bounds check
#[inline]
unsafe fn get_unchecked_debug<T>(slice: &[T], i: usize) -> &T {
    debug_assert!(i < slice.len(), "index {} out of bounds for len {}", i, slice.len());
    slice.get_unchecked(i)
}

// Use in hot loops
for i in 0..slice.len() {
    unsafe { process(get_unchecked_debug(slice, i)); }
}
// Debug builds: Bounds checked, catches bugs
// Release builds: Unchecked, maximum speed
```

**Common mistakes:**

1. **Using get_unchecked for untrusted indices**: Security vulnerability
2. **Off-by-one in loop bounds**: `0..=len` instead of `0..len`
3. **Not profiling first**: Often no speedup because LLVM optimizes
4. **Using get_unchecked instead of iterators**: Iterators are equally fast
5. **Forgetting concurrent modification**: Length can change between check and access
6. **Not documenting safety invariants**: Future maintainers won't know bounds are proven

**Profiling for bounds check overhead:**

```bash
# Profile hot loops
perf record -g ./target/release/myapp
perf report
# Look for time in core::panicking functions

# Check if bounds checks exist
objdump -d target/release/myapp | grep -A5 "call.*panic"

# Use MIRI to catch UB in tests
MIRIFLAGS="-Zmiri-disable-isolation" cargo +nightly miri test
```

**References:**

- [slice::get_unchecked](https://doc.rust-lang.org/std/primitive.slice.html#method.get_unchecked)
- [Unsafe Rust Guidelines](https://rust-lang.github.io/unsafe-code-guidelines/)
- [The Rustonomicon - Unchecked](https://doc.rust-lang.org/nomicon/unchecked-uninit.html)
