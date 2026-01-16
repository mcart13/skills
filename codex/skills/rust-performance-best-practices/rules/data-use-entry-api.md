---
title: Use HashMap Entry API
impact: HIGH
impactDescription: Single lookup instead of two, 30-50% faster for insert-or-update patterns
tags: data, hashmap, entry, api, lookup, performance
---

## Use HashMap Entry API

The Entry API provides get-or-insert operations with a single lookup. The naive pattern of `contains_key()` + `get_mut()`/`insert()` performs two lookups - one to check existence, another to access/insert. This doubles hash computation and bucket traversal overhead. The Entry API does both in one operation.

**Impact**: Entry API benefits:

- Lookups: 2 reduced to 1 (50% reduction)
- Hash computations: 2 reduced to 1
- Performance: 30-50% faster for insert-or-update patterns
- Code clarity: More idiomatic and expressive

**What happens without Entry API:**

```rust
// Double lookup pattern:
if map.contains_key(&key) {     // Lookup #1: hash key, find bucket
    *map.get_mut(&key).unwrap() += 1;  // Lookup #2: hash key again, find bucket again
} else {
    map.insert(key, 1);         // Lookup #3 (if inserting): hash key, find bucket
}

// Cost breakdown for existing key:
// 1. Hash computation: ~10-30ns
// 2. Bucket lookup: ~5-20ns
// Total: 2 × (hash + lookup) = 2 × ~30ns = ~60ns

// With Entry API:
*map.entry(key).or_insert(0) += 1;

// Cost: 1 × (hash + lookup + small overhead) = ~35ns
// Speedup: ~40% faster
```

**Incorrect (double lookup):**

```rust
use std::collections::HashMap;

// WRONG: Check then insert/update
fn count_words_bad(text: &str) -> HashMap<String, usize> {
    let mut counts = HashMap::new();

    for word in text.split_whitespace() {
        if counts.contains_key(word) {
            *counts.get_mut(word).unwrap() += 1;
        } else {
            counts.insert(word.to_string(), 1);
        }
    }
    counts
}

// WRONG: Get then insert
fn get_or_create_bad(map: &mut HashMap<u64, Vec<Data>>, key: u64) -> &mut Vec<Data> {
    if !map.contains_key(&key) {
        map.insert(key, Vec::new());
    }
    map.get_mut(&key).unwrap()
}
```

**Correct (Entry API):**

```rust
use std::collections::HashMap;

// CORRECT: Single lookup with or_insert
fn count_words_good(text: &str) -> HashMap<String, usize> {
    let mut counts = HashMap::new();

    for word in text.split_whitespace() {
        *counts.entry(word.to_string()).or_insert(0) += 1;
    }
    counts
}

// CORRECT: or_default for types with Default
fn count_words_default(text: &str) -> HashMap<String, usize> {
    let mut counts: HashMap<String, usize> = HashMap::new();

    for word in text.split_whitespace() {
        *counts.entry(word.to_string()).or_default() += 1;
    }
    counts
}

// CORRECT: Get or create with or_insert_with
fn get_or_create_good(map: &mut HashMap<u64, Vec<Data>>, key: u64) -> &mut Vec<Data> {
    map.entry(key).or_insert_with(Vec::new)
}
```

**Entry API methods:**

```rust
use std::collections::HashMap;
use std::collections::hash_map::Entry;

let mut map: HashMap<String, i32> = HashMap::new();

// or_insert: Insert value if key doesn't exist
*map.entry("a".into()).or_insert(0) += 1;

// or_insert_with: Insert with closure (lazy evaluation)
map.entry("b".into()).or_insert_with(|| expensive_default());

// or_default: Insert Default::default() if missing
*map.entry("c".into()).or_default() += 1;

// and_modify: Modify existing value
map.entry("a".into())
    .and_modify(|v| *v += 10)
    .or_insert(1);

// key: Get reference to key
let entry = map.entry("d".into());
let key = entry.key();

// Pattern matching on Entry
match map.entry("e".into()) {
    Entry::Occupied(mut o) => {
        *o.get_mut() += 1;
    }
    Entry::Vacant(v) => {
        v.insert(1);
    }
}
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};
use std::collections::HashMap;

fn bench_entry_api(c: &mut Criterion) {
    let words: Vec<String> = (0..10_000)
        .map(|i| format!("word_{}", i % 100))  // 100 unique words, 10K total
        .collect();

    c.bench_function("double_lookup", |b| {
        b.iter(|| {
            let mut map: HashMap<String, usize> = HashMap::new();
            for word in &words {
                if map.contains_key(word) {
                    *map.get_mut(word).unwrap() += 1;
                } else {
                    map.insert(word.clone(), 1);
                }
            }
            black_box(map)
        })
    });

    c.bench_function("entry_api", |b| {
        b.iter(|| {
            let mut map: HashMap<String, usize> = HashMap::new();
            for word in &words {
                *map.entry(word.clone()).or_insert(0) += 1;
            }
            black_box(map)
        })
    });
}
// Typical results:
// double_lookup: [180 µs 190 µs 200 µs]
// entry_api:     [120 µs 125 µs 130 µs] (35% faster)
```

