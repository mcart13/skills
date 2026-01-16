---
title: Use retain for In-Place Filtering
impact: HIGH
impactDescription: Zero allocation vs O(n) allocation, 2-5x faster for large collections
tags: iter, retain, filter, in-place, allocation, performance
---

## Use retain for In-Place Filtering

`Vec::retain()` filters a vector in-place, removing elements that don't match a predicate without allocating a new vector. The naive approach of building a new filtered Vec allocates O(n) memory and copies all retained elements. For large vectors, this difference is significant.

**Impact**: retain vs filter+collect:

- Allocation: 0 vs O(n)
- Memory: Reuses existing allocation
- Cache: Better locality (single buffer)
- Performance: 2-5x faster for large collections

**How retain works:**

```
Original Vec: [1, 2, 3, 4, 5, 6, 7, 8]
Predicate: keep if even

retain in place:
[1, 2, 3, 4, 5, 6, 7, 8]
 ↓  read position
 ↓  write position

[2, 2, 3, 4, 5, 6, 7, 8]  // 1 removed, 2 kept
    ↓  read
 ↓     write

[2, 4, 3, 4, 5, 6, 7, 8]  // 3 removed, 4 kept
       ↓  read
    ↓     write

... (continue)

[2, 4, 6, 8, ?, ?, ?, ?]  // Length truncated to 4
         ↑ new len

Zero allocation! Just shifts elements within existing buffer.

filter + collect:
[Allocate new Vec]
[Copy 2]
[Copy 4]
[Copy 6]
[Copy 8]
[Deallocate old Vec if dropped]

One allocation, N/2 copies
```

**Incorrect (allocate new Vec):**

```rust
// WRONG: Allocates new Vec
fn remove_odd(v: &mut Vec<i32>) {
    let filtered: Vec<i32> = v.iter()
        .filter(|x| **x % 2 == 0)
        .copied()
        .collect();
    *v = filtered;
}
// Allocates new Vec, then replaces old

// WRONG: Manual filtering with new Vec
fn keep_valid(items: &mut Vec<Item>) {
    let mut new_vec = Vec::new();
    for item in items.drain(..) {
        if item.is_valid() {
            new_vec.push(item);
        }
    }
    *items = new_vec;
}
// Allocates new Vec
```

**Correct (retain in-place):**

```rust
// CORRECT: Filter in place, no allocation
fn remove_odd(v: &mut Vec<i32>) {
    v.retain(|x| *x % 2 == 0);
}

// CORRECT: With mutable access during filter
fn keep_valid_and_update(items: &mut Vec<Item>) {
    items.retain_mut(|item| {
        if item.is_valid() {
            item.mark_checked();  // Can mutate!
            true
        } else {
            false
        }
    });
}
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};

fn bench_retain_vs_filter(c: &mut Criterion) {
    c.bench_function("filter_collect", |b| {
        b.iter(|| {
            let mut v: Vec<i32> = (0..100_000).collect();
            let filtered: Vec<i32> = v.iter()
                .filter(|x| **x % 2 == 0)
                .copied()
                .collect();
            black_box(filtered)
        })
    });

    c.bench_function("retain_in_place", |b| {
        b.iter(|| {
            let mut v: Vec<i32> = (0..100_000).collect();
            v.retain(|x| *x % 2 == 0);
            black_box(v)
        })
    });
}
// Typical results:
// filter_collect:  [180 µs 190 µs 200 µs]
// retain_in_place: [65 µs 70 µs 75 µs] (2.7x faster)
```

**retain variants:**

```rust
// Vec::retain - filter with predicate
let mut v = vec![1, 2, 3, 4, 5];
v.retain(|x| *x > 2);
// v = [3, 4, 5]

// Vec::retain_mut - filter with mutable access (Rust 1.61+)
let mut v = vec![1, 2, 3, 4, 5];
v.retain_mut(|x| {
    *x *= 2;  // Double each element
    *x > 5    // Keep if > 5
});
// v = [6, 8, 10]

// String::retain - filter characters
let mut s = String::from("Hello, World!");
s.retain(|c| c.is_ascii_alphabetic());
// s = "HelloWorld"

// HashSet::retain
use std::collections::HashSet;
let mut set: HashSet<i32> = (0..10).collect();
set.retain(|x| x % 2 == 0);
// set = {0, 2, 4, 6, 8}

// HashMap::retain
use std::collections::HashMap;
let mut map: HashMap<i32, i32> = (0..10).map(|x| (x, x * 2)).collect();
map.retain(|k, v| *k + *v > 10);
// Keeps entries where key + value > 10
```

