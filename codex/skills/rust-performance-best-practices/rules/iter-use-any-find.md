---
title: Use any/find for Early Exit
impact: HIGH
impactDescription: Short-circuit on first match, O(1) best case vs O(n) full scan
tags: iter, any, find, short-circuit, early-exit, performance
---

## Use any/find for Early Exit

Iterator methods like `any()`, `find()`, `position()`, and `all()` short-circuit - they stop processing as soon as the result is determined. Manual loops with break achieve the same, but iterator methods are more expressive and the optimizer handles them better. For a 1M element collection where the target is at position 10, this is the difference between checking 10 elements and 1 million.

**Impact**: Short-circuit iterators:

- Best case: O(1) - first element matches
- Average case: O(k) - target at position k
- Worst case: O(n) - no match or match at end
- vs full scan: Always O(n)

**How short-circuiting works:**

```
data.iter().any(|x| *x == target)

With target at position 5 in 1M elements:
[Check 0] → false
[Check 1] → false
[Check 2] → false
[Check 3] → false
[Check 4] → false
[Check 5] → TRUE → STOP → return true

Only 6 checks, not 1,000,000!

Without short-circuit (e.g., filter + count > 0):
[Check ALL 1,000,000 elements]
[Count matches]
[Check if count > 0]
```

**Incorrect (no early exit):**

```rust
// WRONG: Always scans entire collection
fn contains_target(data: &[i32], target: i32) -> bool {
    let matches: Vec<_> = data.iter().filter(|x| **x == target).collect();
    !matches.is_empty()
}
// Cost: O(n) always, plus allocation

// WRONG: Manual loop without break
fn find_negative(data: &[i32]) -> Option<i32> {
    let mut result = None;
    for x in data {
        if *x < 0 {
            result = Some(*x);
            // Forgot break! Keeps scanning
        }
    }
    result
}
// Cost: O(n) always
```

**Correct (short-circuit methods):**

```rust
// CORRECT: any() stops at first match
fn contains_target(data: &[i32], target: i32) -> bool {
    data.iter().any(|x| *x == target)
}
// Cost: O(position of target), no allocation

// CORRECT: find() stops at first match
fn find_negative(data: &[i32]) -> Option<&i32> {
    data.iter().find(|x| **x < 0)
}
// Cost: O(position of first negative)

// CORRECT: Manual loop with break
fn find_negative_value(data: &[i32]) -> Option<i32> {
    for x in data {
        if *x < 0 {
            return Some(*x);  // Early return
        }
    }
    None
}
```

**Short-circuit iterator methods:**

```rust
// any: Returns true if any element matches
let has_negative = data.iter().any(|x| *x < 0);

// all: Returns false if any element doesn't match
let all_positive = data.iter().all(|x| *x > 0);

// find: Returns first matching element
let first_even = data.iter().find(|x| **x % 2 == 0);

// find_map: find + map combined
let first_parsed: Option<i32> = strings.iter()
    .find_map(|s| s.parse().ok());

// position: Returns index of first match
let idx = data.iter().position(|x| *x == target);

// rposition: Same but from the end
let last_idx = data.iter().rposition(|x| *x == target);

// take_while: Takes elements until predicate fails
let prefix: Vec<_> = data.iter()
    .take_while(|x| **x > 0)
    .collect();

// skip_while: Skips until predicate fails
let suffix: Vec<_> = data.iter()
    .skip_while(|x| **x > 0)
    .collect();
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};

fn bench_short_circuit(c: &mut Criterion) {
    // Target at position 100 in 1M elements
    let data: Vec<i32> = (0..1_000_000i32).collect();
    let target = 100;

    c.bench_function("full_scan_filter_count", |b| {
        b.iter(|| {
            let count = black_box(&data).iter()
                .filter(|x| **x == target)
                .count();
            count > 0
        })
    });

    c.bench_function("any_short_circuit", |b| {
        b.iter(|| {
            black_box(&data).iter().any(|x| *x == target)
        })
    });
}
// Typical results:
// full_scan_filter_count: [1.2 ms 1.3 ms 1.4 ms]
// any_short_circuit:      [45 ns 48 ns 51 ns] (30,000x faster!)
```

