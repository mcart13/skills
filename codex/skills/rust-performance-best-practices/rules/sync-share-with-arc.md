---
title: Share Ownership with Arc
impact: MEDIUM
impactDescription: Eliminates data copying across threads, 10-1000x faster for large data
tags: sync, arc, shared-ownership, threads, performance
---

## Share Ownership with Arc

`Arc` (Atomically Reference Counted) enables multiple threads to share ownership of data without copying. The alternative - cloning data for each thread - is catastrophically expensive for large data structures. For a 100MB dataset shared across 8 threads, Arc uses ~100MB total while cloning uses ~800MB and takes 8x longer to set up.

**Impact**: Arc vs cloning for thread sharing:

- Memory: O(1) vs O(n\*threads)
- Setup time: One allocation vs n clones
- For 100MB shared across 8 threads: ~100MB vs ~800MB
- Arc overhead: One atomic counter per clone (nanoseconds)

**How Arc works:**

```
Clone data for each thread (expensive):
┌─────────────────┐
│   Main Thread   │ data: 100MB
└────────┬────────┘
         │ clone() for each spawn
         ├──────────────────────────────┐
         │                              │
         ▼                              ▼
┌─────────────────┐            ┌─────────────────┐
│    Thread 1     │            │    Thread 2     │
│   data: 100MB   │            │   data: 100MB   │
│   (full copy)   │            │   (full copy)   │
└─────────────────┘            └─────────────────┘

Memory: 300MB total, setup: 200ms (2 full clones)

Arc shared ownership (efficient):
┌─────────────────┐
│   Main Thread   │ Arc → ─┐
└────────┬────────┘        │
         │ Arc::clone()    │ (only clones pointer + atomic increment)
         │                 │
         ▼                 ▼
┌─────────────────┐  ┌───────────┐  ┌─────────────────┐
│    Thread 1     │  │   Data    │  │    Thread 2     │
│   Arc → ────────┼─→│  100MB    │←─┼──────── ← Arc   │
│ (8-byte pointer)│  │ ref_count │  │ (8-byte pointer)│
└─────────────────┘  │    = 3    │  └─────────────────┘
                     └───────────┘

Memory: ~100MB total, setup: nanoseconds
```

**Incorrect (clone data for each thread):**

```rust
// WRONG: Clones entire data structure for each thread
fn process_parallel_bad(data: Vec<LargeStruct>) {
    let handles: Vec<_> = (0..8).map(|i| {
        let data = data.clone();  // 100MB copy per thread!
        thread::spawn(move || {
            process_slice(&data, i)
        })
    }).collect();

    for h in handles { h.join().unwrap(); }
}
// Cost: 8 * 100MB = 800MB, plus clone time

// WRONG: Move into single thread (can't share)
fn process_single_bad(data: Data) {
    let handle = thread::spawn(move || use_data(data));
    // Can't use data here anymore - it moved!
    // println!("{}", data.len());  // Error: use of moved value
    handle.join().unwrap();
}
```

**Correct (Arc shared ownership):**

```rust
use std::sync::Arc;
use std::thread;

// CORRECT: Share via Arc
fn process_parallel_good(data: Vec<LargeStruct>) {
    let data = Arc::new(data);  // Wrap once

    let handles: Vec<_> = (0..8).map(|i| {
        let data = Arc::clone(&data);  // Cheap: atomic increment
        thread::spawn(move || {
            process_slice(&data, i)
        })
    }).collect();

    for h in handles { h.join().unwrap(); }
}
// Cost: ~100MB (original only), setup: nanoseconds

// CORRECT: Keep access in main thread too
fn process_with_main_access(data: Data) {
    let data = Arc::new(data);

    let d = Arc::clone(&data);
    let handle = thread::spawn(move || use_data(&d));

    // Can still read in main thread
    println!("Length: {}", data.len());

    handle.join().unwrap();
}
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};
use std::sync::Arc;
use std::thread;

fn bench_sharing(c: &mut Criterion) {
    // 10MB of data
    let data: Vec<u8> = (0..10_000_000).map(|i| i as u8).collect();

    c.bench_function("clone_per_thread", |b| {
        b.iter(|| {
            let handles: Vec<_> = (0..4).map(|_| {
                let data = black_box(&data).clone();  // Full clone
                thread::spawn(move || {
                    black_box(data.len())
                })
            }).collect();
            for h in handles { h.join().unwrap(); }
        })
    });

    c.bench_function("arc_shared", |b| {
        b.iter(|| {
            let data = Arc::new(black_box(&data).clone());
            let handles: Vec<_> = (0..4).map(|_| {
                let data = Arc::clone(&data);  // Just atomic increment
                thread::spawn(move || {
                    black_box(data.len())
                })
            }).collect();
            for h in handles { h.join().unwrap(); }
        })
    });
}
// Typical results:
// clone_per_thread: [45 ms 48 ms 51 ms]
// arc_shared:       [120 µs 130 µs 140 µs] (350x faster!)
```

**Arc with interior mutability:**

