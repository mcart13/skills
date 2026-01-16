---
title: Reuse Buffers
impact: HIGH
impactDescription: Eliminates per-iteration allocations, 5-50x faster in hot loops
tags: alloc, buffer, reuse, clear, performance
---

## Reuse Buffers

In hot loops, allocating a new buffer each iteration creates massive allocator pressure. Allocator overhead dominates when the actual work is small. By declaring the buffer outside the loop and using `clear()`, you keep the allocated capacity while resetting the length to zero. This turns N allocations into 1.

**Impact**: Buffer reuse benefits:

- Allocations: N allocations reduced to 1 (or 0 with preallocation)
- Performance: 5-50x faster in allocation-heavy loops
- Memory: Lower peak memory, reduced fragmentation
- Latency: Eliminates allocator lock contention in multi-threaded code

**The allocation cost breakdown:**

```
Per-iteration allocation cost:
1. malloc() call: ~20-50ns (uncontended)
2. Memory initialization: ~1ns per byte
3. free() call: ~20-50ns
4. Cache misses from new memory: varies

For 1M iterations with 1KB buffers:
- With allocation: 1M × (50ns + 1000ns + 50ns) = 1.1 seconds in allocation overhead
- With reuse: 1 × 50ns + 1M × (clear ~10ns) = ~10ms
- Speedup: ~100x just from allocation elimination
```

**Incorrect (allocate per iteration):**

```rust
fn process_lines(lines: &[&str]) -> Vec<String> {
    let mut results = Vec::new();

    for line in lines {  // 1M lines
        let mut buf = String::new();  // ALLOCATION every iteration
        process_line(line, &mut buf);
        results.push(buf);  // buf moved, can't reuse anyway
    }

    results
}
```

**Correct (reuse buffer):**

```rust
fn process_lines(lines: &[&str]) -> Vec<String> {
    let mut results = Vec::with_capacity(lines.len());
    let mut buf = String::with_capacity(256);  // Single allocation

    for line in lines {
        buf.clear();  // Reset length to 0, KEEPS capacity
        process_line(line, &mut buf);
        results.push(buf.clone());  // Clone if you need to keep the result
    }

    results
}
```

**Even better (avoid clone when possible):**

```rust
// If you only need the result temporarily:
fn process_and_emit(lines: &[&str], mut emit: impl FnMut(&str)) {
    let mut buf = String::with_capacity(256);

    for line in lines {
        buf.clear();
        process_line(line, &mut buf);
        emit(&buf);  // Pass reference, no allocation
    }
}

// Usage:
process_and_emit(&lines, |processed| {
    println!("{}", processed);
});
```

**What clear() does vs new():**

```rust
let mut s = String::with_capacity(1000);
s.push_str("hello");
// len: 5, capacity: 1000

s.clear();
// len: 0, capacity: 1000  <-- capacity preserved!

let s2 = String::new();
// len: 0, capacity: 0  <-- starts fresh

// Same for Vec:
let mut v = Vec::with_capacity(100);
v.push(1);
v.clear();  // len: 0, capacity: 100
```

**Reusable buffer patterns:**

```rust
// Pattern 1: Read buffer for I/O
let mut read_buf = vec![0u8; 8192];
loop {
    let n = reader.read(&mut read_buf)?;
    if n == 0 { break; }
    process(&read_buf[..n]);
    // No need to clear - we overwrite and use slice
}

// Pattern 2: Working buffer for transformations
let mut work_buf = String::with_capacity(4096);
for input in inputs {
    work_buf.clear();
    transform(input, &mut work_buf);
    output.write_all(work_buf.as_bytes())?;
}

// Pattern 3: Scratch Vec for intermediate results
let mut scratch: Vec<u32> = Vec::with_capacity(1000);
for data in datasets {
    scratch.clear();
    compute_intermediates(data, &mut scratch);
    let result = aggregate(&scratch);
    results.push(result);
}
```

**Thread-local buffers for parallel code:**

```rust
use std::cell::RefCell;

thread_local! {
    static BUFFER: RefCell<String> = RefCell::new(String::with_capacity(4096));
}

fn process_parallel(items: &[Item]) {
    items.par_iter().for_each(|item| {
        BUFFER.with(|buf| {
            let mut buf = buf.borrow_mut();
            buf.clear();
            process_item(item, &mut buf);
            // Use buf...
        });
    });
}
```

**Pooled buffers for high-throughput:**

