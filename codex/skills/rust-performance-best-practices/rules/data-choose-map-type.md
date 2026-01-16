---
title: Choose Map Type by Access Pattern
impact: HIGH
impactDescription: Right map type can be 2-10x faster depending on workload
tags: data, hashmap, btreemap, map, performance, lookup
---

## Choose Map Type by Access Pattern

Rust provides HashMap, BTreeMap, and alternatives like IndexMap. Each has different performance characteristics. HashMap offers O(1) average lookup but unordered iteration. BTreeMap offers O(log n) lookup but sorted iteration. Choosing wrong can cost 2-10x performance or force expensive post-processing.

**Impact**: Map type selection:

- HashMap: O(1) avg lookup, O(n) iteration, unordered
- BTreeMap: O(log n) lookup, O(n) iteration, sorted
- IndexMap: O(1) lookup, O(n) iteration, insertion-ordered
- Wrong choice: 2-10x slower, or expensive sorting operations

**Operation complexity comparison:**

```
                    HashMap     BTreeMap    IndexMap
get                 O(1)*       O(log n)    O(1)*
insert              O(1)*       O(log n)    O(1)*
remove              O(1)*       O(log n)    O(n)
iterate (sorted)    O(n log n)† O(n)        O(n log n)†
iterate (insertion) N/A         N/A         O(n)
range               N/A         O(log n)    N/A
min/max             O(n)        O(log n)    O(n)

* amortized
† requires collecting and sorting keys first
```

**Incorrect (wrong map for access pattern):**

```rust
// WRONG: Using HashMap when you always need sorted iteration
fn generate_report(data: HashMap<String, i32>) {
    let mut keys: Vec<_> = data.keys().collect();  // Collect keys
    keys.sort();  // Sort keys O(n log n)
    for key in keys {
        println!("{}: {}", key, data[key]);  // Lookup each key
    }
}
// Every report generation: O(n log n) sort + O(n) lookups

// WRONG: Using BTreeMap when you only do point lookups
fn lookup_heavy(map: &BTreeMap<u64, Data>) {
    for id in ids {
        let value = map.get(&id);  // O(log n) each
    }
}
// For 1M lookups on 100K map: 1M × log(100K) = 17M comparisons
// HashMap: 1M × O(1) = ~1M operations
```

**Correct (match map to access pattern):**

```rust
use std::collections::{HashMap, BTreeMap};

// CORRECT: BTreeMap for sorted iteration
fn generate_report(data: BTreeMap<String, i32>) {
    for (key, value) in &data {  // Already sorted!
        println!("{}: {}", key, value);
    }
}
// O(n) iteration, no sorting needed

// CORRECT: HashMap for lookup-heavy workloads
fn lookup_heavy(map: &HashMap<u64, Data>) {
    for id in ids {
        let value = map.get(&id);  // O(1) each
    }
}
// 1M lookups = ~1M operations
```

**Decision tree for map selection:**

```
Need sorted iteration? ──────────→ Yes ──→ BTreeMap
    │
    ↓ No
Need insertion order? ───────────→ Yes ──→ IndexMap
    │
    ↓ No
Need range queries? ─────────────→ Yes ──→ BTreeMap
    │
    ↓ No
Need min/max efficiently? ───────→ Yes ──→ BTreeMap
    │
    ↓ No
Lookup-heavy? ───────────────────→ Yes ──→ HashMap (default)
    │
    ↓ No
Small map (<50 entries)? ────────→ Yes ──→ Vec<(K,V)> or array
    │
    ↓ No
──→ HashMap (default)
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};
use std::collections::{HashMap, BTreeMap};
use indexmap::IndexMap;

fn bench_maps(c: &mut Criterion) {
    let n = 10_000;
    let keys: Vec<u64> = (0..n).collect();

    c.bench_function("hashmap_lookup", |b| {
        let map: HashMap<u64, u64> = keys.iter().map(|&k| (k, k * 2)).collect();
        b.iter(|| {
            let mut sum = 0u64;
            for &k in &keys {
                sum += map.get(&k).unwrap_or(&0);
            }
            black_box(sum)
        })
    });

    c.bench_function("btreemap_lookup", |b| {
        let map: BTreeMap<u64, u64> = keys.iter().map(|&k| (k, k * 2)).collect();
        b.iter(|| {
            let mut sum = 0u64;
            for &k in &keys {
                sum += map.get(&k).unwrap_or(&0);
            }
            black_box(sum)
        })
    });

    c.bench_function("hashmap_sorted_iter", |b| {
        let map: HashMap<u64, u64> = keys.iter().map(|&k| (k, k * 2)).collect();
        b.iter(|| {
            let mut sorted: Vec<_> = map.iter().collect();
            sorted.sort_by_key(|&(k, _)| k);
            black_box(sorted)
        })
    });

    c.bench_function("btreemap_sorted_iter", |b| {
        let map: BTreeMap<u64, u64> = keys.iter().map(|&k| (k, k * 2)).collect();
        b.iter(|| {
            let sorted: Vec<_> = map.iter().collect();  // Already sorted
            black_box(sorted)
        })
    });
}
// Typical results (n=10000):
// hashmap_lookup:      [95 µs 100 µs 105 µs]
// btreemap_lookup:     [280 µs 295 µs 310 µs] (3x slower)
// hashmap_sorted_iter: [450 µs 480 µs 510 µs]
// btreemap_sorted_iter: [85 µs 90 µs 95 µs] (5x faster for sorted)
```