**Combining with lazy chains:**

```rust
// Short-circuit works through the chain
let found = data.iter()
    .map(|x| expensive_transform(x))  // Only called until match
    .filter(|x| preliminary_check(x))  // Only called until match
    .find(|x| final_check(x));

// If final_check passes at position 5, expensive_transform
// is only called ~5 times, not 1M times

// Short-circuit with transformation
let first_valid_name: Option<String> = users.iter()
    .filter(|u| u.is_active())
    .map(|u| u.name.clone())
    .find(|name| name.starts_with("A"));
```

**Common patterns:**

```rust
// Pattern 1: Check if collection has specific element
// WRONG: O(n) always
let has_admin = users.iter().filter(|u| u.is_admin()).count() > 0;
// CORRECT: O(position of first admin)
let has_admin = users.iter().any(|u| u.is_admin());

// Pattern 2: Get first matching with transformation
// WRONG: Collects all, then takes first
let first: Option<Output> = inputs.iter()
    .filter_map(|i| process(i).ok())
    .collect::<Vec<_>>()
    .first()
    .cloned();
// CORRECT: Stops at first successful process
let first: Option<Output> = inputs.iter()
    .find_map(|i| process(i).ok());

// Pattern 3: Check if all elements satisfy condition
// WRONG: Counts all matching
let all_valid = items.iter().filter(|i| i.is_valid()).count() == items.len();
// CORRECT: Stops at first invalid
let all_valid = items.iter().all(|i| i.is_valid());

// Pattern 4: Find with index
// WRONG: enumerate + filter + first
let (idx, val) = items.iter()
    .enumerate()
    .filter(|(_, v)| v.is_target())
    .next()
    .unwrap();
// CORRECT: position + index
if let Some(idx) = items.iter().position(|v| v.is_target()) {
    let val = &items[idx];
}
// Or use enumerate directly with find
let found = items.iter()
    .enumerate()
    .find(|(_, v)| v.is_target());
```

**When short-circuit methods don't help:**

```rust
// 1. Need count of matches (must scan all)
let count = data.iter().filter(|x| condition(x)).count();
// No short-circuit possible

// 2. Need all matches (must scan all)
let matches: Vec<_> = data.iter().filter(|x| condition(x)).collect();
// No short-circuit possible

// 3. Aggregations (must scan all)
let sum: i32 = data.iter().sum();
let max = data.iter().max();
// No short-circuit possible

// 4. Match is always at end or doesn't exist
let last_match = data.iter().rposition(|x| condition(x));
// Still scans from end, but can short-circuit
```

**Composing short-circuit checks:**

```rust
// Multiple conditions - all short-circuit
fn validate_data(data: &[Item]) -> bool {
    // Short-circuits on first failure
    data.iter().all(|item| item.is_valid())
        && data.iter().any(|item| item.is_primary())
        && data.iter().all(|item| !item.is_expired())
}

// vs the non-short-circuit version:
fn validate_data_slow(data: &[Item]) -> bool {
    let all_valid = data.iter().filter(|i| i.is_valid()).count() == data.len();
    let has_primary = data.iter().filter(|i| i.is_primary()).count() > 0;
    let none_expired = data.iter().filter(|i| i.is_expired()).count() == 0;
    all_valid && has_primary && none_expired
}
// Always scans 3x, even if first check fails
```

**Common mistakes:**

1. **Using count() to check existence**: Use any() instead
2. **Using filter().next()**: Use find() instead
3. **Using filter().count() == 0**: Use !any() or all(|x| !cond(x))
4. **Forgetting early return in manual loops**: Use iterator methods

**Clippy lints:**

```bash
# Clippy catches many of these patterns
cargo clippy -- -W clippy::unnecessary_filter_count
cargo clippy -- -W clippy::search_is_some
```

**References:**

- [Iterator::any](https://doc.rust-lang.org/std/iter/trait.Iterator.html#method.any)
- [Iterator::find](https://doc.rust-lang.org/std/iter/trait.Iterator.html#method.find)
- [Iterator::position](https://doc.rust-lang.org/std/iter/trait.Iterator.html#method.position)
