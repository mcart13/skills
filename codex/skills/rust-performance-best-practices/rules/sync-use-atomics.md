---
title: Use Atomics for Counters
impact: HIGH
impactDescription: 10-100x faster than Mutex for simple operations, lock-free scalability
tags: sync, atomics, lock-free, counters, performance
---

## Use Atomics for Counters

Atomic operations are CPU instructions that complete in a single, uninterruptible step - no locks required. For simple operations like incrementing a counter, atomics are 10-100x faster than Mutex and scale better with more threads. The trade-off: atomics only work for simple operations on primitive types.

**Impact**: Atomics vs Mutex for counters:

- Mutex: ~20-50ns per operation, serialized access
- Atomic: ~1-5ns per operation, lock-free
- 8 threads: Mutex = serialized, Atomic = parallel
- Speedup: 10-100x for hot counters
- Caveat: Only works for simple operations

**How atomics work:**

```
Mutex (locks, serialization):
Thread 1: [lock][increment][unlock]
Thread 2: [....wait....][lock][increment][unlock]
Thread 3: [.......wait.......][lock][increment][unlock]

Each thread waits for the lock. Serialized = slow.

Atomics (lock-free):
Thread 1: [atomic_add]
Thread 2: [atomic_add]
Thread 3: [atomic_add]

CPU guarantees atomicity. Parallel = fast.
Hardware handles contention with retry loops.

Memory layout:
Mutex<u64>:  [lock_state: 8B][data: 8B] = 16+ bytes
AtomicU64:   [data: 8B] = 8 bytes
```

**Incorrect (Mutex for counter):**

```rust
use std::sync::{Arc, Mutex};
use std::thread;

// WRONG: Mutex for a simple counter
fn count_mutex_bad() {
    let counter = Arc::new(Mutex::new(0u64));

    let handles: Vec<_> = (0..8).map(|_| {
        let counter = Arc::clone(&counter);
        thread::spawn(move || {
            for _ in 0..100_000 {
                *counter.lock().unwrap() += 1;  // Lock for every increment!
            }
        })
    }).collect();

    for h in handles { h.join().unwrap(); }
    println!("Count: {}", *counter.lock().unwrap());
}
// Each increment requires lock acquisition - massive contention
```

**Correct (atomic counter):**

```rust
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::Arc;
use std::thread;

// CORRECT: Atomic for simple counter
fn count_atomic_good() {
    let counter = Arc::new(AtomicU64::new(0));

    let handles: Vec<_> = (0..8).map(|_| {
        let counter = Arc::clone(&counter);
        thread::spawn(move || {
            for _ in 0..100_000 {
                counter.fetch_add(1, Ordering::Relaxed);  // No lock!
            }
        })
    }).collect();

    for h in handles { h.join().unwrap(); }
    println!("Count: {}", counter.load(Ordering::Relaxed));
}
// Lock-free: threads don't block each other
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::thread;

fn bench_counter(c: &mut Criterion) {
    let num_threads = 8;
    let ops_per_thread = 100_000;

    c.bench_function("mutex_counter", |b| {
        b.iter(|| {
            let counter = Arc::new(Mutex::new(0u64));
            let handles: Vec<_> = (0..num_threads).map(|_| {
                let counter = Arc::clone(&counter);
                thread::spawn(move || {
                    for _ in 0..ops_per_thread {
                        *counter.lock().unwrap() += 1;
                    }
                })
            }).collect();
            for h in handles { h.join().unwrap(); }
            black_box(*counter.lock().unwrap())
        })
    });

    c.bench_function("atomic_counter", |b| {
        b.iter(|| {
            let counter = Arc::new(AtomicU64::new(0));
            let handles: Vec<_> = (0..num_threads).map(|_| {
                let counter = Arc::clone(&counter);
                thread::spawn(move || {
                    for _ in 0..ops_per_thread {
                        counter.fetch_add(1, Ordering::Relaxed);
                    }
                })
            }).collect();
            for h in handles { h.join().unwrap(); }
            black_box(counter.load(Ordering::Relaxed))
        })
    });
}
// Typical results (8 threads, 100K ops each):
// mutex_counter:  [180 ms 190 ms 200 ms]
// atomic_counter: [8 ms 9 ms 10 ms] (20x faster!)
```

**Atomic types:**

