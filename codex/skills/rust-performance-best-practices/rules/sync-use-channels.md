---
title: Use Channels for Message Passing
impact: MEDIUM
impactDescription: Eliminates shared mutable state, simplifies concurrency, prevents data races
tags: sync, channels, mpsc, crossbeam, message-passing, performance
---

## Use Channels for Message Passing

Channels enable communication between threads without shared mutable state. Instead of locking a shared `Vec<Message>` to push/pop messages, threads send via channels. This eliminates lock contention, prevents data races at compile time, and often produces cleaner, more maintainable concurrent code.

**Impact**: Channels vs shared state:

- Lock contention: None (no locks!)
- Data races: Impossible (ownership transfer)
- Code clarity: Clear producer/consumer pattern
- Performance: Varies - channels have overhead but avoid contention
- Trade-off: Ownership moves to receiver

**How channels work:**

```
Shared Mutex approach:
┌──────────┐     ┌─────────────────────┐     ┌──────────┐
│ Thread A │────→│ Mutex<Vec<Message>> │←────│ Thread B │
└──────────┘     │    LOCK/UNLOCK      │     └──────────┘
                 │    CONTENTION!      │
                 └─────────────────────┘

Channel approach:
┌──────────┐     ┌─────────────────────┐     ┌──────────┐
│ Producer │────→│      Channel        │────→│ Consumer │
└──────────┘     │  tx ──────────→ rx  │     └──────────┘
                 │    No locks!        │
                 └─────────────────────┘

Ownership flows from producer to consumer
No shared mutable state, no locks, no contention
```

**Incorrect (shared mutable state):**

```rust
use std::sync::{Arc, Mutex};
use std::thread;

// WRONG: Shared Vec with mutex
fn producer_consumer_bad() {
    let queue = Arc::new(Mutex::new(Vec::new()));

    // Producer
    let q = Arc::clone(&queue);
    let producer = thread::spawn(move || {
        for i in 0..1000 {
            q.lock().unwrap().push(i);  // Lock for every push!
        }
    });

    // Consumer
    let q = Arc::clone(&queue);
    let consumer = thread::spawn(move || {
        let mut count = 0;
        while count < 1000 {
            let mut guard = q.lock().unwrap();  // Lock for every pop!
            if let Some(_) = guard.pop() {
                count += 1;
            }
        }
    });

    producer.join().unwrap();
    consumer.join().unwrap();
}
// Lots of lock contention between producer and consumer
```

**Correct (channel-based):**

```rust
use std::sync::mpsc;
use std::thread;

// CORRECT: Channel for producer-consumer
fn producer_consumer_good() {
    let (tx, rx) = mpsc::channel();

    // Producer
    let producer = thread::spawn(move || {
        for i in 0..1000 {
            tx.send(i).unwrap();  // No locks!
        }
    });

    // Consumer
    let consumer = thread::spawn(move || {
        for msg in rx {  // Receives until channel closes
            process(msg);
        }
    });

    producer.join().unwrap();
    consumer.join().unwrap();
}
// No lock contention - producer and consumer work independently
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};
use std::sync::{mpsc, Arc, Mutex};
use std::thread;

fn bench_channels_vs_mutex(c: &mut Criterion) {
    let message_count = 100_000;

    c.bench_function("mutex_queue", |b| {
        b.iter(|| {
            let queue = Arc::new(Mutex::new(Vec::with_capacity(message_count)));

            let q = Arc::clone(&queue);
            let producer = thread::spawn(move || {
                for i in 0..message_count {
                    q.lock().unwrap().push(i);
                }
            });

            let q = Arc::clone(&queue);
            let consumer = thread::spawn(move || {
                let mut received = 0;
                while received < message_count {
                    let mut guard = q.lock().unwrap();
                    while let Some(v) = guard.pop() {
                        black_box(v);
                        received += 1;
                    }
                }
            });

            producer.join().unwrap();
            consumer.join().unwrap();
        })
    });

    c.bench_function("channel_queue", |b| {
        b.iter(|| {
            let (tx, rx) = mpsc::channel();

            let producer = thread::spawn(move || {
                for i in 0..message_count {
                    tx.send(i).unwrap();
                }
            });

            let consumer = thread::spawn(move || {
                for msg in rx {
                    black_box(msg);
                }
            });

            producer.join().unwrap();
            consumer.join().unwrap();
        })
    });
}
// Typical results (100K messages):
// mutex_queue:   [45 ms 48 ms 51 ms]
// channel_queue: [12 ms 13 ms 14 ms] (3-4x faster!)
```

