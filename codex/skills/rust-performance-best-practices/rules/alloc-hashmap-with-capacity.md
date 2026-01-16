---
title: Preallocate HashMap Capacity
impact: HIGH
impactDescription: Eliminates O(n) rehashing operations, 2-5x faster for known-size maps
tags: alloc, hashmap, capacity, rehashing, performance
---

## Preallocate HashMap Capacity

When you know (or can estimate) the number of entries in a HashMap, use `HashMap::with_capacity()` to allocate once up front. Without preallocation, HashMap must rehash and reallocate when the load factor exceeds ~87.5%. Rehashing is expensive: it requires hashing every key again and moving all entries to new buckets. For a 100K entry map, that's potentially 3-4 rehashes avoided.

**Impact**: Preallocation benefits:

- Allocations: O(log n) rehashes reduced to 0
- Performance: 2-5x faster for large map construction
- Memory: Predictable memory usage
- Latency: No surprise spikes during insertions

**How HashMap grows without preallocation:**

```
HashMap::new() then insert 10000 entries:

Capacity:    0 → 3 → 7 → 14 → 28 → 56 → 112 → 224 → ... → 14336
             ↑   ↑   ↑    ↑    ↑    ↑     ↑     ↑           ↑
          alloc alloc ... (each rehashes ALL existing entries)

For N insertions: O(N) total rehashing work
For 10K entries: ~40K hash operations total (entries × avg rehashes)

HashMap::with_capacity(10000) then insert 10000 entries:
Capacity: 11429 (adjusted for load factor)
          ↑
       1 allocation, 0 rehashes, exactly 10K hash operations
```

**Incorrect (repeated rehashing):**

```rust
// Multiple rehashes during construction
fn build_index(items: &[Item]) -> HashMap<String, Item> {
    let mut map = HashMap::new();  // Starts at 0 capacity
    for item in items {  // 10000 items
        map.insert(item.id.clone(), item.clone());
        // Rehash at: 3, 7, 14, 28, 56, 112, 224, 448, 896, 1792, 3584, 7168, 14336
    }
    map
}
```

**Correct (single allocation):**

```rust
fn build_index(items: &[Item]) -> HashMap<String, Item> {
    let mut map = HashMap::with_capacity(items.len());
    for item in items {
        map.insert(item.id.clone(), item.clone());
    }
    map
}
```

**Even better (use collect with size hint):**

```rust
fn build_index(items: &[Item]) -> HashMap<String, Item> {
    // collect() uses size_hint() from the iterator
    // Vec/slice iterators have exact size hints
    items.iter()
        .map(|item| (item.id.clone(), item.clone()))
        .collect()  // Automatically preallocates!
}
```

**Understanding load factor:**

```rust
// HashMap maintains load factor < 87.5% (7/8)
// This means with_capacity(100) actually allocates ~115 buckets

// Capacity vs actual entries:
let mut map = HashMap::with_capacity(100);
// Internal bucket count: ~115
// Will rehash if > 100 entries inserted (87.5% of 115)

// If you need exactly N entries with no rehash headroom:
let mut map = HashMap::with_capacity(n * 8 / 7 + 1);  // Precise sizing
```

**Benchmarking the difference:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};
use std::collections::HashMap;

fn bench_hashmap_construction(c: &mut Criterion) {
    let keys: Vec<String> = (0..10_000).map(|i| format!("key_{}", i)).collect();

    c.bench_function("no_capacity", |b| {
        b.iter(|| {
            let mut map = HashMap::new();
            for (i, key) in keys.iter().enumerate() {
                map.insert(black_box(key.clone()), black_box(i));
            }
            black_box(map)
        })
    });

    c.bench_function("with_capacity", |b| {
        b.iter(|| {
            let mut map = HashMap::with_capacity(keys.len());
            for (i, key) in keys.iter().enumerate() {
                map.insert(black_box(key.clone()), black_box(i));
            }
            black_box(map)
        })
    });
}
// Typical results:
// no_capacity:   [850 µs 920 µs 990 µs]
// with_capacity: [280 µs 310 µs 340 µs] (3x faster)
```

**When NOT to preallocate:**

```rust
// DON'T preallocate if size is truly unknown and varies wildly
let mut map: HashMap<K, V> = HashMap::with_capacity(1_000_000);
// If you usually only have 10 entries, you've wasted memory

// DON'T preallocate tiny maps (overhead isn't worth it)
let mut map = HashMap::with_capacity(5);  // Not worth it

// DON'T trust untrusted size hints (DoS vector)
let size = user_input.parse::<usize>().unwrap();
let map: HashMap<K, V> = HashMap::with_capacity(size);  // DoS vector!