```rust
use std::sync::atomic::*;

// Integer types
AtomicBool      // bool
AtomicI8, AtomicU8      // 8-bit
AtomicI16, AtomicU16    // 16-bit
AtomicI32, AtomicU32    // 32-bit
AtomicI64, AtomicU64    // 64-bit
AtomicIsize, AtomicUsize  // pointer-sized

// Pointer type
AtomicPtr<T>    // *mut T

// For 128-bit, use portable-atomic crate
// AtomicU128 (not in std on all platforms)
```

**Atomic operations:**

```rust
use std::sync::atomic::{AtomicU64, Ordering};

let counter = AtomicU64::new(0);

// Load (read)
let value = counter.load(Ordering::Relaxed);

// Store (write)
counter.store(42, Ordering::Relaxed);

// Fetch-and-modify (read, modify, write atomically)
let old = counter.fetch_add(1, Ordering::Relaxed);  // Returns old value
let old = counter.fetch_sub(1, Ordering::Relaxed);
let old = counter.fetch_or(mask, Ordering::Relaxed);
let old = counter.fetch_and(mask, Ordering::Relaxed);
let old = counter.fetch_xor(mask, Ordering::Relaxed);
let old = counter.fetch_max(new, Ordering::Relaxed);
let old = counter.fetch_min(new, Ordering::Relaxed);

// Swap
let old = counter.swap(new_value, Ordering::Relaxed);

// Compare-and-swap (CAS)
let result = counter.compare_exchange(
    expected,           // Value we expect
    new_value,          // Value to set if match
    Ordering::Relaxed,  // Success ordering
    Ordering::Relaxed,  // Failure ordering
);
// Returns Ok(old) if swapped, Err(actual) if not
```

**Memory orderings:**

```rust
use std::sync::atomic::Ordering;

// Relaxed - No synchronization, just atomicity
// Use for: Counters, statistics, metrics
counter.fetch_add(1, Ordering::Relaxed);

// Acquire - See all writes before the corresponding Release
// Use for: Loading data that another thread wrote
let ready = flag.load(Ordering::Acquire);

// Release - Make all previous writes visible to Acquire loads
// Use for: Storing data for another thread to read
flag.store(true, Ordering::Release);

// AcqRel - Both Acquire and Release
// Use for: CAS operations that both read and write
counter.compare_exchange(old, new, Ordering::AcqRel, Ordering::Acquire);

// SeqCst - Sequential consistency, strongest ordering
// Use for: When in doubt (but it's slower)
flag.store(true, Ordering::SeqCst);

// Rule of thumb:
// - Counters/metrics: Relaxed
// - Flag indicating data is ready: Release (store) / Acquire (load)
// - Complex lock-free algorithms: SeqCst until you understand the others
```

**Common patterns:**

```rust
// Pattern 1: Simple counter
static REQUESTS: AtomicU64 = AtomicU64::new(0);

fn handle_request() {
    REQUESTS.fetch_add(1, Ordering::Relaxed);
    // ... handle request
}

fn get_request_count() -> u64 {
    REQUESTS.load(Ordering::Relaxed)
}

// Pattern 2: Flag for shutdown
static RUNNING: AtomicBool = AtomicBool::new(true);

fn worker() {
    while RUNNING.load(Ordering::Relaxed) {
        do_work();
    }
}

fn shutdown() {
    RUNNING.store(false, Ordering::Relaxed);
}

// Pattern 3: Once initialization
use std::sync::atomic::{AtomicBool, AtomicPtr};
use std::ptr;

static INIT: AtomicBool = AtomicBool::new(false);
static DATA: AtomicPtr<ExpensiveData> = AtomicPtr::new(ptr::null_mut());

fn get_data() -> &'static ExpensiveData {
    if !INIT.load(Ordering::Acquire) {
        // First time: initialize
        let data = Box::into_raw(Box::new(ExpensiveData::compute()));
        if INIT.compare_exchange(false, true, Ordering::Release, Ordering::Acquire).is_ok() {
            DATA.store(data, Ordering::Release);
        } else {
            // Another thread won the race
            unsafe { drop(Box::from_raw(data)); }
        }
    }
    unsafe { &*DATA.load(Ordering::Acquire) }
}
// Better: Use OnceLock instead

// Pattern 4: Statistics aggregation
struct Stats {
    requests: AtomicU64,
    errors: AtomicU64,
    bytes: AtomicU64,
}

impl Stats {
    fn record(&self, bytes: u64, is_error: bool) {
        self.requests.fetch_add(1, Ordering::Relaxed);
        self.bytes.fetch_add(bytes, Ordering::Relaxed);
        if is_error {
            self.errors.fetch_add(1, Ordering::Relaxed);
        }
    }

    fn snapshot(&self) -> (u64, u64, u64) {
        // Note: Not atomic across all three!
        (
            self.requests.load(Ordering::Relaxed),
            self.errors.load(Ordering::Relaxed),
            self.bytes.load(Ordering::Relaxed),
        )
    }
}

// Pattern 5: Atomic reference counting (simplified Arc)
struct AtomicRefCount {
    count: AtomicUsize,
}

impl AtomicRefCount {
    fn increment(&self) {
        self.count.fetch_add(1, Ordering::Relaxed);
    }

    fn decrement(&self) -> bool {
        // Returns true if this was the last reference
        self.count.fetch_sub(1, Ordering::Release) == 1
    }
}
```

