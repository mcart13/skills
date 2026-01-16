---
title: Use RwLock for Read-Heavy Data
impact: HIGH
impactDescription: Allows concurrent reads, 10-100x throughput for read-heavy workloads
tags: sync, rwlock, mutex, concurrency, contention, performance
---

## Use RwLock for Read-Heavy Data

`RwLock` allows multiple concurrent readers OR one exclusive writer. For read-heavy workloads (>80% reads), this dramatically reduces contention compared to `Mutex`, which serializes all access. With 8 threads doing 90% reads, RwLock can achieve 8x the throughput of Mutex.

**Impact**: RwLock vs Mutex for read-heavy workloads:

- Mutex: One accessor at a time (serialized)
- RwLock: Many readers OR one writer (parallel reads)
- 8 threads, 90% reads: RwLock ~8x throughput
- 8 threads, 50% reads: RwLock ~2-4x throughput
- Trade-off: RwLock has higher per-operation overhead

**How RwLock works:**

```
Mutex (exclusive access only):
Time →
Thread 1: [===LOCK===][         ][===LOCK===]
Thread 2: [  wait    ][===LOCK===][  wait   ]
Thread 3: [  wait    ][  wait    ][ wait... ]
Thread 4: [  wait    ][  wait    ][ wait... ]

All operations serialized, even reads

RwLock (concurrent reads, exclusive writes):
Time →
Thread 1: [===READ===][===READ===][  wait   ][===READ===]
Thread 2: [===READ===][===READ===][  wait   ][===READ===]
Thread 3: [===READ===][  wait    ][==WRITE==][===READ===]
Thread 4: [===READ===][===READ===][  wait   ][===READ===]

Multiple readers proceed in parallel!
Writers wait for readers to finish, then get exclusive access.
```

**Incorrect (Mutex for read-heavy):**

```rust
use std::sync::{Arc, Mutex};

// WRONG: Mutex serializes all access, even reads
struct ConfigCache {
    config: Mutex<Config>,
}

impl ConfigCache {
    fn get_value(&self, key: &str) -> Option<String> {
        let config = self.config.lock().unwrap();  // Exclusive lock for read!
        config.get(key).cloned()
    }

    fn set_value(&self, key: String, value: String) {
        let mut config = self.config.lock().unwrap();
        config.insert(key, value);
    }
}
// With 8 threads doing 90% reads, only 1 thread can read at a time
```

**Correct (RwLock for read-heavy):**

```rust
use std::sync::{Arc, RwLock};

// CORRECT: RwLock allows concurrent reads
struct ConfigCache {
    config: RwLock<Config>,
}

impl ConfigCache {
    fn get_value(&self, key: &str) -> Option<String> {
        let config = self.config.read().unwrap();  // Shared read lock
        config.get(key).cloned()
    }

    fn set_value(&self, key: String, value: String) {
        let mut config = self.config.write().unwrap();  // Exclusive write lock
        config.insert(key, value);
    }
}
// With 8 threads doing 90% reads, up to 8 can read simultaneously!
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};
use std::sync::{Arc, Mutex, RwLock};
use std::thread;

fn bench_lock_types(c: &mut Criterion) {
    let num_threads = 8;
    let ops_per_thread = 10_000;
    let read_ratio = 0.9;  // 90% reads

    c.bench_function("mutex_read_heavy", |b| {
        b.iter(|| {
            let data = Arc::new(Mutex::new(vec![0u64; 100]));
            let handles: Vec<_> = (0..num_threads).map(|_| {
                let data = Arc::clone(&data);
                thread::spawn(move || {
                    for i in 0..ops_per_thread {
                        if (i as f64 / ops_per_thread as f64) < read_ratio {
                            let d = data.lock().unwrap();
                            black_box(d[0]);
                        } else {
                            let mut d = data.lock().unwrap();
                            d[0] += 1;
                        }
                    }
                })
            }).collect();
            for h in handles { h.join().unwrap(); }
        })
    });

    c.bench_function("rwlock_read_heavy", |b| {
        b.iter(|| {
            let data = Arc::new(RwLock::new(vec![0u64; 100]));
            let handles: Vec<_> = (0..num_threads).map(|_| {
                let data = Arc::clone(&data);
                thread::spawn(move || {
                    for i in 0..ops_per_thread {
                        if (i as f64 / ops_per_thread as f64) < read_ratio {
                            let d = data.read().unwrap();
                            black_box(d[0]);
                        } else {
                            let mut d = data.write().unwrap();
                            d[0] += 1;
                        }
                    }
                })
            }).collect();
            for h in handles { h.join().unwrap(); }
        })
    });
}
// Typical results (8 threads, 90% reads):
// mutex_read_heavy:  [85 ms 90 ms 95 ms]
// rwlock_read_heavy: [12 ms 13 ms 14 ms] (7x faster!)
```

**RwLock methods:**

```rust
use std::sync::RwLock;

let lock = RwLock::new(data);

// Read access (shared, non-blocking if no writer)
let guard = lock.read().unwrap();        // Blocks until no writer
let guard = lock.try_read().unwrap();    // Returns Err if would block

// Write access (exclusive)
let guard = lock.write().unwrap();       // Blocks until no readers/writers
let guard = lock.try_write().unwrap();   // Returns Err if would block

// Downgrade (Rust 1.60+, parking_lot has it)
// Write -> Read without releasing
use parking_lot::RwLock;
let mut guard = lock.write();
guard.downgrade();  // Now a read guard, others can read
```

**When to use Mutex vs RwLock:**