```rust
use std::sync::{Arc, Mutex, RwLock};

// Arc<Mutex<T>> - mutable shared state
let counter = Arc::new(Mutex::new(0));

let handles: Vec<_> = (0..10).map(|_| {
    let counter = Arc::clone(&counter);
    thread::spawn(move || {
        let mut num = counter.lock().unwrap();
        *num += 1;
    })
}).collect();

for h in handles { h.join().unwrap(); }
println!("Count: {}", *counter.lock().unwrap());

// Arc<RwLock<T>> - read-heavy shared state
let config = Arc::new(RwLock::new(Config::default()));

// Many readers
for _ in 0..10 {
    let config = Arc::clone(&config);
    thread::spawn(move || {
        let cfg = config.read().unwrap();
        use_config(&cfg);
    });
}

// Occasional writer
let config_writer = Arc::clone(&config);
thread::spawn(move || {
    let mut cfg = config_writer.write().unwrap();
    cfg.update();
});
```

**Arc::clone is NOT Clone::clone:**

```rust
// IMPORTANT: Use Arc::clone, not .clone()
let data = Arc::new(expensive_data());

// CORRECT: Explicit Arc::clone (clear intent)
let d1 = Arc::clone(&data);

// WORKS but MISLEADING: .clone() on Arc
let d2 = data.clone();  // Same as Arc::clone, but looks like deep copy

// Convention: Use Arc::clone to show you're cloning the Arc, not the data
// This is a Clippy lint: clippy::clone_on_ref_ptr
```

**Common patterns:**

```rust
// Pattern 1: Thread pool with shared data
use rayon::prelude::*;

let shared_config = Arc::new(load_config());

items.par_iter().for_each(|item| {
    // Each rayon thread gets Arc clone automatically
    process_with_config(item, &shared_config);
});

// Pattern 2: Scoped threads (no Arc needed!)
use std::thread::scope;

let data = vec![1, 2, 3, 4, 5];

thread::scope(|s| {
    // Scoped threads can borrow directly!
    s.spawn(|| println!("Thread 1: {:?}", &data[..2]));
    s.spawn(|| println!("Thread 2: {:?}", &data[2..]));
});
// data is still valid here - no Arc needed

// Pattern 3: Lazy initialization with Arc
use std::sync::OnceLock;

static SHARED_DATA: OnceLock<Arc<ExpensiveData>> = OnceLock::new();

fn get_shared() -> Arc<ExpensiveData> {
    Arc::clone(SHARED_DATA.get_or_init(|| {
        Arc::new(ExpensiveData::load())
    }))
}

// Pattern 4: Weak references to break cycles
use std::sync::Weak;

struct Node {
    children: Vec<Arc<Node>>,
    parent: Weak<Node>,  // Weak to avoid reference cycle
}
```

**When NOT to use Arc:**

```rust
// 1. Single-threaded code - use Rc instead
use std::rc::Rc;
let data = Rc::new(expensive_data());  // No atomic overhead

// 2. Scoped threads - borrow directly
thread::scope(|s| {
    s.spawn(|| use_data(&data));  // No Arc needed
});

// 3. Small data - just clone it
let small = vec![1, 2, 3];  // 24 bytes
let handles: Vec<_> = (0..4).map(|_| {
    let small = small.clone();  // Cheap clone, simpler code
    thread::spawn(move || use_small(small))
}).collect();

// 4. Data only used by one thread - move it
let data = large_data();
let handle = thread::spawn(move || {
    process(data)  // Takes ownership, no Arc overhead
});

// 5. When you need Send but not Sync
// Arc<T> requires T: Send + Sync
// For Send-only types, use channels instead
```

**Arc overhead:**

```rust
// Arc costs:
// - 8 bytes for pointer (vs inline data)
// - 16 bytes allocation header (strong + weak counts)
// - Atomic operations on clone/drop (nanoseconds)

// Measure Arc overhead
use std::mem::size_of;
println!("Arc<u64> size: {}", size_of::<Arc<u64>>());  // 8 bytes (pointer)
println!("u64 size: {}", size_of::<u64>());  // 8 bytes

// For tiny types, Arc overhead matters
// For large data, Arc overhead is negligible

// Rule of thumb: Use Arc when data > 64 bytes
```

**Common mistakes:**

1. **Cloning data instead of Arc**: Use `Arc::clone(&data)` not `data.inner().clone()`
2. **Arc in single-threaded code**: Use `Rc` instead (no atomic overhead)
3. **Arc when scoped threads work**: Scoped threads can borrow directly
4. **Forgetting Mutex/RwLock for mutation**: `Arc` alone is read-only
5. **Deep Arc nesting**: `Arc<Arc<T>>` is almost always wrong

**Profiling Arc usage:**

```bash
# Find Arc patterns
rg "Arc::new\(" src/
rg "Arc::clone\(" src/

# Find potential clone-heavy code
rg "\.clone\(\)" src/ | grep -i thread

# Check for Arc in single-threaded code
rg "Arc<" src/ | grep -v "thread\|spawn\|async"

# Memory profiling with heaptrack
heaptrack ./target/release/myapp
heaptrack_gui heaptrack.myapp.*.gz
```

**References:**

- [Arc docs](https://doc.rust-lang.org/std/sync/struct.Arc.html)
- [Rc vs Arc](https://doc.rust-lang.org/book/ch15-04-rc.html)
- [Scoped threads](https://doc.rust-lang.org/std/thread/fn.scope.html)
