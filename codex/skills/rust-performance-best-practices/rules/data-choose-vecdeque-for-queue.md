---
title: Use VecDeque for Queues
impact: HIGH
impactDescription: O(1) front operations vs Vec's O(n), 100-1000x faster for queue workloads
tags: data, vecdeque, queue, performance, fifo
---

## Use VecDeque for Queues

VecDeque is a double-ended queue implemented as a ring buffer. It provides O(1) push/pop at both ends, making it perfect for FIFO queues, work queues, and sliding windows. Using Vec for queue operations (push_back + remove(0) or insert(0) + pop) is O(n) and becomes catastrophically slow as the queue grows.

**Impact**: Vec vs VecDeque for queue operations:

- pop_front: Vec O(n), VecDeque O(1) - 1000x faster for 1000 elements
- push_front: Vec O(n), VecDeque O(1) - same improvement
- Memory: Both contiguous (cache-friendly), ring buffer is slightly more complex
- Push/pop back: Both O(1) amortized

**How VecDeque works (ring buffer):**

```
VecDeque internal structure:
[_, _, C, D, E, A, B, _, _]
        ↑              ↑
       tail          head

push_back(F): Write at tail, increment tail (mod capacity)
[_, _, C, D, E, A, B, F, _]
                       ↑

pop_front(): Increment head (mod capacity), return value
[_, _, _, D, E, A, B, F, _]
           ↑

No data movement! Just pointer arithmetic.

Vec approach to pop_front() (remove(0)):
[A, B, C, D, E] → [B, C, D, E, _]
 ↑               All elements shift left!

For N elements: Vec copies N-1 elements, VecDeque copies 0.
```

**Incorrect (Vec as queue):**

```rust
// WRONG: O(n) removal from front
fn process_queue(mut queue: Vec<Task>) {
    while !queue.is_empty() {
        let task = queue.remove(0);  // O(n)! Shifts all elements left
        process(task);
    }
}

// WRONG: O(n) insertion at front
fn prepend_urgent(queue: &mut Vec<Task>, task: Task) {
    queue.insert(0, task);  // O(n)! Shifts all elements right
}

// With 10,000 tasks:
// - remove(0) 10,000 times = 10,000 × 5,000 avg shifts = 50M operations
// - At ~1ns per shift = 50ms just for queue operations
```

**Correct (VecDeque):**

```rust
use std::collections::VecDeque;

// CORRECT: O(1) operations at both ends
fn process_queue(mut queue: VecDeque<Task>) {
    while let Some(task) = queue.pop_front() {  // O(1)
        process(task);
    }
}

fn prepend_urgent(queue: &mut VecDeque<Task>, task: Task) {
    queue.push_front(task);  // O(1)
}

// With 10,000 tasks:
// - pop_front 10,000 times = 10,000 O(1) operations = ~10µs
// Speedup: 5000x
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};
use std::collections::VecDeque;

fn bench_queue_operations(c: &mut Criterion) {
    let n = 1000;

    c.bench_function("vec_as_queue", |b| {
        b.iter(|| {
            let mut v: Vec<i32> = (0..n).collect();
            let mut sum = 0;
            while !v.is_empty() {
                sum += v.remove(0);  // O(n) per removal
            }
            black_box(sum)
        })
    });

    c.bench_function("vecdeque_as_queue", |b| {
        b.iter(|| {
            let mut d: VecDeque<i32> = (0..n).collect();
            let mut sum = 0;
            while let Some(x) = d.pop_front() {  // O(1) per removal
                sum += x;
            }
            black_box(sum)
        })
    });
}
// Typical results (n=1000):
// vec_as_queue:     [85 µs 89 µs 93 µs]
// vecdeque_as_queue: [0.9 µs 1.0 µs 1.1 µs] (90x faster)

// At n=10000: Vec ~8ms, VecDeque ~10µs (800x faster)
// At n=100000: Vec ~800ms, VecDeque ~100µs (8000x faster)
```

**VecDeque operations:**

```rust
use std::collections::VecDeque;

let mut deque = VecDeque::with_capacity(100);

// Both ends O(1)
deque.push_back(1);      // Add to back
deque.push_front(0);     // Add to front
deque.pop_back();        // Remove from back
deque.pop_front();       // Remove from front

// Random access O(1)
let middle = deque.get(5);        // Get reference
let middle = deque.get_mut(5);    // Get mutable reference
deque[5] = 10;                    // Index (panics if out of bounds)

// Iteration
for item in &deque { }            // In order
for item in deque.iter().rev() { } // Reverse order

// Capacity management
deque.reserve(100);               // Reserve additional capacity
deque.shrink_to_fit();            // Release excess capacity

// Conversion
let vec: Vec<_> = deque.into();   // Convert to Vec (makes contiguous)
```