**Lazy initialization with or_insert_with:**

```rust
// WRONG: Always creates default even if not needed
map.entry(key).or_insert(expensive_computation());
// expensive_computation() called even if key exists!

// CORRECT: Only compute if needed
map.entry(key).or_insert_with(|| expensive_computation());

// CORRECT: Or use or_default for Default impl
map.entry(key).or_default();

// Example with Vec
let mut groups: HashMap<u64, Vec<Item>> = HashMap::new();

// WRONG: Creates Vec even if key exists
groups.entry(key).or_insert(Vec::new()).push(item);
// Vec::new() creates a Vec every time, even if entry exists

// CORRECT: Lazy Vec creation
groups.entry(key).or_insert_with(Vec::new).push(item);
// or
groups.entry(key).or_default().push(item);
```

**Complex patterns:**

```rust
// Pattern 1: Conditional modification
fn update_or_insert(
    map: &mut HashMap<String, Stats>,
    key: String,
    value: i32,
) {
    map.entry(key)
        .and_modify(|stats| stats.update(value))
        .or_insert_with(|| Stats::new(value));
}

// Pattern 2: Remove if condition met
fn decrement_and_remove(map: &mut HashMap<String, i32>, key: &str) {
    if let Entry::Occupied(mut entry) = map.entry(key.to_string()) {
        *entry.get_mut() -= 1;
        if *entry.get() <= 0 {
            entry.remove();
        }
    }
}

// Pattern 3: Insert only if vacant
fn insert_if_absent(map: &mut HashMap<String, Config>, key: String, config: Config) -> bool {
    match map.entry(key) {
        Entry::Vacant(v) => {
            v.insert(config);
            true
        }
        Entry::Occupied(_) => false,
    }
}

// Pattern 4: Build nested structure
let mut nested: HashMap<String, HashMap<String, i32>> = HashMap::new();
nested.entry("outer".into())
    .or_default()
    .entry("inner".into())
    .or_insert(42);
```

**BTreeMap has the same Entry API:**

```rust
use std::collections::BTreeMap;
use std::collections::btree_map::Entry;

let mut map: BTreeMap<String, i32> = BTreeMap::new();

// Same patterns work
*map.entry("key".into()).or_insert(0) += 1;

match map.entry("key".into()) {
    Entry::Occupied(o) => println!("Value: {}", o.get()),
    Entry::Vacant(v) => { v.insert(1); }
}
```

**When Entry API doesn't help:**

```rust
// 1. Simple get (no modification)
let value = map.get(&key);  // Entry API doesn't help here

// 2. Remove by key
map.remove(&key);  // Direct removal, Entry not needed

// 3. Check existence only
if map.contains_key(&key) {
    // If you don't need to modify, contains_key is fine
}

// 4. Multiple operations on same key
// Entry borrows map mutably, so you can't nest entries
// This won't compile:
// let e1 = map.entry(key1);
// let e2 = map.entry(key2);  // Error: map already borrowed
```

**Common mistakes:**

1. **Using or_insert with expensive default**: Use or_insert_with for lazy eval
2. **contains_key + get_mut pattern**: Use Entry API instead
3. **Forgetting and_modify**: Useful for update-or-insert
4. **Not using or_default**: Cleaner than or_insert(Default::default())

**Detecting double-lookup patterns:**

```bash
# Find contains_key followed by get/get_mut/insert
rg "contains_key.*\n.*get_mut" src/
rg "contains_key.*\n.*insert" src/

# Or use clippy
cargo clippy -- -W clippy::map_entry
```

**Clippy lint:**

```toml
# Cargo.toml
[lints.clippy]
map_entry = "warn"  # Warns on contains_key + insert patterns
```

**References:**

- [HashMap::entry](https://doc.rust-lang.org/std/collections/struct.HashMap.html#method.entry)
- [Entry enum](https://doc.rust-lang.org/std/collections/hash_map/enum.Entry.html)
- [Clippy map_entry lint](https://rust-lang.github.io/rust-clippy/master/index.html#map_entry)
