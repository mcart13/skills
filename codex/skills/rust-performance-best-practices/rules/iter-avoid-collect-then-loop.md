---
title: Avoid collect Then Loop
impact: HIGH
impactDescription: Eliminates intermediate allocation, 2-5x faster for large datasets
tags: iter, collect, allocation, streaming, performance
---

## Avoid collect Then Loop

Calling `.collect()` materializes an entire iterator into a Vec, allocating memory and copying all elements. If you then loop over that Vec, you've done unnecessary work. Iterator chains are lazy - they don't allocate until forced. Processing data in a streaming fashion eliminates the intermediate allocation and often enables better cache usage.

**Impact**: Avoiding collect-then-loop:

- Memory: Eliminates O(n) intermediate allocation
- Performance: 2-5x faster for large datasets
- Cache: Better locality (process as you go, not two passes)
- Peak memory: Reduced by size of intermediate Vec

**What happens with collect-then-loop:**

```
items.iter().map(process).collect::<Vec<_>>()
     ↓
[Allocate Vec capacity]
[Process item 0 → store in Vec]
[Process item 1 → store in Vec]
[Process item 2 → store in Vec]
... (N items)
[Vec complete]

for item in vec { sink(item); }
     ↓
[Load item 0 from Vec → call sink]
[Load item 1 from Vec → call sink]
... (N items, second pass)

Total: 2N operations + O(N) allocation

Direct iterator:
for item in items.iter().map(process) { sink(item); }
     ↓
[Process item 0 → sink immediately]
[Process item 1 → sink immediately]
... (N items, single pass)

Total: N operations, 0 allocations
```

**Incorrect (collect then loop):**

```rust
// WRONG: Collects entire iterator into Vec, then loops again
fn process_data(items: &[Item]) {
    let processed: Vec<Output> = items.iter().map(|i| process(i)).collect();
    for output in processed {
        sink(output);
    }
}
// Cost: O(N) allocation + 2N operations

// WRONG: Multiple unnecessary collections
fn complex_pipeline(data: &[i32]) -> i32 {
    let step1: Vec<i32> = data.iter().map(|x| x * 2).collect();
    let step2: Vec<i32> = step1.iter().map(|x| x + 1).collect();
    let step3: Vec<i32> = step2.iter().filter(|x| **x > 10).collect();
    step3.iter().sum()
}
// Cost: 3 allocations, 4 passes over data
```

**Correct (direct iteration):**

```rust
// CORRECT: Process and consume in single pass
fn process_data(items: &[Item]) {
    for output in items.iter().map(|i| process(i)) {
        sink(output);
    }
}
// Cost: 0 allocations, N operations

// CORRECT: Chain everything lazily
fn complex_pipeline(data: &[i32]) -> i32 {
    data.iter()
        .map(|x| x * 2)
        .map(|x| x + 1)
        .filter(|x| *x > 10)
        .sum()
}
// Cost: 0 intermediate allocations, single pass
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};

fn bench_collect_vs_direct(c: &mut Criterion) {
    let data: Vec<i32> = (0..100_000).collect();

    c.bench_function("collect_then_loop", |b| {
        b.iter(|| {
            let processed: Vec<i32> = black_box(&data)
                .iter()
                .map(|x| x * 2)
                .collect();
            let mut sum = 0;
            for x in processed {
                sum += x;
            }
            black_box(sum)
        })
    });

    c.bench_function("direct_iteration", |b| {
        b.iter(|| {
            let sum: i32 = black_box(&data)
                .iter()
                .map(|x| x * 2)
                .sum();
            black_box(sum)
        })
    });
}
// Typical results:
// collect_then_loop: [180 µs 190 µs 200 µs]
// direct_iteration:  [45 µs 48 µs 51 µs] (4x faster)
```

**When collect IS necessary:**

```rust
// 1. Need to iterate multiple times
let data: Vec<_> = expensive_iterator().collect();
let sum: i32 = data.iter().sum();
let max: i32 = data.iter().max().unwrap_or(&0);
// Can't iterate expensive_iterator twice without re-computing

// 2. Need random access
let data: Vec<_> = items.iter().map(process).collect();
let middle = &data[data.len() / 2];
// Iterators don't support indexing

// 3. Need to sort or shuffle
let mut data: Vec<_> = items.iter().map(process).collect();
data.sort();
// Can't sort a lazy iterator

// 4. Returning owned data
fn get_processed(items: &[Item]) -> Vec<Output> {
    items.iter().map(process).collect()
    // Caller needs owned Vec
}

// 5. Building data structure
let map: HashMap<_, _> = items.iter()
    .map(|i| (i.id, i.value))
    .collect();
```

**Alternatives to collect-then-loop:**