**HashMap variants:**

```rust
// Standard HashMap: SipHash (DoS-resistant, slower)
use std::collections::HashMap;
let map: HashMap<String, i32> = HashMap::new();

// FxHashMap: faster hash for internal data (no DoS protection)
use rustc_hash::FxHashMap;
let map: FxHashMap<u64, i32> = FxHashMap::default();
// 2-3x faster for small keys, but vulnerable to hash flooding
// Use ONLY for internal/trusted data

// AHashMap: fast AND DoS-resistant (good default)
use ahash::AHashMap;
let map: AHashMap<String, i32> = AHashMap::new();
// Slightly faster than std HashMap, still secure
```

**BTreeMap specific features:**

```rust
use std::collections::BTreeMap;

let mut map: BTreeMap<i32, String> = BTreeMap::new();
map.insert(1, "a".into());
map.insert(5, "e".into());
map.insert(3, "c".into());

// Range queries (unique to BTreeMap)
for (k, v) in map.range(2..=4) {
    println!("{}: {}", k, v);  // Only prints 3: c
}

// First/last entry
let first = map.first_key_value();  // Some((1, "a"))
let last = map.last_key_value();    // Some((5, "e"))

// Pop first/last
let first = map.pop_first();        // Remove and return first

// Split at key
let mut higher = map.split_off(&3); // map: [1,2], higher: [3,4,5]
```

**IndexMap for insertion order:**

```rust
use indexmap::IndexMap;

let mut map = IndexMap::new();
map.insert("first", 1);
map.insert("second", 2);
map.insert("third", 3);

// Iteration preserves insertion order
for (k, v) in &map {
    println!("{}: {}", k, v);
}
// Output: first, second, third (guaranteed order)

// Index access
let (k, v) = map.get_index(0).unwrap();  // ("first", 1)

// Shift vs swap removal
map.shift_remove("second");  // Preserves order, O(n)
map.swap_remove("second");   // Fast O(1), changes order
```

**When to use Vec<(K, V)> instead:**

```rust
// For very small maps (<20-50 entries), linear search beats hashing

fn lookup_small(items: &[(String, i32)], key: &str) -> Option<i32> {
    items.iter()
        .find(|(k, _)| k == key)
        .map(|(_, v)| *v)
}

// Benefits:
// - No hashing overhead
// - Better cache locality
// - Simpler code
// - Known iteration order

// Break-even point depends on key type:
// - Integer keys: ~10-20 entries
// - String keys: ~30-50 entries
// Above that, HashMap wins
```

**Common patterns:**

```rust
// Pattern 1: Build HashMap, occasionally iterate sorted
let mut map: HashMap<String, Data> = build_data();
// ... many lookups
let sorted: BTreeMap<_, _> = map.into_iter().collect();  // When needed

// Pattern 2: Config with ordered keys
use indexmap::IndexMap;
let config: IndexMap<String, Value> = load_config();
// Iteration shows config in file order

// Pattern 3: Counting with deterministic output
use indexmap::IndexMap;
let mut counts: IndexMap<String, usize> = IndexMap::new();
for word in words {
    *counts.entry(word).or_default() += 1;
}
// Output order matches first occurrence order
```

**Common mistakes:**

1. **Using BTreeMap by default**: HashMap is usually faster
2. **Sorting HashMap keys repeatedly**: Use BTreeMap
3. **Ignoring IndexMap**: Great for configs and deterministic output
4. **Not considering FxHashMap**: For internal data structures

**Profiling map operations:**

```bash
# Count HashMap vs BTreeMap operations in hot paths
perf record -g ./target/release/my_binary
perf report  # Look for hash/btree in call graph

# Measure lookup latency
cargo bench -- map_lookup

# Check hash distribution
# (poor distribution = many collisions = slow HashMap)
```

**References:**

- [std::collections performance](https://doc.rust-lang.org/std/collections/index.html#performance)
- [HashMap documentation](https://doc.rust-lang.org/std/collections/struct.HashMap.html)
- [BTreeMap documentation](https://doc.rust-lang.org/std/collections/struct.BTreeMap.html)
- [indexmap crate](https://docs.rs/indexmap)
