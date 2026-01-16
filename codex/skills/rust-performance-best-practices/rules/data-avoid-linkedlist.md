---
title: Avoid LinkedList
impact: HIGH
impactDescription: Vec/VecDeque 5-50x faster for most operations due to cache locality
tags: data, linkedlist, vec, cache, memory, performance
---

## Avoid LinkedList

LinkedList is almost always the wrong choice in Rust. It has terrible cache locality (each node is a separate allocation scattered in memory), high memory overhead (two pointers per element), and is slower than Vec/VecDeque for nearly every operation. The Rust standard library docs even say "almost always, you should use Vec or VecDeque instead of LinkedList."

**Impact**: LinkedList vs alternatives:

- Iteration: 5-50x slower (cache misses on every element)
- Memory: 2-3x overhead (prev/next pointers per element)
- Push: Slower (allocation per element vs amortized for Vec)
- Middle insertion: Only advantage, and only theoretically

**Why LinkedList is slow (cache effects):**

```
Vec<i32> in memory:
[1][2][3][4][5][6][7][8]...  (contiguous, fits in cache lines)
 ↑ CPU fetches entire cache line (64 bytes = 16 i32s) at once

LinkedList<i32> in memory:
[Node@0x1000] -> [Node@0x5000] -> [Node@0x2500] -> ...
     ↑               ↑                 ↑
  Cache miss      Cache miss       Cache miss

For 1000 elements:
- Vec: ~16 cache misses (64KB / 4KB cache line)
- LinkedList: ~1000 cache misses (one per node)
- Cache miss cost: ~100ns each
- LinkedList overhead: ~100µs just from cache misses
```

**Memory layout comparison:**

```rust
// Vec<i32> memory layout:
// Header: ptr (8 bytes) + len (8 bytes) + capacity (8 bytes) = 24 bytes
// Data: contiguous array of i32s
// For 1000 i32s: 24 + 4000 = 4024 bytes

// LinkedList<i32> memory layout:
// Each node: prev ptr (8) + next ptr (8) + i32 (4) + padding (4) = 24 bytes
// Plus allocation header (~16 bytes per allocation)
// For 1000 i32s: 1000 × (24 + 16) = 40,000 bytes (10x more!)
```

**Incorrect (LinkedList for any reason):**

```rust
use std::collections::LinkedList;

// WRONG: Using LinkedList as a container
let mut list = LinkedList::new();
for item in data {
    list.push_back(item);  // Allocation per push
}

// WRONG: Iterating LinkedList (cache miss per element)
let sum: i32 = list.iter().sum();

// WRONG: Building and consuming
fn process(data: &[i32]) -> i32 {
    let list: LinkedList<_> = data.iter().copied().collect();
    list.iter().sum()
}
```

**Correct (use Vec or VecDeque):**

```rust
// CORRECT: Use Vec for general storage
let mut vec = Vec::with_capacity(data.len());
for item in data {
    vec.push(item);  // Amortized O(1), cache-friendly
}

// CORRECT: Use VecDeque for queue operations
use std::collections::VecDeque;
let mut deque = VecDeque::with_capacity(data.len());
for item in data {
    deque.push_back(item);
}
let front = deque.pop_front();  // O(1)

// CORRECT: Efficient iteration
let sum: i32 = vec.iter().sum();  // Vectorized, cache-friendly
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};
use std::collections::{LinkedList, VecDeque};

fn bench_containers(c: &mut Criterion) {
    let data: Vec<i32> = (0..10_000).collect();

    c.bench_function("linkedlist_build_iterate", |b| {
        b.iter(|| {
            let list: LinkedList<_> = black_box(&data).iter().copied().collect();
            black_box(list.iter().sum::<i32>())
        })
    });

    c.bench_function("vec_build_iterate", |b| {
        b.iter(|| {
            let vec: Vec<_> = black_box(&data).iter().copied().collect();
            black_box(vec.iter().sum::<i32>())
        })
    });

    c.bench_function("vecdeque_build_iterate", |b| {
        b.iter(|| {
            let deque: VecDeque<_> = black_box(&data).iter().copied().collect();
            black_box(deque.iter().sum::<i32>())
        })
    });
}
// Typical results:
// linkedlist_build_iterate: [450 µs 480 µs 510 µs]
// vec_build_iterate:        [12 µs 13 µs 14 µs] (35x faster)
// vecdeque_build_iterate:   [14 µs 15 µs 16 µs] (30x faster)
```