**Common patterns:**

```rust
// Pattern 1: Remove by value
let mut v = vec![1, 2, 3, 2, 4, 2];
v.retain(|x| *x != 2);
// v = [1, 3, 4]

// Pattern 2: Remove by condition with index
let mut v = vec![10, 20, 30, 40, 50];
let mut i = 0;
v.retain(|_| {
    let keep = i % 2 == 0;  // Keep even indices
    i += 1;
    keep
});
// v = [10, 30, 50]

// Pattern 3: Remove duplicates (stable, O(n^2))
let mut v = vec![1, 2, 2, 3, 1, 4, 3];
let mut seen = Vec::new();
v.retain(|x| {
    if seen.contains(x) {
        false
    } else {
        seen.push(*x);
        true
    }
});
// v = [1, 2, 3, 4]

// Pattern 4: Remove duplicates (faster with HashSet)
use std::collections::HashSet;
let mut v = vec![1, 2, 2, 3, 1, 4, 3];
let mut seen = HashSet::new();
v.retain(|x| seen.insert(*x));
// v = [1, 2, 3, 4]
```

**When NOT to use retain:**

```rust
// 1. Need the removed elements
// retain discards removed elements
// Use drain_filter (nightly) or partition instead
let mut v = vec![1, 2, 3, 4, 5];
let (kept, removed): (Vec<_>, Vec<_>) = v.into_iter()
    .partition(|x| x % 2 == 0);

// 2. Need to produce different type
// retain keeps same type
let strings: Vec<String> = vec!["1", "2", "a", "3"];
let numbers: Vec<i32> = strings.iter()  // Can't retain into different type
    .filter_map(|s| s.parse().ok())
    .collect();

// 3. Working with slices (no retain method)
// Slices are borrowed, can't resize
fn filter_slice(slice: &[i32]) -> Vec<i32> {
    slice.iter().filter(|x| **x > 0).copied().collect()
}

// 4. When allocation doesn't matter (small data)
let small = vec![1, 2, 3];
let filtered: Vec<_> = small.into_iter().filter(|x| *x > 1).collect();
// For small vecs, filter().collect() is fine
```

**drain_filter (nightly):**

```rust
#![feature(drain_filter)]

let mut v = vec![1, 2, 3, 4, 5];

// drain_filter returns removed elements
let removed: Vec<i32> = v.drain_filter(|x| *x % 2 == 0).collect();
// removed = [2, 4]
// v = [1, 3, 5]

// Stable alternative using manual implementation
fn drain_filter_stable<T, F>(v: &mut Vec<T>, mut pred: F) -> Vec<T>
where
    F: FnMut(&T) -> bool,
{
    let mut removed = Vec::new();
    let mut i = 0;
    while i < v.len() {
        if pred(&v[i]) {
            removed.push(v.remove(i));  // O(n) per remove, not ideal
        } else {
            i += 1;
        }
    }
    removed
}
```

**Performance considerations:**

```rust
// retain is O(n) - single pass
v.retain(|x| condition(x));

// filter().collect() is also O(n) but allocates
let v2: Vec<_> = v.iter().filter(|x| condition(x)).collect();

// Multiple retain calls = multiple passes
v.retain(|x| cond1(x));  // O(n)
v.retain(|x| cond2(x));  // O(n)
v.retain(|x| cond3(x));  // O(n)
// Total: O(3n)

// Better: Combine predicates
v.retain(|x| cond1(x) && cond2(x) && cond3(x));  // O(n)
```

**Common mistakes:**

1. **filter().collect() when you already have Vec**: Use retain
2. **Multiple retain calls**: Combine into single predicate
3. **Forgetting retain_mut exists**: Use when you need mutation
4. **Using retain then wondering where elements went**: Use partition if you need removed elements

**Detecting opportunities:**

```bash
# Find filter().collect() patterns that could be retain
rg "\.filter\(.*\)\.collect\(\)" src/

# Clippy doesn't catch this directly, but you can look for:
# let v = v.iter().filter(...).collect();
```

**References:**

- [Vec::retain](https://doc.rust-lang.org/std/vec/struct.Vec.html#method.retain)
- [Vec::retain_mut](https://doc.rust-lang.org/std/vec/struct.Vec.html#method.retain_mut)
- [drain_filter tracking issue](https://github.com/rust-lang/rust/issues/43244)