**Channel types:**

```rust
// std::sync::mpsc - Multi-producer, single-consumer
use std::sync::mpsc;

// Unbounded channel (can grow indefinitely)
let (tx, rx) = mpsc::channel();
tx.send(value).unwrap();
let value = rx.recv().unwrap();

// Bounded channel (sync_channel, blocks when full)
let (tx, rx) = mpsc::sync_channel(100);  // Buffer 100 messages
tx.send(value).unwrap();  // Blocks if buffer full

// Clone sender for multiple producers
let tx2 = tx.clone();

// crossbeam-channel - More features, often faster
use crossbeam_channel::{bounded, unbounded, select};

let (tx, rx) = unbounded();  // Like mpsc::channel
let (tx, rx) = bounded(100);  // Like sync_channel

// Multi-consumer (crossbeam only!)
let rx2 = rx.clone();  // Both can receive!

// Select from multiple channels
select! {
    recv(rx1) -> msg => handle_type1(msg),
    recv(rx2) -> msg => handle_type2(msg),
    default => handle_timeout(),
}
```

**Common patterns:**

```rust
// Pattern 1: Fan-out (one producer, many consumers)
use crossbeam_channel::unbounded;

let (tx, rx) = unbounded();

// Multiple consumer threads
for _ in 0..4 {
    let rx = rx.clone();  // crossbeam allows cloning receiver
    thread::spawn(move || {
        for msg in rx {
            process(msg);
        }
    });
}

// Producer sends to all
for item in work_items {
    tx.send(item).unwrap();  // Workers compete for messages
}

// Pattern 2: Fan-in (many producers, one consumer)
use std::sync::mpsc;

let (tx, rx) = mpsc::channel();

for i in 0..4 {
    let tx = tx.clone();  // Multiple senders
    thread::spawn(move || {
        for result in compute_results(i) {
            tx.send(result).unwrap();
        }
    });
}
drop(tx);  // Drop original so channel closes when all clones done

for result in rx {  // Single consumer receives all
    aggregate(result);
}

// Pattern 3: Request-response (bi-directional)
struct Request {
    data: Data,
    response_tx: mpsc::Sender<Response>,
}

let (request_tx, request_rx) = mpsc::channel();

// Worker thread
thread::spawn(move || {
    for req in request_rx {
        let result = process(req.data);
        req.response_tx.send(result).unwrap();
    }
});

// Client
let (response_tx, response_rx) = mpsc::channel();
request_tx.send(Request { data, response_tx }).unwrap();
let response = response_rx.recv().unwrap();

// Pattern 4: Async notification
let (tx, rx) = mpsc::channel();

// Background thread notifies on events
thread::spawn(move || {
    loop {
        if let Some(event) = poll_events() {
            tx.send(event).unwrap();
        }
    }
});

// Main thread handles events when ready
loop {
    while let Ok(event) = rx.try_recv() {
        handle_event(event);
    }
    do_other_work();
}
```

**When to use channels vs shared state:**