**When NOT to use atomics:**

```rust
// 1. Complex multi-field updates
struct User {
    name: String,
    age: u32,
}
// Can't atomically update both fields
// Use Mutex<User> instead

// 2. When you need to read-modify-write with complex logic
// WRONG: Not atomic!
let current = counter.load(Ordering::Relaxed);
if current < 100 {
    counter.store(current + 1, Ordering::Relaxed);  // Race condition!
}
// CORRECT: Use compare_exchange loop or Mutex

// 3. Variable-size data
// Atomics only work on fixed-size primitives
// String, Vec, etc. need Mutex or RwLock

// 4. When Relaxed isn't enough and you're unsure
// Use Mutex - it's always correct, easier to reason about

// 5. Compare-exchange loops with high contention
// CAS loops can spin-wait under high contention
// May be worse than Mutex
```

**Compare-exchange pattern:**

```rust
use std::sync::atomic::{AtomicU64, Ordering};

let value = AtomicU64::new(0);

// Atomic increment with maximum
fn increment_max(value: &AtomicU64, max: u64) -> Option<u64> {
    let mut current = value.load(Ordering::Relaxed);
    loop {
        if current >= max {
            return None;  // At max
        }
        match value.compare_exchange_weak(
            current,
            current + 1,
            Ordering::Relaxed,
            Ordering::Relaxed,
        ) {
            Ok(v) => return Some(v),  // Success, return old value
            Err(v) => current = v,    // Failed, retry with new current
        }
    }
}

// Note: compare_exchange_weak can spuriously fail
// Use it in loops (faster). Use compare_exchange for single attempts.
```

**Thread-local counters for ultra-high throughput:**

```rust
use std::cell::Cell;
use std::sync::atomic::{AtomicU64, Ordering};

// Global counter for final aggregation
static GLOBAL_COUNT: AtomicU64 = AtomicU64::new(0);

// Thread-local counter for hot path
thread_local! {
    static LOCAL_COUNT: Cell<u64> = Cell::new(0);
}

fn increment() {
    LOCAL_COUNT.with(|c| c.set(c.get() + 1));  // No atomic!
}

fn flush_to_global() {
    LOCAL_COUNT.with(|c| {
        let count = c.replace(0);
        GLOBAL_COUNT.fetch_add(count, Ordering::Relaxed);
    });
}

// Call flush_to_global() periodically or on thread exit
// Much faster under extreme contention
```

**Common mistakes:**

1. **Non-atomic read-modify-write**: Use `fetch_add`, not `load` then `store`
2. **Wrong ordering**: When in doubt, use `SeqCst`, then optimize
3. **Atomics for complex data**: Use Mutex for multi-field updates
4. **Forgetting CAS can fail**: Always handle `Err` case
5. **Premature optimization**: Profile first, atomics aren't always faster

**Profiling atomic contention:**

```bash
# Find atomic usage
rg "Atomic" src/

# Find potential non-atomic read-modify-write
rg "\.load\(" -A 2 src/ | grep "\.store\("

# Profile with perf (Linux)
perf record -e cache-misses ./target/release/myapp
perf report
# High cache misses on atomic variables = contention

# Use thread-sanitizer
RUSTFLAGS="-Z sanitizer=thread" cargo +nightly run
```

**References:**

- [std::sync::atomic](https://doc.rust-lang.org/std/sync/atomic/index.html)
- [Rust Atomics and Locks](https://marabos.nl/atomics/) (Mara Bos's book)
- [portable-atomic](https://docs.rs/portable-atomic/latest/portable_atomic/) (for AtomicU128)
- [Memory Ordering](https://doc.rust-lang.org/nomicon/atomics.html)
