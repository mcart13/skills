---
title: Use binary_search on Sorted Slices
impact: HIGH
impactDescription: O(log n) vs O(n) lookup, 1000x faster for 1M elements
tags: iter, binary-search, sorted, lookup, performance
---

## Use binary_search on Sorted Slices

When searching for elements in a sorted slice, `binary_search()` is O(log n) compared to linear search's O(n). For a million elements, that's ~20 comparisons vs 500,000 average. The caveat: the slice MUST be sorted. If you're searching frequently, sorting once and using binary search repeatedly is often the best strategy.

**Impact**: Binary search vs linear search:

- 1K elements: 10 vs 500 comparisons (50x)
- 1M elements: 20 vs 500K comparisons (25,000x)
- 1B elements: 30 vs 500M comparisons (16M x)
- Prerequisite: Data must be sorted

**How binary search works:**

```
Sorted: [1, 3, 5, 7, 9, 11, 13, 15, 17, 19]
Target: 13

Linear search:
Check 1 → no
Check 3 → no
Check 5 → no
Check 7 → no
Check 9 → no
Check 11 → no
Check 13 → found! (7 comparisons)

Binary search:
Check middle (9) → 13 > 9, search right half
Check middle of [11,13,15,17,19] (15) → 13 < 15, search left half
Check middle of [11,13] (11 or 13) → found! (3 comparisons)

For n=10: 7 vs 3 comparisons (2x)
For n=1000: 500 vs 10 comparisons (50x)
For n=1000000: 500000 vs 20 comparisons (25000x)
```

**Incorrect (linear search on sorted data):**

```rust
// WRONG: O(n) when data is already sorted
fn contains_sorted(sorted_data: &[i32], target: i32) -> bool {
    sorted_data.iter().any(|x| *x == target)
}
// Always scans potentially all elements

// WRONG: Using find on sorted slice
fn find_in_sorted(sorted_data: &[Item], id: u64) -> Option<&Item> {
    sorted_data.iter().find(|item| item.id == id)
}
// O(n) when O(log n) is possible

// WRONG: Using contains (which is linear)
fn has_value(sorted_data: &[i32], target: i32) -> bool {
    sorted_data.contains(&target)  // Still O(n)!
}
```

**Correct (binary search):**

```rust
// CORRECT: O(log n) binary search
fn contains_sorted(sorted_data: &[i32], target: i32) -> bool {
    sorted_data.binary_search(&target).is_ok()
}

// CORRECT: Get element if exists
fn find_in_sorted(sorted_data: &[Item], id: u64) -> Option<&Item> {
    match sorted_data.binary_search_by_key(&id, |item| item.id) {
        Ok(idx) => Some(&sorted_data[idx]),
        Err(_) => None,
    }
}

// CORRECT: Check and get index
fn find_index(sorted_data: &[i32], target: i32) -> Option<usize> {
    sorted_data.binary_search(&target).ok()
}
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};

fn bench_search(c: &mut Criterion) {
    let sorted: Vec<i32> = (0..1_000_000i32).collect();  // Sorted
    let target = 500_000;  // Middle element

    c.bench_function("linear_search", |b| {
        b.iter(|| {
            black_box(&sorted).iter().any(|x| *x == target)
        })
    });

    c.bench_function("binary_search", |b| {
        b.iter(|| {
            black_box(&sorted).binary_search(&target).is_ok()
        })
    });
}
// Typical results:
// linear_search: [1.2 ms 1.3 ms 1.4 ms]
// binary_search: [8 ns 9 ns 10 ns] (150,000x faster!)
```

**binary_search variants:**

```rust
// Basic binary_search - element must implement Ord
let v = vec![1, 3, 5, 7, 9];
let result = v.binary_search(&5);
// Ok(2) - found at index 2

let result = v.binary_search(&4);
// Err(2) - not found, would insert at index 2

// binary_search_by - custom comparison
let items = vec![(1, "a"), (3, "c"), (5, "e")];
let result = items.binary_search_by(|item| item.0.cmp(&3));
// Ok(1)

// binary_search_by_key - search by extracted key
struct User { id: u64, name: String }
let users: Vec<User> = /* sorted by id */;
let result = users.binary_search_by_key(&42, |u| u.id);
// Finds user with id 42
```

**Using binary_search result:**

