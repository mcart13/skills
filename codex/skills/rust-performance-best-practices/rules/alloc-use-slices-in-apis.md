---
title: Accept Slices in APIs
impact: HIGH
impactDescription: Enables zero-copy calls, eliminates forced allocations at API boundaries
tags: alloc, slice, api, generics, performance, flexibility
---

## Accept Slices in APIs

Functions that take `Vec<T>` or `String` force callers to allocate even when they already have the data in a compatible form. By accepting `&[T]` or `&str`, you allow callers to pass Vec, arrays, slices, or subslices without allocation. This is a cornerstone of Rust API design that prevents allocations at API boundaries.

**Impact**: Slice-based APIs:

- Zero allocations for callers who already have compatible data
- Enables passing array literals, Vec references, subslices
- Reduces API surface (one function handles all contiguous sequences)
- Better composability with other APIs

**The allocation cost at API boundaries:**

```rust
// Taking Vec forces allocation
fn process(data: Vec<i32>) { ... }

let arr = [1, 2, 3, 4, 5];       // Stack array
process(arr.to_vec());           // FORCED ALLOCATION to call

let v = vec![1, 2, 3, 4, 5];     // Already a Vec
process(v);                       // Moved, can't use v anymore

let v = vec![1, 2, 3, 4, 5];
process(v.clone());              // CLONE ALLOCATION to keep v

// Taking slice: zero allocations
fn process(data: &[i32]) { ... }

let arr = [1, 2, 3, 4, 5];
process(&arr);                   // No allocation, passes pointer

let v = vec![1, 2, 3, 4, 5];
process(&v);                     // No allocation, passes pointer

process(&v[1..4]);               // No allocation, subslice
```

**Incorrect (taking owned types):**

```rust
// WRONG: Forces allocation or move
fn sum(v: Vec<i32>) -> i32 {
    v.iter().sum()
}

fn count_words(s: String) -> usize {
    s.split_whitespace().count()
}

// Callers must allocate:
let arr = [1, 2, 3];
let total = sum(arr.to_vec());  // Unnecessary allocation

let text = "hello world";
let count = count_words(text.to_string());  // Unnecessary allocation
```

**Correct (accepting slices):**

```rust
// CORRECT: Accepts any contiguous sequence
fn sum(v: &[i32]) -> i32 {
    v.iter().sum()
}

fn count_words(s: &str) -> usize {
    s.split_whitespace().count()
}

// Callers pass references:
let arr = [1, 2, 3];
let total = sum(&arr);          // No allocation

let vec = vec![1, 2, 3];
let total = sum(&vec);          // No allocation

let text = "hello world";
let count = count_words(text);  // No allocation (str literal)

let string = String::from("hello world");
let count = count_words(&string);  // No allocation
```

**The flexibility hierarchy:**

```rust
// Most flexible -> Least flexible

// 1. &[T] - accepts Vec, array, slice, subslice
fn process(data: &[i32]) { }
process(&vec![1, 2, 3]);
process(&[1, 2, 3]);
process(&array[1..3]);

// 2. impl AsRef<[T]> - accepts anything convertible
fn process(data: impl AsRef<[i32]>) {
    let data = data.as_ref();
}
process(vec![1, 2, 3]);  // Vec implements AsRef<[T]>
process([1, 2, 3]);      // Array implements AsRef<[T]>

// 3. &Vec<T> - only accepts Vec reference (too restrictive)
fn process(data: &Vec<i32>) { }  // DON'T DO THIS

// 4. Vec<T> - requires owned Vec (most restrictive)
fn process(data: Vec<i32>) { }  // Only when you need ownership
```

**When to use each pattern:**

```rust
// &[T]: Default choice for read-only access
fn analyze(data: &[u8]) -> Stats { ... }

// &mut [T]: When you need to modify in-place
fn sort_and_dedup(data: &mut [i32]) { ... }

// impl AsRef<[T]>: When you want ergonomic API for multiple types
fn write_all(data: impl AsRef<[u8]>) -> io::Result<()> {
    let bytes = data.as_ref();
    // ...
}
// Callers can pass: &[u8], Vec<u8>, &Vec<u8>, [u8; N], &str, String, etc.

// impl Into<Vec<T>>: When you WILL need ownership
fn take_ownership(data: impl Into<Vec<i32>>) {
    let owned: Vec<i32> = data.into();
    // Store owned somewhere
}

// Vec<T>: When you need ownership and want explicit API
fn consume(data: Vec<i32>) {
    // Clearly communicates: I'm taking this
}
```

**String equivalents:**