```rust
// Instead of collect + loop for side effects:
// WRONG
let results: Vec<_> = items.iter().map(process).collect();
for r in results { log(r); }

// CORRECT: for_each
items.iter().map(process).for_each(|r| log(r));

// CORRECT: for loop on iterator
for r in items.iter().map(process) {
    log(r);
}

// Instead of collect + fold:
// WRONG
let v: Vec<_> = items.iter().map(process).collect();
let total: i32 = v.iter().sum();

// CORRECT: Chain the operations
let total: i32 = items.iter().map(process).sum();

// Instead of collect + find:
// WRONG
let v: Vec<_> = items.iter().map(process).collect();
let found = v.iter().find(|x| condition(x));

// CORRECT: Chain find
let found = items.iter().map(process).find(|x| condition(x));
```

**Iterator adapters that DON'T allocate:**

```rust
// All of these are lazy (no allocation until consumed):
iterator.map(|x| ...)      // Transform each element
iterator.filter(|x| ...)   // Filter elements
iterator.filter_map(|x| ...)  // Filter + map in one
iterator.take(n)           // First n elements
iterator.skip(n)           // Skip first n
iterator.take_while(|x| ...)  // Take while condition
iterator.skip_while(|x| ...)  // Skip while condition
iterator.flat_map(|x| ...)    // Flatten nested iterators
iterator.chain(other)      // Concatenate iterators
iterator.zip(other)        // Pair elements
iterator.enumerate()       // Add indices
iterator.inspect(|x| ...)  // Debug/log without consuming
iterator.cloned()          // Clone references
iterator.copied()          // Copy references (for Copy types)
```

**Iterator consumers (force evaluation):**

```rust
// These consume the iterator (may allocate):
iterator.collect::<Vec<_>>()  // Allocates Vec
iterator.collect::<HashMap<_, _>>()  // Allocates HashMap

// These consume but don't allocate containers:
iterator.sum::<i32>()      // Reduce to sum
iterator.product::<i32>()  // Reduce to product
iterator.fold(init, f)     // General reduction
iterator.reduce(f)         // Reduce without init
iterator.count()           // Count elements
iterator.any(f)            // Check if any match
iterator.all(f)            // Check if all match
iterator.find(f)           // Find first matching
iterator.position(f)       // Find index of match
iterator.max() / .min()    // Find extreme
iterator.for_each(f)       // Apply function to each
```

**Common patterns to refactor:**

```rust
// Pattern 1: Transform + count
// WRONG
let transformed: Vec<_> = items.iter().map(|x| x * 2).collect();
let count = transformed.len();
// CORRECT
let count = items.iter().map(|x| x * 2).count();

// Pattern 2: Filter + process
// WRONG
let filtered: Vec<_> = items.iter().filter(|x| x.is_valid()).collect();
for item in filtered { process(item); }
// CORRECT
items.iter().filter(|x| x.is_valid()).for_each(|item| process(item));

// Pattern 3: Debug print intermediate
// WRONG
let step1: Vec<_> = items.iter().map(transform).collect();
println!("After transform: {:?}", step1);
let step2: Vec<_> = step1.iter().filter(valid).collect();
// CORRECT (if you need debugging)
let result: Vec<_> = items.iter()
    .map(transform)
    .inspect(|x| println!("After transform: {:?}", x))
    .filter(valid)
    .collect();
```

**When NOT to avoid collect:**

```rust
// 1. Small data where allocation cost is negligible
let small: Vec<_> = (0..10).collect();  // 40 bytes, who cares

// 2. When you need the Vec for API compatibility
fn external_api(v: Vec<i32>);  // Can't change this
external_api(items.iter().map(|x| *x).collect());  // Necessary

// 3. When lazy evaluation causes issues (borrowing)
let data = get_data();
let iter = data.iter().map(|x| x.value);
drop(data);  // Error! iter still borrows data
// Solution: collect to own the data
let owned: Vec<_> = get_data().iter().map(|x| x.value).collect();
```

**Common mistakes:**

1. **Collect then immediately iterate**: Just iterate directly
2. **Multiple collects in chain**: Chain lazily, collect once at end
3. **Collect then sum/count**: Use the consuming iterator methods
4. **Collect for debugging**: Use inspect() instead

**Detecting unnecessary collect:**

```bash
# Find collect followed by iteration
rg "\.collect\(\);\s*\n\s*for " src/

# Clippy can catch some patterns
cargo clippy -- -W clippy::needless_collect
```

**References:**

- [Rust Book - Iterators](https://doc.rust-lang.org/book/ch13-02-iterators.html)
- [Iterator trait docs](https://doc.rust-lang.org/std/iter/trait.Iterator.html)
- [Clippy needless_collect](https://rust-lang.github.io/rust-clippy/master/index.html#needless_collect)
