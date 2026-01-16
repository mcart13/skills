---
title: Use Lazy Iterator Chains
impact: HIGH
impactDescription: Single-pass processing, zero intermediate allocations, 2-10x faster
tags: iter, lazy, chain, streaming, performance
---

## Use Lazy Iterator Chains

Rust iterators are lazy - adapter methods like `map`, `filter`, and `take` don't execute until a consumer is called. This enables powerful optimizations: the compiler can fuse operations into a single loop, eliminate bounds checks, and avoid intermediate allocations. Breaking a chain with `.collect()` defeats these optimizations.

**Impact**: Lazy iterator chains:

- Allocations: Zero intermediate allocations
- Passes: Single pass over data (fused operations)
- CPU: Better instruction cache usage
- Vectorization: LLVM can auto-vectorize fused loops

**How lazy evaluation works:**

```
Eager (multiple passes):
data.iter().map(f).collect()  → [Vec of mapped]
     .filter(g).collect()     → [Vec of filtered]
     .map(h).collect()        → [Vec of final]

3 allocations, 3 passes over data

Lazy (single pass):
data.iter().map(f).filter(g).map(h).collect()
     ↓
[For each element: f(x) → if g(result) → h(result) → store]

1 allocation, 1 pass (fused into single loop)
```

**Incorrect (breaking chains with collect):**

```rust
// WRONG: Multiple intermediate allocations
fn process_pipeline(data: &[i32]) -> Vec<i32> {
    let step1: Vec<i32> = data.iter()
        .map(|x| x * 2)
        .collect();  // ALLOCATION #1

    let step2: Vec<i32> = step1.iter()
        .filter(|x| **x > 10)
        .collect();  // ALLOCATION #2

    let step3: Vec<i32> = step2.iter()
        .map(|x| x + 1)
        .collect();  // ALLOCATION #3

    step3
}
// 3 allocations, 3 passes

// WRONG: Collect in middle of chain
fn find_first_valid(items: &[Item]) -> Option<&Item> {
    let valid: Vec<_> = items.iter()
        .filter(|i| i.is_valid())
        .collect();  // Unnecessary!
    valid.first()
}
```

**Correct (lazy chains):**

```rust
// CORRECT: Single fused chain
fn process_pipeline(data: &[i32]) -> Vec<i32> {
    data.iter()
        .map(|x| x * 2)
        .filter(|x| *x > 10)
        .map(|x| x + 1)
        .collect()  // Only allocation, at the end
}
// 1 allocation, 1 pass

// CORRECT: Keep it lazy until you need the result
fn find_first_valid(items: &[Item]) -> Option<&Item> {
    items.iter()
        .filter(|i| i.is_valid())
        .next()  // Or .find(|i| i.is_valid())
}
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};

fn bench_lazy_chains(c: &mut Criterion) {
    let data: Vec<i32> = (0..100_000).collect();

    c.bench_function("eager_multiple_collects", |b| {
        b.iter(|| {
            let data = black_box(&data);
            let s1: Vec<i32> = data.iter().map(|x| x * 2).collect();
            let s2: Vec<i32> = s1.iter().filter(|x| **x > 50000).collect();
            let s3: Vec<i32> = s2.iter().map(|x| x + 1).collect();
            black_box(s3)
        })
    });

    c.bench_function("lazy_single_chain", |b| {
        b.iter(|| {
            let data = black_box(&data);
            let result: Vec<i32> = data.iter()
                .map(|x| x * 2)
                .filter(|x| *x > 50000)
                .map(|x| x + 1)
                .collect();
            black_box(result)
        })
    });
}
// Typical results:
// eager_multiple_collects: [2.8 ms 2.9 ms 3.0 ms]
// lazy_single_chain:       [420 µs 440 µs 460 µs] (6-7x faster)
```

**Iterator fusion in practice:**

```rust
// These are all fused into a single loop:
let result: i32 = data.iter()
    .map(|x| x * 2)
    .filter(|x| *x > 10)
    .take(100)
    .sum();

// Compiler generates roughly:
// let mut sum = 0;
// let mut count = 0;
// for x in data {
//     let mapped = x * 2;
//     if mapped > 10 {
//         sum += mapped;
//         count += 1;
//         if count >= 100 { break; }
//     }
// }
```

**Short-circuiting iterators:**

