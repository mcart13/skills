---
title: Keep Lock Scope Short
impact: HIGH
impactDescription: Reduces contention 10-100x, prevents deadlocks, enables parallelism
tags: sync, lock, mutex, contention, scope, performance
---

## Keep Lock Scope Short

Lock contention is the #1 killer of concurrent performance. Every millisecond a lock is held, other threads wait. The key insight: **locks protect data, not code**. Acquire the lock, access the data, release immediately. Don't hold locks during I/O, computation, or other locks.

**Impact**: Lock scope optimization:

- Long locks: Serializes threads, kills parallelism
- Short locks: Threads proceed in parallel between brief lock windows
- 4 threads, 10ms lock: 25% utilization (serialized)
- 4 threads, 1ms lock: 90%+ utilization (mostly parallel)
- Bonus: Short locks reduce deadlock risk

**Visualizing lock contention:**

```
LONG LOCK SCOPE (holding lock during I/O):
Thread 1: [==LOCK=============I/O================UNLOCK==]
Thread 2: [wait wait wait wait wait wait wait wait wait wait]...[LOCK]
Thread 3: [wait wait wait wait wait wait wait wait wait wait wait]...
Thread 4: [wait wait wait wait wait wait wait wait wait wait wait]...

All threads blocked during I/O! Throughput: 1x

SHORT LOCK SCOPE (release before I/O):
Thread 1: [=LOCK=][I/O........]
Thread 2: [wait ][=LOCK=][I/O........]
Thread 3: [wait wait][=LOCK=][I/O........]
Thread 4: [wait wait wait][=LOCK=][I/O........]

I/O runs in parallel! Throughput: ~4x
```

**Incorrect (long lock scope):**

```rust
use std::sync::Mutex;
use std::io::Write;

// WRONG: Holding lock during I/O
fn save_with_lock_bad(cache: &Mutex<Cache>, file: &mut File) {
    let guard = cache.lock().unwrap();

    // Lock held during ALL of this:
    let data = guard.serialize();        // CPU work
    file.write_all(&data).unwrap();      // I/O - could be 100ms!
    file.sync_all().unwrap();            // More I/O!
}
// Other threads blocked for entire duration

// WRONG: Lock scope includes computation
fn compute_with_lock_bad(data: &Mutex<Vec<i32>>) -> i32 {
    let guard = data.lock().unwrap();

    // Lock held during computation
    let mut sum = 0;
    for x in guard.iter() {
        sum += expensive_computation(*x);  // Could be slow!
    }
    sum
}

// WRONG: Holding multiple locks (deadlock risk)
fn transfer_bad(from: &Mutex<Account>, to: &Mutex<Account>, amount: u64) {
    let mut from_guard = from.lock().unwrap();
    // If another thread locks `to` then `from`, DEADLOCK!
    let mut to_guard = to.lock().unwrap();

    from_guard.balance -= amount;
    to_guard.balance += amount;
}
```

**Correct (short lock scope):**