```rust
// USE CHANNELS when:
// 1. Producer-consumer patterns
// 2. Work distribution (thread pool)
// 3. Event notification
// 4. Pipeline processing
// 5. When you want to transfer ownership

// USE SHARED STATE (Mutex/RwLock) when:
// 1. Random access to shared data
// 2. Multiple threads need to read same data
// 3. Data stays in place, threads access it
// 4. Ownership can't/shouldn't transfer

// Example: Cache
// WRONG: Channel for cache
// Every lookup would need send-receive round trip

// CORRECT: RwLock for cache
let cache = Arc::new(RwLock::new(HashMap::new()));
// Multiple threads can read cache concurrently
```

**Performance considerations:**

```rust
// 1. Bounded vs unbounded
// Unbounded: Can cause memory issues if producer faster than consumer
// Bounded: Provides backpressure, limits memory

// 2. Channel size for bounded
let (tx, rx) = crossbeam_channel::bounded(capacity);
// Too small: Producer blocks frequently
// Too large: High memory, delayed backpressure
// Rule of thumb: 2-10x expected processing batch size

// 3. Batching for high throughput
// SLOW: Send items one by one
for item in items {
    tx.send(item).unwrap();  // Overhead per item
}

// FAST: Send batches
let batch: Vec<_> = items.collect();
tx.send(batch).unwrap();  // One send for many items

// 4. Try operations for non-blocking
match tx.try_send(value) {
    Ok(()) => { /* sent */ }
    Err(TrySendError::Full(v)) => { /* buffer full, handle v */ }
    Err(TrySendError::Disconnected(v)) => { /* receiver dropped */ }
}
```

**When NOT to use channels:**

```rust
// 1. Shared read-only data
// Channels would require copying data to each consumer
let config = Arc::new(Config::load());  // Just share via Arc

// 2. In-place updates
// Can't update data "in channel" - ownership transfers
let data = Arc::new(RwLock::new(Data::new()));

// 3. When you need random access
// Channels are queues, not random access structures
let cache = Arc::new(RwLock::new(HashMap::new()));

// 4. High-frequency, low-latency updates
// Channel overhead may be higher than spin-lock
use std::sync::atomic::AtomicU64;
let counter = AtomicU64::new(0);

// 5. Simple synchronization
// Channels are overkill for just waiting
use std::sync::Barrier;
let barrier = Arc::new(Barrier::new(num_threads));
```

**crossbeam vs std::sync::mpsc:**

```rust
// crossbeam-channel advantages:
// - Multi-consumer (clone receiver)
// - select! macro for multiple channels
// - Zero-capacity channels (rendezvous)
// - Generally faster, especially under contention
// - try_recv doesn't block

// std::sync::mpsc advantages:
// - No dependencies
// - Simpler API if you don't need features
// - Good enough for simple producer-consumer

// Recommendation: Use crossbeam-channel for anything non-trivial
// [Cargo.toml]
// crossbeam-channel = "0.5"
```

**Common mistakes:**

1. **Forgetting to drop sender**: Channel won't close until all senders dropped
2. **Unbounded channel memory**: Producer faster than consumer = OOM
3. **Channel for shared cache**: Wrong pattern, use RwLock
4. **Sending large data**: Consider Arc<T> instead of T
5. **Blocking in async**: Use async channels (tokio::sync::mpsc)

**Profiling channel performance:**

```bash
# Find channel usage
rg "mpsc::channel\|crossbeam_channel" src/

# Check for unbounded channels
rg "mpsc::channel\(\)" src/  # Unbounded
rg "unbounded\(\)" src/

# Find potential backpressure issues
rg "\.send\(" src/ | wc -l  # Compare to recv count

# Profile with tracing
# Add metrics around send/recv latency
```

**References:**

- [std::sync::mpsc](https://doc.rust-lang.org/std/sync/mpsc/index.html)
- [crossbeam-channel](https://docs.rs/crossbeam-channel/latest/crossbeam_channel/)
- [tokio::sync::mpsc](https://docs.rs/tokio/latest/tokio/sync/mpsc/index.html) (for async)
- [Rust Book - Message Passing](https://doc.rust-lang.org/book/ch16-02-message-passing.html)