```rust
// &str: Default for string parameters
fn greet(name: &str) {
    println!("Hello, {}!", name);
}
greet("Alice");           // &str literal
greet(&String::from("Bob"));  // &String coerces to &str

// impl AsRef<str>: Ergonomic for multiple string types
fn log(message: impl AsRef<str>) {
    eprintln!("[LOG] {}", message.as_ref());
}
log("literal");
log(String::from("owned"));
log(&some_string);

// &String: DON'T DO THIS - less flexible than &str
fn bad(s: &String) { }  // Can't accept &str

// String: When you need ownership
fn take_name(name: String) -> User {
    User { name }  // Stored, need ownership
}
```

**Returning owned vs borrowed:**

```rust
// Return &str when the data outlives the call
fn get_name(&self) -> &str {
    &self.name
}

// Return String when you create new data
fn format_name(&self) -> String {
    format!("{} {}", self.first, self.last)
}

// Return Cow for mixed cases
use std::borrow::Cow;

fn normalize(s: &str) -> Cow<'_, str> {
    if s.chars().all(|c| c.is_ascii_lowercase()) {
        Cow::Borrowed(s)  // Already normalized, no allocation
    } else {
        Cow::Owned(s.to_lowercase())  // Needs work, allocate
    }
}
```

**Iterator parameters for maximum flexibility:**

```rust
// Even more flexible than slices: accept any iterator
fn sum_all(items: impl IntoIterator<Item = i32>) -> i32 {
    items.into_iter().sum()
}

sum_all([1, 2, 3]);           // Array
sum_all(vec![1, 2, 3]);       // Vec
sum_all(1..=10);              // Range
sum_all(some_iter.filter(|x| x > 0));  // Any iterator

// For references:
fn process_all<'a>(items: impl IntoIterator<Item = &'a str>) {
    for item in items {
        // ...
    }
}
```

**Common API patterns:**

```rust
// Pattern 1: Builder with slice
struct QueryBuilder {
    columns: Vec<String>,
}

impl QueryBuilder {
    // Accept slice of anything convertible to String
    fn columns(mut self, cols: &[impl AsRef<str>]) -> Self {
        self.columns = cols.iter().map(|s| s.as_ref().to_string()).collect();
        self
    }
}

// Pattern 2: Function taking optional slice
fn process(data: &[u8], extra: Option<&[u8]>) {
    // Common for main data + optional context
}

// Pattern 3: Generic over array size
fn fixed_process<const N: usize>(data: &[u8; N]) {
    // When you need compile-time size guarantee
}

// Pattern 4: Slice of slices
fn process_batches(batches: &[&[u8]]) {
    for batch in batches {
        process_one(batch);
    }
}
```

**Performance comparison:**

```rust
use criterion::{black_box, Criterion};

fn bench_api_styles(c: &mut Criterion) {
    let data: Vec<i32> = (0..10_000).collect();

    c.bench_function("takes_vec", |b| {
        b.iter(|| {
            fn sum(v: Vec<i32>) -> i32 { v.iter().sum() }
            sum(black_box(data.clone()))  // Must clone!
        })
    });

    c.bench_function("takes_slice", |b| {
        b.iter(|| {
            fn sum(v: &[i32]) -> i32 { v.iter().sum() }
            sum(black_box(&data))  // No allocation
        })
    });
}
// Typical results:
// takes_vec:   [15.2 µs 16.1 µs 17.0 µs] (includes clone)
// takes_slice: [4.8 µs 5.1 µs 5.3 µs] (pure computation)
```

**When you DO need owned types:**

```rust
// 1. Storing in a struct
struct User {
    name: String,  // Must own the name
}

impl User {
    fn new(name: impl Into<String>) -> Self {
        Self { name: name.into() }
    }
}

// 2. Sending to another thread
fn spawn_with_data(data: Vec<u8>) {
    std::thread::spawn(move || {
        process(&data);  // data must be 'static
    });
}

// 3. Returning from function that creates data
fn generate() -> Vec<i32> {
    (0..100).collect()  // Created here, must return owned
}

// 4. API that will modify and keep the modification
fn sort_and_store(mut data: Vec<i32>) -> SortedData {
    data.sort();
    SortedData { data }
}
```

**Common mistakes:**

1. **Taking &Vec<T> instead of &[T]**: Less flexible, no benefit
2. **Taking &String instead of &str**: Same issue
3. **Forcing allocation when reading**: Take slices for read-only access
4. **Not using Into for owned parameters**: Reduces flexibility

**Lint to catch this:**

```toml
# Cargo.toml or .cargo/config.toml
[lints.clippy]
ptr_arg = "warn"  # Warns on &Vec<T> and &String parameters
```

```bash
# Run clippy to find these issues
cargo clippy -- -W clippy::ptr_arg
```

**References:**

- [Rust API Guidelines - Flexibility](https://rust-lang.github.io/api-guidelines/flexibility.html)
- [The Rust Book - Slices](https://doc.rust-lang.org/book/ch04-03-slices.html)
- [Clippy ptr_arg lint](https://rust-lang.github.io/rust-clippy/master/index.html#ptr_arg)