```rust
use std::sync::Mutex;
use std::io::Write;

// CORRECT: Copy out, release lock, then I/O
fn save_with_lock_good(cache: &Mutex<Cache>, file: &mut File) {
    // Short lock: just get the data
    let data = {
        let guard = cache.lock().unwrap();
        guard.serialize()  // Clone/serialize under lock
    };  // Lock released here!

    // I/O happens WITHOUT holding lock
    file.write_all(&data).unwrap();
    file.sync_all().unwrap();
}
// Other threads can access cache during I/O

// CORRECT: Copy out, then compute
fn compute_with_lock_good(data: &Mutex<Vec<i32>>) -> i32 {
    // Short lock: just clone the data
    let snapshot = data.lock().unwrap().clone();

    // Computation without lock
    snapshot.iter().map(|x| expensive_computation(*x)).sum()
}

// CORRECT: Lock ordering prevents deadlock
fn transfer_good(from: &Mutex<Account>, to: &Mutex<Account>, amount: u64) {
    // Always lock in consistent order (e.g., by address)
    let (first, second) = if std::ptr::addr_of!(*from) < std::ptr::addr_of!(*to) {
        (from, to)
    } else {
        (to, from)
    };

    let mut first_guard = first.lock().unwrap();
    let mut second_guard = second.lock().unwrap();

    // Now safe to modify
    // ... determine which is from/to and update balances
}

// BETTER: Avoid holding two locks at once
fn transfer_best(from: &Mutex<Account>, to: &Mutex<Account>, amount: u64) {
    // Lock from, debit
    {
        let mut from_guard = from.lock().unwrap();
        from_guard.balance -= amount;
    }

    // Lock to, credit
    {
        let mut to_guard = to.lock().unwrap();
        to_guard.balance += amount;
    }
}
// Note: This has atomicity trade-offs - use transactions for real transfers
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::Duration;

fn bench_lock_scope(c: &mut Criterion) {
    let num_threads = 4;
    let ops = 100;

    // Simulate I/O with sleep
    fn fake_io() { thread::sleep(Duration::from_millis(1)); }

    c.bench_function("long_lock_scope", |b| {
        b.iter(|| {
            let data = Arc::new(Mutex::new(vec![0u8; 1000]));
            let handles: Vec<_> = (0..num_threads).map(|_| {
                let data = Arc::clone(&data);
                thread::spawn(move || {
                    for _ in 0..ops {
                        let guard = data.lock().unwrap();
                        black_box(&*guard);  // Read data
                        fake_io();           // I/O while holding lock!
                    }
                })
            }).collect();
            for h in handles { h.join().unwrap(); }
        })
    });

    c.bench_function("short_lock_scope", |b| {
        b.iter(|| {
            let data = Arc::new(Mutex::new(vec![0u8; 1000]));
            let handles: Vec<_> = (0..num_threads).map(|_| {
                let data = Arc::clone(&data);
                thread::spawn(move || {
                    for _ in 0..ops {
                        let snapshot = {
                            let guard = data.lock().unwrap();
                            guard.clone()  // Clone under lock
                        };  // Lock released
                        black_box(&snapshot);
                        fake_io();  // I/O without lock
                    }
                })
            }).collect();
            for h in handles { h.join().unwrap(); }
        })
    });
}
// Typical results (4 threads, 1ms I/O per op):
// long_lock_scope:  [420 ms 430 ms 440 ms] (serialized: 4*100*1ms)
// short_lock_scope: [105 ms 110 ms 115 ms] (parallel: ~100*1ms) 4x faster!
```

**Lock scope patterns:**

```rust
// Pattern 1: Explicit scope block
let data = {
    let guard = mutex.lock().unwrap();
    guard.clone()  // Or get what you need
};  // guard dropped, lock released
// Continue without lock

// Pattern 2: drop() for explicit release
let mut guard = mutex.lock().unwrap();
guard.push(item);
drop(guard);  // Explicit release
do_other_work();  // Lock not held

// Pattern 3: Method that locks internally
impl Cache {
    fn get(&self, key: &str) -> Option<Value> {
        self.data.lock().unwrap().get(key).cloned()
        // Lock released when method returns
    }
}

// Pattern 4: Lock, extract, release, process
fn process_batch(queue: &Mutex<Vec<Job>>) {
    // Drain all jobs with brief lock
    let jobs: Vec<Job> = {
        let mut guard = queue.lock().unwrap();
        guard.drain(..).collect()
    };

    // Process without lock
    for job in jobs {
        process(job);  // Slow, but lock is free
    }
}
```

**What NOT to do under a lock:**

```rust
// NEVER do these while holding a lock:

// 1. I/O operations
{
    let guard = mutex.lock().unwrap();
    file.write_all(&data)?;  // BAD: I/O under lock
    http.send_request()?;    // BAD: Network I/O under lock
}

// 2. Blocking operations
{
    let guard = mutex.lock().unwrap();
    other_mutex.lock();      // BAD: Can deadlock
    channel.recv();          // BAD: May block forever
    thread::sleep(duration); // BAD: Blocks other threads
}

// 3. Expensive computation
{
    let guard = mutex.lock().unwrap();
    let result = expensive_hash(&data);  // BAD: Slow
    let parsed = json::parse(&text)?;    // BAD: Could be slow
}

// 4. Callbacks that might lock
{
    let guard = mutex.lock().unwrap();
    callback(&data);  // BAD if callback locks anything
}
```

**Reducing lock scope - real examples:**

