# Rust Performance Best Practices

**Version 0.2.0**  
Codex  
January 2026

> **Note:**  
> This document is mainly for agents and LLMs to follow when maintaining,  
> generating, or refactoring Rust codebases. Humans  
> may also find it useful, but guidance here is optimized for automation  
> and consistency by AI-assisted workflows.

---

## Abstract

Performance optimization guide for Rust codebases with 41 rules across 8 categories. Emphasizes build profiles, benchmarking, allocation, data-structure choice, iteration, synchronization, I/O buffering, and safe use of low-level tools. Each rule includes examples and references to official Rust documentation.

---

## Table of Contents

1. [Build Profiles & Codegen](#1-build-profiles-codegen) — **CRITICAL**
   - 1.1 [Build with Release Profile](#11-build-with-release-profile)
   - 1.2 [Set opt-level for Release](#12-set-opt-level-for-release)
   - 1.3 [Enable LTO](#13-enable-lto)
   - 1.4 [Reduce codegen-units](#14-reduce-codegen-units)
   - 1.5 [Use panic = "abort"](#15-use-panic-abort)
   - 1.6 [Target the Deployment CPU](#16-target-the-deployment-cpu)
   - 1.7 [Use PGO for Stable Workloads](#17-use-pgo-for-stable-workloads)
   - 1.8 [Disable Incremental for Release](#18-disable-incremental-for-release)
2. [Benchmarking & Measurement](#2-benchmarking-measurement) — **HIGH**
   - 2.1 [Use cargo bench](#21-use-cargo-bench)
   - 2.2 [Benchmark in Optimized Profiles](#22-benchmark-in-optimized-profiles)
   - 2.3 [Use std::hint::black_box](#23-use-std-hint-black-box)
   - 2.4 [Avoid I/O in Microbenchmarks](#24-avoid-i-o-in-microbenchmarks)
3. [Allocation & Ownership](#3-allocation-ownership) — **HIGH**
   - 3.1 [Preallocate Vec Capacity](#31-preallocate-vec-capacity)
   - 3.2 [Preallocate String Capacity](#32-preallocate-string-capacity)
   - 3.3 [Preallocate HashMap Capacity](#33-preallocate-hashmap-capacity)
   - 3.4 [Reuse Buffers](#34-reuse-buffers)
   - 3.5 [Accept Slices in APIs](#35-accept-slices-in-apis)
   - 3.6 [Avoid Unnecessary clone](#36-avoid-unnecessary-clone)
4. [Data Structures & Layout](#4-data-structures-layout) — **MEDIUM-HIGH**
   - 4.1 [Avoid LinkedList](#41-avoid-linkedlist)
   - 4.2 [Use VecDeque for Queues](#42-use-vecdeque-for-queues)
   - 4.3 [Choose Map Type by Access Pattern](#43-choose-map-type-by-access-pattern)
   - 4.4 [Use HashMap Entry API](#44-use-hashmap-entry-api)
   - 4.5 [Use repr(transparent) for Newtypes](#45-use-repr-transparent-for-newtypes)
5. [Iteration & Algorithms](#5-iteration-algorithms) — **MEDIUM**
   - 5.1 [Avoid collect Then Loop](#51-avoid-collect-then-loop)
   - 5.2 [Use Lazy Iterator Chains](#52-use-lazy-iterator-chains)
   - 5.3 [Use any/find for Early Exit](#53-use-any-find-for-early-exit)
   - 5.4 [Use retain for In-Place Filtering](#54-use-retain-for-in-place-filtering)
   - 5.5 [Use binary_search on Sorted Slices](#55-use-binary-search-on-sorted-slices)
6. [Concurrency & Synchronization](#6-concurrency-synchronization) — **MEDIUM**
   - 6.1 [Share Ownership with Arc](#61-share-ownership-with-arc)
   - 6.2 [Use RwLock for Read-Heavy Data](#62-use-rwlock-for-read-heavy-data)
   - 6.3 [Keep Lock Scope Short](#63-keep-lock-scope-short)
   - 6.4 [Use Channels for Message Passing](#64-use-channels-for-message-passing)
   - 6.5 [Use Atomics for Counters](#65-use-atomics-for-counters)
7. [I/O & Buffering](#7-i-o-buffering) — **MEDIUM**
   - 7.1 [Use BufReader for Small Reads](#71-use-bufreader-for-small-reads)
   - 7.2 [Use BufWriter for Small Writes](#72-use-bufwriter-for-small-writes)
   - 7.3 [Flush BufWriter](#73-flush-bufwriter)
   - 7.4 [Use BufRead::read_line](#74-use-bufread-read-line)
8. [Unsafe & Low-Level](#8-unsafe-low-level) — **LOW**
   - 8.1 [Use get_unchecked Only with Proven Bounds](#81-use-get-unchecked-only-with-proven-bounds)
   - 8.2 [Use MaybeUninit for Large Buffers](#82-use-maybeuninit-for-large-buffers)
   - 8.3 [Avoid transmute When Safer Options Exist](#83-avoid-transmute-when-safer-options-exist)
   - 8.4 [Use repr(transparent) for FFI Newtypes](#84-use-repr-transparent-for-ffi-newtypes)

---

## 1. Build Profiles & Codegen

**Impact: CRITICAL**

Release profiles and codegen settings have the largest impact on runtime speed and binary size.

### 1.1 Build with Release Profile

**Impact: CRITICAL**

Release and bench profiles enable optimizations that debug builds disable.

**Incorrect (debug build):**

```bash
cargo build
```

**Correct (release build):**

```bash
cargo build --release
```

Reference: [Cargo profiles](https://doc.rust-lang.org/cargo/reference/profiles.html)

### 1.2 Set opt-level for Release

**Impact: CRITICAL**

Set `opt-level` explicitly for performance-critical builds.

**Incorrect (no optimization):**

```toml
[profile.release]
opt-level = 0
```

**Correct (opt-level 3):**

```toml
[profile.release]
opt-level = 3
```

Reference: [Cargo profiles](https://doc.rust-lang.org/cargo/reference/profiles.html)

### 1.3 Enable LTO

**Impact: CRITICAL**

Use thin or fat LTO to improve runtime at link-time cost.

**Incorrect (LTO disabled):**

```toml
[profile.release]
lto = false
```

**Correct (LTO enabled):**

```toml
[profile.release]
lto = "thin"
```

Reference: [Cargo profiles](https://doc.rust-lang.org/cargo/reference/profiles.html)

### 1.4 Reduce codegen-units

**Impact: CRITICAL**

Set `codegen-units = 1` for maximum optimization.

**Incorrect (many codegen units):**

```toml
[profile.release]
codegen-units = 16
```

**Correct (single codegen unit):**

```toml
[profile.release]
codegen-units = 1
```

Reference: [Cargo profiles](https://doc.rust-lang.org/cargo/reference/profiles.html)

### 1.5 Use panic = "abort"

**Impact: CRITICAL**

When unwinding isn't required, `panic = "abort"` yields smaller binaries.

**Incorrect (panic unwind):**

```toml
[profile.release]
panic = "unwind"
```

**Correct (panic abort):**

```toml
[profile.release]
panic = "abort"
```

Reference: [Cargo profiles](https://doc.rust-lang.org/cargo/reference/profiles.html)

### 1.6 Target the Deployment CPU

**Impact: CRITICAL**

`-C target-cpu` lets rustc use CPU-specific instructions.

**Incorrect (generic CPU):**

```toml
# .cargo/config.toml
[build]
# no rustflags
```

**Correct (native CPU):**

```toml
# .cargo/config.toml
[build]
rustflags = ["-C", "target-cpu=native"]
```

Reference: [rustc codegen options](https://doc.rust-lang.org/rustc/codegen-options/index.html)

### 1.7 Use PGO for Stable Workloads

**Impact: CRITICAL**

Use `-C profile-generate` and `-C profile-use` for PGO.

**Incorrect (no PGO):**

```bash
cargo build --release
```

**Correct (PGO enabled):**

```bash
RUSTFLAGS="-C profile-generate=./pgo" cargo build --release
```

Reference: [rustc codegen options](https://doc.rust-lang.org/rustc/codegen-options/index.html)

### 1.8 Disable Incremental for Release

**Impact: CRITICAL**

Disable incremental in release to favor runtime optimization.

**Incorrect (incremental enabled):**

```toml
[profile.release]
incremental = true
```

**Correct (incremental disabled):**

```toml
[profile.release]
incremental = false
```

Reference: [Cargo profiles](https://doc.rust-lang.org/cargo/reference/profiles.html)

## 2. Benchmarking & Measurement

**Impact: HIGH**

Accurate measurements require optimized builds and optimizer-resistant benchmarks.

### 2.1 Use cargo bench

**Impact: HIGH**

`cargo bench` builds with the bench profile and runs benchmark targets.

**Incorrect (tests for perf):**

```bash
cargo test
```

**Correct (bench harness):**

```bash
cargo bench
```

Reference: [cargo bench](https://doc.rust-lang.org/cargo/commands/cargo-bench.html)

### 2.2 Benchmark in Optimized Profiles

**Impact: HIGH**

Use the bench profile (default for cargo bench) for realistic results.

**Incorrect (dev profile):**

```bash
cargo bench --profile=dev
```

**Correct (bench profile):**

```bash
cargo bench
```

Reference: [cargo bench](https://doc.rust-lang.org/cargo/commands/cargo-bench.html)

### 2.3 Use std::hint::black_box

**Impact: HIGH**

`black_box` makes inputs/outputs opaque to the optimizer.

**Incorrect (optimized away):**

```rust
let x = compute(123);
let _ = x;
```

**Correct (black_box used):**

```rust
use std::hint::black_box;
let x = black_box(compute(123));
let _ = black_box(x);
```

Reference: [std::hint::black_box](https://doc.rust-lang.org/std/hint/fn.black_box.html)

### 2.4 Avoid I/O in Microbenchmarks

**Impact: HIGH**

Microbenchmarks should avoid I/O to measure CPU-bound work.

**Incorrect (I/O in loop):**

```rust
for _ in 0..10_000 {
    println!("{}", compute(1));
}
```

**Correct (pure computation):**

```rust
for _ in 0..10_000 {
    let _ = compute(1);
}
```

Reference: [cargo bench](https://doc.rust-lang.org/cargo/commands/cargo-bench.html)

## 3. Allocation & Ownership

**Impact: HIGH**

Preallocating and borrowing reduce allocator churn and copies.

### 3.1 Preallocate Vec Capacity

**Impact: HIGH**

Reserve capacity up front when you know the final size.

**Incorrect (push without capacity):**

```rust
let mut v = Vec::new();
for i in 0..n {
    v.push(i);
}
```

**Correct (with_capacity):**

```rust
let mut v = Vec::with_capacity(n);
for i in 0..n {
    v.push(i);
}
```

Reference: [Vec::with_capacity](https://doc.rust-lang.org/std/vec/struct.Vec.html)

### 3.2 Preallocate String Capacity

**Impact: HIGH**

Reserve space when you know approximate output size.

**Incorrect (no capacity):**

```rust
let mut s = String::new();
for part in parts {
    s.push_str(part);
}
```

**Correct (with_capacity):**

```rust
let mut s = String::with_capacity(1024);
for part in parts {
    s.push_str(part);
}
```

Reference: [String::with_capacity](https://doc.rust-lang.org/beta/std/string/struct.String.html)

### 3.3 Preallocate HashMap Capacity

**Impact: HIGH**

Reserving capacity avoids repeated growth and rehashing.

**Incorrect (default HashMap):**

```rust
let mut map = HashMap::new();
for (k, v) in items {
    map.insert(k, v);
}
```

**Correct (with_capacity):**

```rust
let mut map = HashMap::with_capacity(items.len());
for (k, v) in items {
    map.insert(k, v);
}
```

Reference: [HashMap::with_capacity](https://doc.rust-lang.org/std/collections/struct.HashMap.html)

### 3.4 Reuse Buffers

**Impact: HIGH**

Clearing buffers retains capacity and reduces allocator churn.

**Incorrect (allocate per loop):**

```rust
for line in lines {
    let mut buf = String::new();
    buf.push_str(line);
    sink(&buf);
}
```

**Correct (reuse buffer):**

```rust
let mut buf = String::with_capacity(256);
for line in lines {
    buf.clear();
    buf.push_str(line);
    sink(&buf);
}
```

Reference: [String](https://doc.rust-lang.org/beta/std/string/struct.String.html)

### 3.5 Accept Slices in APIs

**Impact: HIGH**

Slices allow callers to pass Vecs, arrays, or subslices without allocation.

**Incorrect (takes Vec):**

```rust
fn sum(v: Vec<i32>) -> i32 {
    v.iter().sum()
}
```

**Correct (takes slice):**

```rust
fn sum(v: &[i32]) -> i32 {
    v.iter().sum()
}
```

Reference: [The Rust Book](https://doc.rust-lang.org/book/)

### 3.6 Avoid Unnecessary clone

**Impact: HIGH**

Cloning allocates and copies; borrow if ownership isn't required.

**Incorrect (cloning data):**

```rust
fn name(u: &User) -> String {
    u.name.clone()
}
```

**Correct (borrowing):**

```rust
fn name(u: &User) -> &str {
    &u.name
}
```

Reference: [The Rust Book](https://doc.rust-lang.org/book/)

## 4. Data Structures & Layout

**Impact: MEDIUM-HIGH**

Choosing the right data structure often yields the largest wins. Prefer cache-friendly collections.

### 4.1 Avoid LinkedList

**Impact: MEDIUM-HIGH**

LinkedList is almost always slower and more memory-hungry than Vec/VecDeque.

**Incorrect (LinkedList):**

```rust
let mut list = LinkedList::new();
for x in data {
    list.push_back(x);
}
let sum: i32 = list.iter().sum();
```

**Correct (Vec):**

```rust
let mut v = Vec::with_capacity(data.len());
for x in data {
    v.push(x);
}
let sum: i32 = v.iter().sum();
```

Reference: [LinkedList docs](https://doc.rust-lang.org/std/collections/linked_list/index.html)

### 4.2 Use VecDeque for Queues

**Impact: MEDIUM-HIGH**

VecDeque is optimized for queue semantics with front/back operations.

**Incorrect (Vec as queue):**

```rust
let mut q: Vec<i32> = Vec::new();
q.push(1);
q.remove(0);
```

**Correct (VecDeque):**

```rust
let mut q: VecDeque<i32> = VecDeque::new();
q.push_back(1);
q.pop_front();
```

Reference: [VecDeque](https://doc.rust-lang.org/std/collections/struct.VecDeque.html)

### 4.3 Choose Map Type by Access Pattern

**Impact: MEDIUM-HIGH**

Rust collections document the costs for HashMap and BTreeMap; pick by access pattern.

**Incorrect (sort keys every time):**

```rust
let mut h = HashMap::new();
for (k, v) in items { h.insert(k, v); }
let mut keys: Vec<_> = h.keys().cloned().collect();
keys.sort();
for k in keys { use_val(&h[&k]); }
```

**Correct (use BTreeMap):**

```rust
let mut b = BTreeMap::new();
for (k, v) in items { b.insert(k, v); }
for (_k, v) in b.iter() { use_val(v); }
```

Reference: [Collections performance](https://doc.rust-lang.org/std/collections/index.html)

### 4.4 Use HashMap Entry API

**Impact: MEDIUM-HIGH**

The Entry API updates or inserts in a single lookup.

**Incorrect (double lookup):**

```rust
if map.contains_key(&k) {
    *map.get_mut(&k).unwrap() += 1;
} else {
    map.insert(k, 1);
}
```

**Correct (entry API):**

```rust
*map.entry(k).or_insert(0) += 1;
```

Reference: [HashMap::entry](https://doc.rust-lang.org/std/collections/struct.HashMap.html)

### 4.5 Use repr(transparent) for Newtypes

**Impact: MEDIUM-HIGH**

repr(transparent) guarantees the same ABI/layout as the single field.

**Incorrect (layout unspecified):**

```rust
struct Bytes(Vec<u8>);
```

**Correct (transparent layout):**

```rust
#[repr(transparent)]
struct Bytes(Vec<u8>);
```

Reference: [Rustonomicon repr(transparent)](https://doc.rust-lang.org/nomicon/other-reprs.html)

## 5. Iteration & Algorithms

**Impact: MEDIUM**

Iterator pipelines are lazy and avoid intermediate allocations when used directly.

### 5.1 Avoid collect Then Loop

**Impact: MEDIUM**

Use iterator chains directly where possible.

**Incorrect (collect then loop):**

```rust
let tmp: Vec<_> = items.iter().map(process).collect();
for item in tmp {
    sink(item);
}
```

**Correct (single-pass iterator):**

```rust
for item in items.iter().map(process) {
    sink(item);
}
```

Reference: [Rust iterators](https://doc.rust-lang.org/book/ch13-02-iterators.html)

### 5.2 Use Lazy Iterator Chains

**Impact: MEDIUM**

Chaining map/filter keeps processing lazy and single-pass.

**Incorrect (intermediate Vec):**

```rust
let tmp: Vec<_> = items.iter().map(process).collect();
let out: Vec<_> = tmp.into_iter().filter(ok).collect();
```

**Correct (chained iterator):**

```rust
let out: Vec<_> = items.iter().map(process).filter(ok).collect();
```

Reference: [Rust iterators](https://doc.rust-lang.org/book/ch13-02-iterators.html)

### 5.3 Use any/find for Early Exit

**Impact: MEDIUM**

Iterator helpers communicate intent and stop early.

**Incorrect (manual loop):**

```rust
let mut found = false;
for item in &items {
    if predicate(item) {
        found = true;
        break;
    }
}
```

**Correct (any/find):**

```rust
let found = items.iter().any(predicate);
```

Reference: [Rust iterators](https://doc.rust-lang.org/book/ch13-02-iterators.html)

### 5.4 Use retain for In-Place Filtering

**Impact: MEDIUM**

`retain` filters a Vec in place without allocating a new vector.

**Incorrect (allocate new Vec):**

```rust
let mut out = Vec::new();
for x in v {
    if x % 2 == 0 { out.push(x); }
}
v = out;
```

**Correct (retain in place):**

```rust
v.retain(|x| *x % 2 == 0);
```

Reference: [Vec::retain](https://doc.rust-lang.org/std/vec/struct.Vec.html)

### 5.5 Use binary_search on Sorted Slices

**Impact: MEDIUM**

Use `binary_search` on sorted slices instead of linear scans.

**Incorrect (linear scan):**

```rust
let mut found = false;
for x in &v {
    if *x == target { found = true; break; }
}
```

**Correct (binary search):**

```rust
let found = v.binary_search(&target).is_ok();
```

Reference: [Vec::binary_search](https://doc.rust-lang.org/std/vec/struct.Vec.html)

## 6. Concurrency & Synchronization

**Impact: MEDIUM**

Synchronization choices affect contention and throughput. Use the right primitives and keep critical sections short.

### 6.1 Share Ownership with Arc

**Impact: MEDIUM**

Use `Arc` to share data between threads without copying it.

**Incorrect (move into thread):**

```rust
let data = Data::new();
thread::spawn(move || use_data(data));
```

**Correct (Arc clone):**

```rust
let data = Arc::new(Data::new());
let d = Arc::clone(&data);
thread::spawn(move || use_data(d));
```

Reference: [std::sync](https://doc.rust-lang.org/std/sync/index.html)

### 6.2 Use RwLock for Read-Heavy Data

**Impact: MEDIUM**

Read-heavy workloads benefit from `RwLock` to reduce contention.

**Incorrect (exclusive lock):**

```rust
let len = data.lock().unwrap().len();
```

**Correct (read lock):**

```rust
let len = data.read().unwrap().len();
```

Reference: [std::sync](https://doc.rust-lang.org/std/sync/index.html)

### 6.3 Keep Lock Scope Short

**Impact: MEDIUM**

Acquire locks only when needed and release quickly.

**Incorrect (long lock scope):**

```rust
let mut guard = cache.lock().unwrap();
for item in items {
    guard.insert(item.id, item);
}
expensive_io();
```

**Correct (short lock scope):**

```rust
{
    let mut guard = cache.lock().unwrap();
    for item in items {
        guard.insert(item.id, item);
    }
}
expensive_io();
```

Reference: [std::sync](https://doc.rust-lang.org/std/sync/index.html)

### 6.4 Use Channels for Message Passing

**Impact: MEDIUM**

Message passing can simplify concurrency and avoid shared mutation.

**Incorrect (shared mutable state):**

```rust
let shared = Arc::new(Mutex::new(Vec::new()));
// multiple threads push into shared Vec
```

**Correct (message passing):**

```rust
let (tx, rx) = std::sync::mpsc::channel();
// threads send items via tx
```

Reference: [std::sync](https://doc.rust-lang.org/std/sync/index.html)

### 6.5 Use Atomics for Counters

**Impact: MEDIUM**

Use `AtomicUsize` for hot counters instead of a mutex.

**Incorrect (mutex counter):**

```rust
let count = Mutex::new(0);
*count.lock().unwrap() += 1;
```

**Correct (atomic counter):**

```rust
let count = AtomicUsize::new(0);
count.fetch_add(1, Ordering::Relaxed);
```

Reference: [std::sync](https://doc.rust-lang.org/std/sync/index.html)

## 7. I/O & Buffering

**Impact: MEDIUM**

Small I/O operations are expensive; use buffering and batch reads/writes.

### 7.1 Use BufReader for Small Reads

**Impact: MEDIUM**

Wrap reads with `BufReader` when reading small chunks.

**Incorrect (unbuffered reads):**

```rust
let mut f = File::open(path)?;
let mut buf = [0u8; 1];
while f.read(&mut buf)? != 0 { }
```

**Correct (BufReader):**

```rust
let f = File::open(path)?;
let mut r = BufReader::new(f);
let mut line = String::new();
while r.read_line(&mut line)? != 0 {
    line.clear();
}
```

Reference: [BufRead](https://doc.rust-lang.org/std/io/trait.BufRead.html)

### 7.2 Use BufWriter for Small Writes

**Impact: MEDIUM**

Buffered writes reduce syscalls and improve throughput.

**Incorrect (unbuffered writes):**

```rust
let mut f = File::create(path)?;
for line in lines {
    writeln!(f, "{}", line)?;
}
```

**Correct (BufWriter):**

```rust
let f = File::create(path)?;
let mut w = BufWriter::new(f);
for line in lines {
    writeln!(w, "{}", line)?;
}
w.flush()?;
```

Reference: [BufWriter](https://doc.rust-lang.org/std/io/struct.BufWriter.html)

### 7.3 Flush BufWriter

**Impact: MEDIUM**

BufWriter may keep data in memory until flushed.

**Incorrect (missing flush):**

```rust
let mut w = BufWriter::new(file);
w.write_all(data)?;
```

**Correct (explicit flush):**

```rust
let mut w = BufWriter::new(file);
w.write_all(data)?;
w.flush()?;
```

Reference: [BufWriter](https://doc.rust-lang.org/std/io/struct.BufWriter.html)

### 7.4 Use BufRead::read_line

**Impact: MEDIUM**

`BufRead::read_line` relies on internal buffering for efficiency.

**Incorrect (read byte-by-byte):**

```rust
let mut f = File::open(path)?;
let mut buf = [0u8; 1];
while f.read(&mut buf)? != 0 { }
```

**Correct (read_line):**

```rust
let mut r = BufReader::new(File::open(path)?);
let mut line = String::new();
r.read_line(&mut line)?;
```

Reference: [BufRead](https://doc.rust-lang.org/std/io/trait.BufRead.html)

## 8. Unsafe & Low-Level

**Impact: LOW**

Unsafe tools can unlock performance but must preserve invariants and safety.

### 8.1 Use get_unchecked Only with Proven Bounds

**Impact: LOW**

`get_unchecked` is unsafe and requires proof of bounds.

**Incorrect (unchecked without proof):**

```rust
unsafe { total += *slice.get_unchecked(i); }
```

**Correct (bounds proven):**

```rust
if i < slice.len() {
    unsafe { total += *slice.get_unchecked(i); }
}
```

Reference: [slice docs](https://doc.rust-lang.org/std/primitive.slice.html)

### 8.2 Use MaybeUninit for Large Buffers

**Impact: LOW**

MaybeUninit allows deferred initialization for performance.

**Incorrect (eager zeroing):**

```rust
let mut buf = vec![0u8; size];
```

**Correct (MaybeUninit buffer):**

```rust
let mut buf: Vec<MaybeUninit<u8>> = Vec::with_capacity(size);
unsafe { buf.set_len(size); }
```

Reference: [MaybeUninit](https://doc.rust-lang.org/std/mem/union.MaybeUninit.html)

### 8.3 Avoid transmute When Safer Options Exist

**Impact: LOW**

transmute is extremely unsafe; prefer well-defined conversions.

**Incorrect (transmute):**

```rust
let bytes: [u8; 4] = unsafe { std::mem::transmute(val) };
```

**Correct (explicit conversion):**

```rust
let bytes = val.to_ne_bytes();
```

Reference: [The Rust Book](https://doc.rust-lang.org/book/)

### 8.4 Use repr(transparent) for FFI Newtypes

**Impact: LOW**

repr(transparent) ensures wrapper layout matches the inner field.

**Incorrect (layout unspecified):**

```rust
struct FfiInt(i32);
```

**Correct (transparent repr):**

```rust
#[repr(transparent)]
struct FfiInt(i32);
```

Reference: [Rustonomicon repr(transparent)](https://doc.rust-lang.org/nomicon/other-reprs.html)