**The "O(1) middle insertion" myth:**

```rust
// LinkedList claims O(1) insertion in the middle...
// BUT you need O(n) to get there first!

// LinkedList approach:
let mut list = LinkedList::from([1, 2, 3, 4, 5]);
let mut cursor = list.cursor_front_mut();  // Unstable API
// Must iterate to position: O(n)
for _ in 0..position {
    cursor.move_next();
}
cursor.insert_after(value);  // "O(1)" insertion
// Total: O(n) + O(1) = O(n)

// Vec approach:
let mut vec = vec![1, 2, 3, 4, 5];
vec.insert(position, value);  // O(n) to shift elements
// Total: O(n)

// Same complexity, but Vec's O(n) is MUCH faster due to:
// - memcpy is highly optimized
// - Data is contiguous (cache-friendly)
// - No pointer chasing
```

**When LinkedList might make sense (rare):**

```rust
// 1. Stable cursor API with many insertions at same position
//    (but cursor API is unstable and rarely needed)

// 2. You need to frequently split/merge lists
let mut list = LinkedList::from([1, 2, 3, 4, 5]);
let back = list.split_off(3);  // O(n) to find position, O(1) split
list.append(&mut back);        // O(1) merge

// 3. You have an existing LinkedList from FFI
//    (just convert to Vec if possible)

// In practice: these scenarios are rare and usually have better solutions
```

**Better alternatives for specific needs:**

```rust
// Need queue semantics? → VecDeque
use std::collections::VecDeque;
let mut queue = VecDeque::new();
queue.push_back(1);   // O(1)
queue.pop_front();    // O(1)

// Need stack semantics? → Vec
let mut stack = Vec::new();
stack.push(1);        // O(1)
stack.pop();          // O(1)

// Need sorted order? → BTreeSet or sorted Vec
use std::collections::BTreeSet;
let mut set = BTreeSet::new();
set.insert(1);        // O(log n)

// Need O(1) removal from middle? → Consider index-based Vec with swap_remove
let mut vec = vec![1, 2, 3, 4, 5];
vec.swap_remove(2);   // O(1), but changes order: [1, 2, 5, 4]

// Need stable removal order? → Vec::remove or drain
vec.remove(2);        // O(n), but maintains order
```

**Intrusive lists (advanced):**

```rust
// If you REALLY need linked list behavior, use an intrusive list
// where nodes embed links and live in contiguous memory

// Example: arena-allocated intrusive list
struct Node {
    value: i32,
    next: Option<usize>,  // Index, not pointer
}

struct ArenaList {
    nodes: Vec<Node>,
    head: Option<usize>,
}
// All nodes in contiguous memory, indices instead of pointers
// Cache-friendly but complex to implement correctly
```

**When NOT to optimize away LinkedList:**

```rust
// If LinkedList is from external API, measure before converting
fn process_external(list: LinkedList<Data>) {
    // If you only iterate once, conversion cost may exceed benefit
    // For small lists (<100 elements), difference is negligible
    // Profile before optimizing
}

// If you're learning or prototyping, clarity > performance
// (but do use Vec/VecDeque in production)
```

**Common mistakes:**

1. **Choosing LinkedList for "constant-time insertion"**: The traversal dominates
2. **Using LinkedList for queues**: VecDeque is strictly better
3. **Not measuring**: LinkedList might be from tutorial/legacy code
4. **Micro-optimizing with linked lists**: Vec's O(n) operations beat LinkedList's O(1)

**Profiling linked list usage:**

```bash
# Find LinkedList usage in codebase
rg "LinkedList" src/

# Profile to see cache miss impact
perf stat -e cache-misses ./target/release/my_binary

# Or use cachegrind for detailed analysis
valgrind --tool=cachegrind ./target/release/my_binary
```

**References:**

- [std::collections::LinkedList docs](https://doc.rust-lang.org/std/collections/struct.LinkedList.html)
- [Bjarne Stroustrup on linked lists](https://www.youtube.com/watch?v=YQs6IC-vgmo)
- [The Rust Performance Book](https://nnethercote.github.io/perf-book/data-structures.html)