```rust
let v = vec![1, 3, 5, 7, 9];

// Pattern 1: Check existence
let exists = v.binary_search(&5).is_ok();

// Pattern 2: Get element
let element = v.binary_search(&5).ok().map(|i| &v[i]);

// Pattern 3: Insert maintaining sorted order
let mut v = vec![1, 3, 5, 7, 9];
let target = 4;
match v.binary_search(&target) {
    Ok(_) => { /* already exists */ }
    Err(pos) => v.insert(pos, target),  // Insert at correct position
}
// v = [1, 3, 4, 5, 7, 9]

// Pattern 4: Find range of equal elements
let v = vec![1, 2, 2, 2, 3, 4];
let start = v.partition_point(|x| *x < 2);
let end = v.partition_point(|x| *x <= 2);
let twos = &v[start..end];
// twos = [2, 2, 2]
```

**When to sort + binary search:**

```rust
// Break-even analysis:
// Sort: O(n log n)
// Binary search: O(log n)
// Linear search: O(n)

// If you search k times:
// Sort + k binary: O(n log n + k log n)
// k linear: O(kn)

// Binary wins when: k > log n (roughly)
// For n=1000, if k > 10, sort first

// Example: Many lookups
let mut data = load_unsorted_data();
data.sort();  // O(n log n) once

for query in queries {  // k queries
    if data.binary_search(&query).is_ok() {  // O(log n) each
        process(query);
    }
}
// Total: O(n log n + k log n) vs O(kn) for linear
```

**Keeping data sorted:**

```rust
// Option 1: Sort once, insert in order
fn insert_sorted(v: &mut Vec<i32>, value: i32) {
    let pos = v.binary_search(&value).unwrap_or_else(|e| e);
    v.insert(pos, value);  // O(n) but maintains order
}

// Option 2: Use BTreeSet for O(log n) insert + lookup
use std::collections::BTreeSet;
let mut set = BTreeSet::new();
set.insert(5);  // O(log n)
set.contains(&5);  // O(log n)

// Option 3: Batch inserts, sort periodically
let mut data = vec![1, 3, 5, 7, 9];
let new_items = vec![2, 4, 6];
data.extend(new_items);
data.sort();  // Re-sort after batch
```

**Related methods:**

```rust
// partition_point - generalized binary search
let v = vec![1, 2, 4, 8, 16, 32];
let idx = v.partition_point(|x| *x < 10);
// idx = 4 (first element >= 10 is at index 4)

// Useful for: "find first element where condition changes"

// For floating point (no Ord), use partition_point
let floats = vec![1.0, 2.0, 3.0, 4.0, 5.0];
let idx = floats.partition_point(|x| *x < 3.5);
// idx = 3
```

**When NOT to use binary search:**

```rust
// 1. Data is not sorted
let unsorted = vec![3, 1, 4, 1, 5, 9, 2, 6];
// binary_search gives WRONG results on unsorted data!
let result = unsorted.binary_search(&4);  // UNDEFINED behavior

// 2. Infrequent searches (sorting cost > linear search savings)
let data = load_data();  // Unsorted, 1000 elements
let result = data.iter().find(|x| **x == target);  // One search
// Sorting would be O(n log n), linear is O(n) - linear wins

// 3. Data changes frequently
// If you insert/remove often, maintaining sorted order is expensive
// Consider HashSet or BTreeSet instead

// 4. Small collections
let small = vec![1, 2, 3, 4, 5];
// Binary search overhead may exceed linear search for n < 10-20
```

**Common mistakes:**

1. **Binary search on unsorted data**: Results are WRONG, not just slow
2. **Forgetting sort is needed**: Must sort before binary search
3. **Using contains() on sorted Vec**: Still O(n), use binary_search
4. **Not using binary_search_by_key**: When searching by field

**Verifying data is sorted:**

```rust
// Debug assertion
debug_assert!(data.windows(2).all(|w| w[0] <= w[1]), "data must be sorted");

// Or use is_sorted (nightly or manual)
fn is_sorted<T: Ord>(data: &[T]) -> bool {
    data.windows(2).all(|w| w[0] <= w[1])
}
```

**Performance profiling:**

```bash
# Find linear searches that could be binary
rg "\.iter\(\)\.find\(" src/
rg "\.contains\(" src/
rg "\.any\(|x|" src/

# Then check if data source is sorted
```

**References:**

- [slice::binary_search](https://doc.rust-lang.org/std/primitive.slice.html#method.binary_search)
- [slice::binary_search_by_key](https://doc.rust-lang.org/std/primitive.slice.html#method.binary_search_by_key)
- [slice::partition_point](https://doc.rust-lang.org/std/primitive.slice.html#method.partition_point)
