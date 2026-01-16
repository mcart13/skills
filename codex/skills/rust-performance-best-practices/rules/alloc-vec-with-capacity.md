---
title: Preallocate Vec Capacity
impact: HIGH
impactDescription: Eliminates O(log n) reallocations, 2-5x faster for known-size collections
tags: alloc, vec, capacity, reallocation, performance
---

## Preallocate Vec Capacity

When you know (or can estimate) the final size of a Vec, use `Vec::with_capacity()` to allocate once up front. Without preallocation, Vec doubles its capacity each time it fills up, causing O(log n) reallocations and copies. For a 1M element Vec, that's ~20 reallocations avoided.

**Impact**: Preallocation benefits:

- Allocations: O(log n) reallocations reduced to 1
- Performance: 2-5x faster for large collections
- Memory: No overallocation from capacity doubling
- Predictability: Deterministic allocation, no surprise latency spikes

**How Vec grows without preallocation:**

```
Vec::new() then push 1000 elements:

Capacity:  0 → 4 → 8 → 16 → 32 → 64 → 128 → 256 → 512 → 1024
           ↑   ↑   ↑    ↑    ↑    ↑     ↑     ↑     ↑     ↑
        alloc alloc ... (10 allocations, 9 copies of growing data)

Vec::with_capacity(1000) then push 1000 elements:
Capacity: 1000
          ↑
       1 allocation, 0 copies
```

**Incorrect (repeated reallocations):**

```rust
// Creates ~20 allocations for 1M elements
let mut results = Vec::new();
for item in large_iterator {  // 1M items
    results.push(process(item));
}
```

**Correct (single allocation):**

```rust
// Creates exactly 1 allocation
let mut results = Vec::with_capacity(large_iterator.len());
for item in large_iterator {
    results.push(process(item));
}
```

**Even better (use collect with size hint):**

```rust
// Iterator's size_hint() enables automatic preallocation
let results: Vec<_> = large_iterator.map(process).collect();
// If iterator implements ExactSizeIterator, collect() preallocates!
```

**When you can't know exact size:**

```rust
// Estimate is better than nothing
let mut results = Vec::with_capacity(1000);  // Good enough estimate
for item in items {
    if predicate(item) {
        results.push(item);  // May grow, but starts from 1000
    }
}

// Or reserve after initial analysis
let mut results = Vec::new();
results.reserve(estimated_size);  // Like with_capacity but after creation
```

**The reallocation cost:**

```rust
// What happens during reallocation:
// 1. Allocate new buffer (2x size)
// 2. Copy all existing elements to new buffer
// 3. Deallocate old buffer
// 4. Update Vec's pointer and capacity

// For 1GB of data, the final reallocation alone copies 512MB!
// Plus: allocator calls have overhead, memory fragmentation
```

**Benchmarking the difference:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};

fn bench_vec_growth(c: &mut Criterion) {
    let n = 100_000;

    c.bench_function("no_capacity", |b| {
        b.iter(|| {
            let mut v = Vec::new();
            for i in 0..n {
                v.push(black_box(i));
            }
            v
        })
    });

    c.bench_function("with_capacity", |b| {
        b.iter(|| {
            let mut v = Vec::with_capacity(n);
            for i in 0..n {
                v.push(black_box(i));
            }
            v
        })
    });
}
// Typical results:
// no_capacity:   [1.8 ms 1.9 ms 2.0 ms]
// with_capacity: [0.4 ms 0.5 ms 0.5 ms] (3-4x faster)
```

**When NOT to preallocate:**

```rust
// DON'T preallocate if size is truly unknown and varies wildly
let mut v = Vec::with_capacity(1_000_000);
// If you usually only push 10 items, you've wasted memory

// DON'T preallocate tiny Vecs (overhead isn't worth it)
let mut v = Vec::with_capacity(4);  // Default growth handles this fine

// DON'T trust untrusted size hints (DoS vector)
let size = user_input.parse::<usize>().unwrap();
let v = Vec::with_capacity(size);  // User could request 1TB allocation!
```

**Safe size estimation:**

```rust
// Cap allocations at a reasonable maximum
let requested = user_input.parse::<usize>().unwrap_or(0);
let capped = requested.min(10_000_000);  // Max 10M elements
let mut v = Vec::with_capacity(capped);
```

**Variants for different scenarios:**

```rust
// Pre-size but don't initialize
let mut v = Vec::with_capacity(1000);
// Length: 0, Capacity: 1000

// Pre-size AND initialize (when you'll index, not push)
let mut v = vec![0; 1000];
// Length: 1000, Capacity: 1000

// Reserve additional capacity on existing Vec
let mut v = vec![1, 2, 3];
v.reserve(1000);  // Now has capacity for at least 1003

// Reserve exactly (no extra slack)
v.reserve_exact(1000);  // Capacity will be exactly len() + 1000
```

**Shrinking overallocated Vecs:**

```rust
// If you overestimated, shrink to fit
let mut v = Vec::with_capacity(10000);
// ... only pushed 100 elements
v.shrink_to_fit();  // Reallocates to capacity = len

// Or shrink to a minimum
v.shrink_to(200);  // Capacity at least 200
```

**Common mistakes:**

1. **Ignoring size hints**: Many iterators know their size
2. **Overallocating then forgetting**: Shrink if you guessed too high
3. **Preallocating tiny Vecs**: Not worth it under ~16 elements
4. **Trusting user-provided sizes**: Always cap at reasonable maximum

**The collect() trick:**

```rust
// collect() uses size_hint() from the iterator
// These iterators have perfect size hints:
vec.iter()           // ExactSizeIterator
array.iter()         // ExactSizeIterator
(0..n)              // ExactSizeIterator
hashmap.iter()       // ExactSizeIterator

// These don't have useful size hints:
iter.filter(...)     // Unknown how many will pass
iter.flat_map(...)   // Unknown expansion factor
stdin.lines()        // Unknown total lines
```

**References:**

- [Vec::with_capacity](https://doc.rust-lang.org/std/vec/struct.Vec.html#method.with_capacity)
- [The Rust Performance Book - Data Structures](https://nnethercote.github.io/perf-book/data-structures.html)