```rust
use crossbeam::queue::ArrayQueue;
use std::sync::Arc;

struct BufferPool {
    pool: ArrayQueue<Vec<u8>>,
    buffer_size: usize,
}

impl BufferPool {
    fn new(pool_size: usize, buffer_size: usize) -> Self {
        let pool = ArrayQueue::new(pool_size);
        for _ in 0..pool_size {
            let _ = pool.push(vec![0u8; buffer_size]);
        }
        Self { pool, buffer_size }
    }

    fn get(&self) -> PooledBuffer {
        let buf = self.pool.pop().unwrap_or_else(|| vec![0u8; self.buffer_size]);
        PooledBuffer { buf, pool: self }
    }
}

struct PooledBuffer<'a> {
    buf: Vec<u8>,
    pool: &'a BufferPool,
}

impl Drop for PooledBuffer<'_> {
    fn drop(&mut self) {
        let mut buf = std::mem::take(&mut self.buf);
        buf.clear();  // Reset for next user
        let _ = self.pool.pool.push(buf);  // Return to pool
    }
}
```

**When NOT to reuse buffers:**

```rust
// DON'T reuse if buffer contents must be returned
fn process_all(inputs: &[&str]) -> Vec<String> {
    let mut buf = String::new();
    inputs.iter().map(|input| {
        buf.clear();
        process(input, &mut buf);
        buf.clone()  // MUST clone to return - reuse doesn't help much here
    }).collect()
}

// BETTER: Just allocate per result when you need ownership
fn process_all(inputs: &[&str]) -> Vec<String> {
    inputs.iter().map(|input| {
        let mut result = String::with_capacity(estimate_size(input));
        process(input, &mut result);
        result
    }).collect()
}

// DON'T reuse tiny buffers (overhead of tracking > allocation cost)
for _ in 0..1000 {
    let buf: [u8; 16] = [0; 16];  // Stack allocation, no heap
    // Reusing a heap buffer for 16 bytes is slower
}
```

**Benchmarking buffer reuse:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};

fn bench_buffer_reuse(c: &mut Criterion) {
    let inputs: Vec<&str> = (0..10_000).map(|_| "hello world").collect();

    c.bench_function("allocate_each", |b| {
        b.iter(|| {
            for input in &inputs {
                let mut buf = String::new();
                buf.push_str(black_box(input));
                buf.push_str("_processed");
                black_box(&buf);
            }
        })
    });

    c.bench_function("reuse_buffer", |b| {
        b.iter(|| {
            let mut buf = String::with_capacity(64);
            for input in &inputs {
                buf.clear();
                buf.push_str(black_box(input));
                buf.push_str("_processed");
                black_box(&buf);
            }
        })
    });
}
// Typical results:
// allocate_each: [520 µs 545 µs 570 µs]
// reuse_buffer:  [85 µs 89 µs 94 µs] (6x faster)
```

**Common mistakes:**

1. **Forgetting to clear()**: Appending to previous content
2. **Cloning when not needed**: Pass references instead
3. **Buffer too small**: First iterations still reallocate
4. **Reusing across threads without sync**: Use thread_local or pools

**Profiling allocation churn:**

```bash
# Use DHAT to see allocation frequency
cargo run --release --features dhat-heap
# Look for "total blocks" vs "max blocks" ratio

# Use perf to see malloc in hot paths
perf record -g ./target/release/my_binary
perf report  # malloc/free should not dominate

# Quick check: count allocations
use std::alloc::{GlobalAlloc, System, Layout};
use std::sync::atomic::{AtomicUsize, Ordering};

static ALLOC_COUNT: AtomicUsize = AtomicUsize::new(0);

struct CountingAlloc;

unsafe impl GlobalAlloc for CountingAlloc {
    unsafe fn alloc(&self, layout: Layout) -> *mut u8 {
        ALLOC_COUNT.fetch_add(1, Ordering::Relaxed);
        System.alloc(layout)
    }
    unsafe fn dealloc(&self, ptr: *mut u8, layout: Layout) {
        System.dealloc(ptr, layout)
    }
}

#[global_allocator]
static GLOBAL: CountingAlloc = CountingAlloc;
```

**References:**

- [String::clear](https://doc.rust-lang.org/std/string/struct.String.html#method.clear)
- [Vec::clear](https://doc.rust-lang.org/std/vec/struct.Vec.html#method.clear)
- [The Rust Performance Book - Heap Allocations](https://nnethercote.github.io/perf-book/heap-allocations.html)