**Common queue patterns:**

```rust
// Pattern 1: Work queue
use std::collections::VecDeque;

struct WorkQueue<T> {
    queue: VecDeque<T>,
    max_size: usize,
}

impl<T> WorkQueue<T> {
    fn new(max_size: usize) -> Self {
        Self {
            queue: VecDeque::with_capacity(max_size),
            max_size,
        }
    }

    fn enqueue(&mut self, item: T) -> bool {
        if self.queue.len() >= self.max_size {
            return false;
        }
        self.queue.push_back(item);
        true
    }

    fn dequeue(&mut self) -> Option<T> {
        self.queue.pop_front()
    }
}

// Pattern 2: Sliding window
fn sliding_window_sum(data: &[i32], window_size: usize) -> Vec<i32> {
    let mut results = Vec::with_capacity(data.len() - window_size + 1);
    let mut window: VecDeque<i32> = VecDeque::with_capacity(window_size);
    let mut sum = 0;

    for (i, &value) in data.iter().enumerate() {
        window.push_back(value);
        sum += value;

        if window.len() > window_size {
            sum -= window.pop_front().unwrap();
        }

        if window.len() == window_size {
            results.push(sum);
        }
    }
    results
}

// Pattern 3: BFS traversal
fn bfs(graph: &Graph, start: usize) -> Vec<usize> {
    let mut visited = vec![false; graph.len()];
    let mut queue = VecDeque::new();
    let mut order = Vec::new();

    queue.push_back(start);
    visited[start] = true;

    while let Some(node) = queue.pop_front() {
        order.push(node);
        for &neighbor in &graph[node] {
            if !visited[neighbor] {
                visited[neighbor] = true;
                queue.push_back(neighbor);
            }
        }
    }
    order
}
```

**When to use each container:**

```rust
// VecDeque: FIFO/LIFO with both ends, sliding windows
// - Queue (push_back, pop_front)
// - Deque (push/pop both ends)
// - Sliding window algorithms

// Vec: Stack, random access heavy, or push-only
// - Stack (push, pop from same end)
// - Building then iterating
// - Random access patterns

// BinaryHeap: Priority queue (not FIFO)
use std::collections::BinaryHeap;
let mut heap = BinaryHeap::new();
heap.push(3);
heap.push(1);
heap.push(2);
assert_eq!(heap.pop(), Some(3));  // Always returns largest
```

**VecDeque gotchas:**

```rust
// 1. make_contiguous() for slices
let mut deque = VecDeque::from([1, 2, 3]);
deque.push_front(0);  // Ring buffer may wrap

// Can't get single slice if wrapped:
let (front, back) = deque.as_slices();  // Two slices!

// Force contiguous for single slice:
deque.make_contiguous();
let slice: &[i32] = deque.as_slices().0;  // Now back is empty

// 2. Index discontinuity
// VecDeque[0] is logical front, not physical index 0

// 3. Drain ranges
deque.drain(..3);  // Efficient removal of range

// 4. Retain with efficient removal
deque.retain(|x| *x > 0);  // Remove all non-positive
```

**When NOT to use VecDeque:**

```rust
// 1. Stack operations only (Vec is simpler)
let mut stack = Vec::new();
stack.push(1);
stack.pop();  // Both O(1), Vec is fine

// 2. Need single contiguous slice frequently
// Vec is always contiguous, VecDeque may wrap

// 3. Very small collections
// For n < 20, Vec's remove(0) is fast enough
// Simpler code may outweigh O(n) vs O(1)

// 4. Building then reading (no queue operations)
let data: Vec<_> = iter.collect();  // Never need pop_front
```

**Common mistakes:**

1. **Using Vec::remove(0) in a loop**: Classic O(n^2) bug
2. **Not preallocating VecDeque**: Same issue as Vec
3. **Forgetting make_contiguous()**: When you need a slice
4. **Using VecDeque for stack**: Vec is simpler and equivalent

**Performance profiling:**

```bash
# Find potential Vec-as-queue issues
rg "\.remove\(0\)" src/
rg "\.insert\(0," src/

# Profile to see the shift cost
perf record -g ./target/release/my_binary
perf report  # Look for memcpy/memmove in hot paths
```

**References:**

- [VecDeque documentation](https://doc.rust-lang.org/std/collections/struct.VecDeque.html)
- [Ring buffer Wikipedia](https://en.wikipedia.org/wiki/Circular_buffer)
- [The Rust Performance Book](https://nnethercote.github.io/perf-book/data-structures.html)