```rust
// Use Mutex when:
// 1. Write-heavy (>50% writes) - RwLock overhead not worth it
// 2. Locks held very briefly - contention is low anyway
// 3. Simple counter/flag - atomics are better but Mutex is simpler

// Use RwLock when:
// 1. Read-heavy (>80% reads)
// 2. Locks held longer (reads take time)
// 3. Many concurrent readers expected

// Decision flowchart:
// Read % > 80%? → RwLock
// Write % > 50%? → Mutex
// Very short lock times? → Mutex (or atomics)
// Long reads, infrequent writes? → RwLock
```

**parking_lot::RwLock (recommended):**

```rust
// parking_lot is faster and has more features than std::sync::RwLock
use parking_lot::RwLock;

let lock = RwLock::new(data);

// Same API, but:
// - No poisoning (no unwrap needed)
// - Faster under contention
// - Fair scheduling option
// - Upgradable read locks
// - Smaller (8 bytes vs 40+ bytes on Linux)

let guard = lock.read();  // No unwrap!
let guard = lock.write();

// Upgradable read lock (unique to parking_lot)
let guard = lock.upgradable_read();
// ... do reads ...
let mut guard = guard.upgrade();  // Atomically upgrade to write
*guard = new_value;

// [Cargo.toml]
// parking_lot = "0.12"
```

**Common patterns:**

```rust
// Pattern 1: Cache with infrequent updates
struct Cache<K, V> {
    data: RwLock<HashMap<K, V>>,
}

impl<K: Eq + Hash, V: Clone> Cache<K, V> {
    fn get(&self, key: &K) -> Option<V> {
        self.data.read().unwrap().get(key).cloned()
    }

    fn insert(&self, key: K, value: V) {
        self.data.write().unwrap().insert(key, value);
    }

    // Pattern: Check then write (double-checked locking)
    fn get_or_insert(&self, key: K, default: V) -> V
    where K: Clone, V: Clone
    {
        // Fast path: read lock
        if let Some(v) = self.data.read().unwrap().get(&key) {
            return v.clone();
        }

        // Slow path: write lock
        let mut data = self.data.write().unwrap();
        // Re-check (another thread might have inserted)
        data.entry(key).or_insert(default).clone()
    }
}

// Pattern 2: Config that rarely changes
static CONFIG: OnceLock<RwLock<Config>> = OnceLock::new();

fn get_config() -> &'static RwLock<Config> {
    CONFIG.get_or_init(|| RwLock::new(Config::load()))
}

fn read_setting(key: &str) -> String {
    get_config().read().unwrap().get(key)
}

fn update_config(new_config: Config) {
    *get_config().write().unwrap() = new_config;
}

// Pattern 3: Snapshot reads
fn get_snapshot(data: &RwLock<Vec<Item>>) -> Vec<Item> {
    data.read().unwrap().clone()  // Clone under read lock
}
// Other readers not blocked during the read
// Clone happens while holding lock, then lock released
```

**When NOT to use RwLock:**

```rust
// 1. Write-heavy workloads
// RwLock has ~2x overhead per operation vs Mutex
// If >50% writes, Mutex is faster

// 2. Very short critical sections
// Lock overhead dominates
struct Counter {
    // WRONG: RwLock for simple increment
    value: RwLock<u64>,
}
// CORRECT: Use atomics
struct Counter {
    value: AtomicU64,
}

// 3. When you need try_lock semantics frequently
// RwLock's try_read/try_write have edge cases

// 4. When write starvation is a concern
// std::sync::RwLock can starve writers
// Use parking_lot::RwLock with fair scheduling

// 5. Single-threaded code
// Just use RefCell
use std::cell::RefCell;
let data = RefCell::new(value);
```

**Writer starvation:**

```rust
// Problem: Continuous readers can starve writers
// Reader 1 holds lock
// Writer waits
// Reader 2 arrives, gets lock (readers don't wait for pending writers!)
// Reader 3 arrives, gets lock
// Writer still waiting...

// Solution 1: Use parking_lot with fair scheduling
use parking_lot::RwLock;

// Solution 2: Batch reads, yield periodically
fn reader_batch(lock: &RwLock<Data>) {
    for _ in 0..100 {
        let data = lock.read();
        process(&data);
        drop(data);  // Explicit release, gives writers a chance
    }
}

// Solution 3: Use read-write ratio limits
// If too many readers queued, pause new readers
```

**Common mistakes:**

1. **RwLock for write-heavy**: Use Mutex instead
2. **Holding lock during I/O**: Clone data out, release lock, then do I/O
3. **Not using parking_lot**: std RwLock is slower and has fewer features
4. **Ignoring writer starvation**: Monitor write wait times
5. **RwLock for atomics**: Simple counters should use AtomicUsize

**Profiling lock contention:**

```bash
# Find RwLock usage
rg "RwLock::" src/

# Check read/write ratio in code
rg "\.read\(\)" src/ | wc -l
rg "\.write\(\)" src/ | wc -l

# Profile with perf (Linux)
perf record -g ./target/release/myapp
perf report --symbol-filter=RwLock

# Use tracing to measure lock times
# Add timing around lock acquisition
```

**Lock timing instrumentation:**

```rust
use std::time::Instant;

fn timed_read<T>(lock: &RwLock<T>) -> impl std::ops::Deref<Target = T> + '_ {
    let start = Instant::now();
    let guard = lock.read().unwrap();
    let elapsed = start.elapsed();
    if elapsed > Duration::from_millis(1) {
        eprintln!("Slow read lock: {:?}", elapsed);
    }
    guard
}
```

**References:**

- [std::sync::RwLock](https://doc.rust-lang.org/std/sync/struct.RwLock.html)
- [parking_lot::RwLock](https://docs.rs/parking_lot/latest/parking_lot/type.RwLock.html)
- [Lock-free data structures](https://docs.rs/crossbeam/latest/crossbeam/)