// DO use a reasonable cap
let size = user_input.parse::<usize>().unwrap_or(0);
let capped = size.min(1_000_000);  // Max 1M entries
let mut map: HashMap<K, V> = HashMap::with_capacity(capped);
```

**HashSet follows the same rules:**

```rust
use std::collections::HashSet;

// Same patterns apply
let mut set = HashSet::with_capacity(items.len());
for item in items {
    set.insert(item);
}

// Or use collect
let set: HashSet<_> = items.into_iter().collect();  // Uses size_hint
```

**Reserve for existing maps:**

```rust
// reserve: Add capacity to existing map
let mut map = HashMap::new();
map.insert("a", 1);
map.reserve(1000);  // Now has capacity for 1000+ more entries

// Useful when you'll add a known batch
fn extend_map(map: &mut HashMap<String, Value>, new_items: &[Item]) {
    map.reserve(new_items.len());  // Avoid multiple rehashes during extend
    for item in new_items {
        map.insert(item.key.clone(), item.value.clone());
    }
}
```

**Shrinking overallocated maps:**

```rust
// If you overestimated significantly, shrink to fit
let mut map = HashMap::with_capacity(10000);
// ... only inserted 100 entries
map.shrink_to_fit();  // Reallocates to fit current load

// Or shrink to a specific minimum
map.shrink_to(500);  // Keep at least 500 capacity
```

**Alternative: IndexMap for insertion order:**

```rust
use indexmap::IndexMap;

// IndexMap preserves insertion order (HashMap doesn't)
// Also benefits from preallocation
let mut map = IndexMap::with_capacity(1000);
for (k, v) in items {
    map.insert(k, v);
}
// Iteration order matches insertion order
```

**Alternative: FxHashMap for speed:**

```rust
use rustc_hash::FxHashMap;

// FxHashMap uses a faster (non-cryptographic) hash function
// 2-3x faster for small keys, same preallocation benefits
let mut map: FxHashMap<u64, Value> = FxHashMap::with_capacity_and_hasher(
    items.len(),
    Default::default()
);

// Use for internal data structures where DoS resistance isn't needed
// DON'T use for user-controlled keys (vulnerable to hash flooding)
```

**BTreeMap: No preallocation needed:**

```rust
use std::collections::BTreeMap;

// BTreeMap allocates nodes as needed, no capacity method
// Use when you need sorted keys, not random access
let mut map = BTreeMap::new();
for (k, v) in items {
    map.insert(k, v);  // O(log n) per insert, but no rehashing
}
```

**Common patterns:**

```rust
// Pattern 1: Build from iterator pairs
let map: HashMap<_, _> = keys.iter()
    .zip(values.iter())
    .collect();  // Uses size_hint from Zip

// Pattern 2: Group by key
fn group_by_key<K, V>(items: Vec<(K, V)>) -> HashMap<K, Vec<V>>
where K: Eq + Hash
{
    let mut map: HashMap<K, Vec<V>> = HashMap::with_capacity(items.len() / 4);  // Estimate groups
    for (k, v) in items {
        map.entry(k).or_default().push(v);
    }
    map
}

// Pattern 3: Cache with known max size
struct LruCache<K, V> {
    map: HashMap<K, V>,
    max_size: usize,
}

impl<K: Eq + Hash, V> LruCache<K, V> {
    fn new(max_size: usize) -> Self {
        Self {
            map: HashMap::with_capacity(max_size),  // Never needs to rehash
            max_size,
        }
    }
}
```

**Common mistakes:**

1. **Ignoring collect() size hints**: Many iterators have exact size hints
2. **Rehashing during extend**: Call reserve() before bulk inserts
3. **Using HashMap for small N**: Consider Vec of tuples for N < 10
4. **Not shrinking after filtering**: shrink_to_fit() after removing many entries

**Profiling map allocations:**

```bash
# Use DHAT to see allocation patterns
cargo run --release --features dhat-heap
# Check dhat-heap.json for HashMap growth patterns

# Or add instrumentation
let before = map.capacity();
map.insert(key, value);
let after = map.capacity();
if after > before {
    println!("Rehash at {} entries, new capacity {}", map.len(), after);
}
```

**References:**

- [HashMap::with_capacity](https://doc.rust-lang.org/std/collections/struct.HashMap.html#method.with_capacity)
- [hashbrown internals](https://github.com/rust-lang/hashbrown) (HashMap implementation)
- [The Rust Performance Book](https://nnethercote.github.io/perf-book/hashing.html)