```rust
// These stop early - no need to process entire collection:

// any: Stop at first true
data.iter().any(|x| expensive_check(x))

// all: Stop at first false
data.iter().all(|x| expensive_check(x))

// find: Stop at first match
data.iter().find(|x| condition(x))

// position: Stop at first match
data.iter().position(|x| condition(x))

// take_while: Stop when condition fails
data.iter().take_while(|x| condition(x))

// Combination: Find first valid, transformed
data.iter()
    .filter(|x| x.is_valid())
    .map(|x| transform(x))
    .find(|x| x.is_good())
```

**Common lazy patterns:**

```rust
// Pattern 1: filter_map (combined filter + map)
// WRONG: Separate filter and map
let results: Vec<_> = items.iter()
    .filter(|x| x.is_some())
    .map(|x| x.unwrap())
    .collect();

// CORRECT: filter_map handles Option/Result
let results: Vec<_> = items.iter()
    .filter_map(|x| x.as_ref())
    .collect();

// Pattern 2: flat_map for nested iteration
// WRONG: Collect inner, then flatten
let all_items: Vec<_> = containers.iter()
    .map(|c| c.items().collect::<Vec<_>>())
    .flatten()
    .collect();

// CORRECT: flat_map is lazy
let all_items: Vec<_> = containers.iter()
    .flat_map(|c| c.items())
    .collect();

// Pattern 3: Chained operations with early termination
// WRONG: Collect all, then find
let processed: Vec<_> = data.iter().map(expensive).collect();
let found = processed.iter().find(|x| condition(x));

// CORRECT: Lazy, stops at first match
let found = data.iter().map(expensive).find(|x| condition(x));
// expensive() only called until match found
```

**When to break the chain:**

```rust
// 1. Need to reuse intermediate result
let intermediate: Vec<_> = data.iter()
    .map(expensive_computation)
    .collect();

let sum: i32 = intermediate.iter().sum();
let max: i32 = *intermediate.iter().max().unwrap();
// Two uses justify the collect

// 2. Need to sort or shuffle
let mut sorted: Vec<_> = data.iter().map(transform).collect();
sorted.sort();
// Can't sort a lazy iterator

// 3. Borrowing issues
let data = get_data();
let lazy = data.iter().map(|x| &x.field);
drop(data);  // Error! lazy still borrows data
// Must collect before dropping source
```

**Performance-aware patterns:**

```rust
// Pattern 1: Partition into two collections
// WRONG: Two passes
let (evens, odds): (Vec<_>, Vec<_>) = (
    data.iter().filter(|x| *x % 2 == 0).collect(),
    data.iter().filter(|x| *x % 2 != 0).collect(),
);

// CORRECT: Single pass partition
let (evens, odds): (Vec<_>, Vec<_>) = data.iter()
    .partition(|x| *x % 2 == 0);

// Pattern 2: Count + collect in one pass
// WRONG: Two iterations
let v: Vec<_> = data.iter().filter(f).collect();
let count = v.len();

// CORRECT: fold with both
let (v, count) = data.iter()
    .filter(f)
    .fold((Vec::new(), 0), |(mut v, count), x| {
        v.push(x);
        (v, count + 1)
    });

// Or use separate variables with inspect
let mut count = 0;
let v: Vec<_> = data.iter()
    .filter(f)
    .inspect(|_| count += 1)
    .collect();
```

**Debugging lazy iterators:**

```rust
// Use inspect() to debug without breaking laziness
let result: Vec<_> = data.iter()
    .map(|x| x * 2)
    .inspect(|x| println!("After map: {}", x))
    .filter(|x| *x > 10)
    .inspect(|x| println!("After filter: {}", x))
    .collect();

// inspect() sees each element as it flows through
// Doesn't allocate intermediate collections
```

**Common mistakes:**

1. **Collecting between adapters**: Chain lazily, collect once
2. **Multiple passes for different aggregations**: Use fold or partition
3. **Collect then find/any/all**: Keep it lazy, short-circuits
4. **Breaking chain for debugging**: Use inspect() instead

**Detecting broken chains:**

```bash
# Find patterns like .collect(); followed by .iter()
rg "\.collect\(\);\s*\n\s*let.*=.*\.iter\(\)" src/

# Clippy can catch some patterns
cargo clippy -- -W clippy::needless_collect
```

**References:**

- [Rust Book - Processing a Series](https://doc.rust-lang.org/book/ch13-02-iterators.html)
- [Iterator adaptors](https://doc.rust-lang.org/std/iter/trait.Iterator.html#provided-methods)
- [Zero-cost abstractions](https://blog.rust-lang.org/2015/05/11/traits.html)