```rust
// BEFORE: Long lock during serialization
fn save_state(state: &Mutex<AppState>) -> Result<()> {
    let guard = state.lock().unwrap();
    let json = serde_json::to_string(&*guard)?;
    std::fs::write("state.json", json)?;
    Ok(())
}

// AFTER: Short lock, serialize after release
fn save_state(state: &Mutex<AppState>) -> Result<()> {
    let snapshot = state.lock().unwrap().clone();
    let json = serde_json::to_string(&snapshot)?;
    std::fs::write("state.json", json)?;
    Ok(())
}

// BEFORE: Lock during iteration
fn find_user(users: &Mutex<HashMap<UserId, User>>, pred: impl Fn(&User) -> bool) -> Option<User> {
    let guard = users.lock().unwrap();
    for user in guard.values() {
        if expensive_check(user) && pred(user) {  // Slow checks under lock
            return Some(user.clone());
        }
    }
    None
}

// AFTER: Snapshot then iterate
fn find_user(users: &Mutex<HashMap<UserId, User>>, pred: impl Fn(&User) -> bool) -> Option<User> {
    let snapshot: Vec<User> = users.lock().unwrap().values().cloned().collect();
    snapshot.into_iter().find(|u| expensive_check(u) && pred(u))
}
```

**When to accept longer locks:**

```rust
// 1. When atomicity is required
fn atomic_update(data: &Mutex<Data>) {
    let mut guard = data.lock().unwrap();
    // These MUST be atomic
    guard.field_a = compute_a();
    guard.field_b = compute_b_from_a(guard.field_a);
    // Can't release lock between updates
}

// 2. When copying is more expensive than waiting
fn process_huge_data(data: &Mutex<HugeData>) {
    let guard = data.lock().unwrap();
    // If HugeData is 1GB, cloning is worse than holding lock
    process_in_place(&*guard);
}
// Consider: Is there a way to access only what you need?

// 3. When contention is low
// If lock is rarely contested, optimize for simplicity
fn rarely_contested(data: &Mutex<Data>) {
    let guard = data.lock().unwrap();
    do_everything(&*guard);
    // Fine if this path is rarely hit concurrently
}
```

**Common mistakes:**

1. **Lock during I/O**: Clone data out first
2. **Lock during callbacks**: Callbacks may lock other things
3. **Forgetting MutexGuard lifetime**: `let x = mutex.lock().unwrap().field` holds lock until semicolon
4. **Nested locks without ordering**: Leads to deadlocks
5. **Holding lock across await points**: In async code, use async-aware locks

**MutexGuard lifetime gotcha:**

```rust
// WRONG: Lock held longer than expected
let value = mutex.lock().unwrap().get_value();  // Lock held until semicolon!
do_something(value);  // Still holding lock!

// CORRECT: Explicit scope
let value = {
    mutex.lock().unwrap().get_value()
};
do_something(value);  // Lock released

// WRONG in async: Lock held across await
async fn bad(mutex: &Mutex<Data>) {
    let guard = mutex.lock().unwrap();
    some_async_fn().await;  // DANGER: Lock held across await!
}

// CORRECT in async: Release before await
async fn good(mutex: &Mutex<Data>) {
    let data = {
        mutex.lock().unwrap().clone()
    };
    some_async_fn().await;  // Safe: lock released
}
```

**Profiling lock contention:**

```bash
# Find long lock scopes
rg "\.lock\(\)" -A 10 src/  # Look for work after lock

# Find I/O under locks
rg "\.lock\(\)" -A 5 src/ | grep -E "(write|read|send|recv|sleep)"

# Find nested locks (deadlock risk)
rg "\.lock\(\)" -A 3 src/ | grep -A 3 "lock\("

# Use perf to find contention (Linux)
perf record -e sched:sched_stat_blocked ./target/release/myapp
perf report
```

**Lock contention metrics:**

```rust
use std::time::Instant;
use parking_lot::Mutex;

// Wrapper that tracks contention
struct TrackedMutex<T> {
    inner: Mutex<T>,
    wait_time: AtomicU64,
    hold_time: AtomicU64,
}

impl<T> TrackedMutex<T> {
    fn lock(&self) -> impl DerefMut<Target = T> + '_ {
        let start = Instant::now();
        let guard = self.inner.lock();
        let wait = start.elapsed();
        self.wait_time.fetch_add(wait.as_nanos() as u64, Ordering::Relaxed);
        // Return guard that tracks hold time
        TrackedGuard { guard, mutex: self, start: Instant::now() }
    }
}
// Check wait_time/hold_time ratio to find contention
```

**References:**

- [Lock contention patterns](https://doc.rust-lang.org/nomicon/races.html)
- [parking_lot benchmarks](https://github.com/Amanieu/parking_lot)
- [Deadlock prevention](https://doc.rust-lang.org/book/ch16-03-shared-state.html)
