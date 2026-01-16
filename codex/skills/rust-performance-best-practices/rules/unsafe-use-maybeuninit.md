---
title: Use MaybeUninit for Large Buffers
impact: MEDIUM
impactDescription: Eliminates zeroing cost for large buffers, saves 0.5-1ns per byte for memory that will be overwritten
tags: unsafe, maybeuninit, initialization, buffers, performance
---

## Use MaybeUninit for Large Buffers

When allocating large buffers that will be completely overwritten before reading, zeroing the memory first is wasted work. `MaybeUninit<T>` allows allocating memory without initialization, saving ~0.5-1ns per byte. For a 1MB buffer, that's 0.5-1ms of pure overhead eliminated. However, reading uninitialized memory is undefined behavior - this is an expert-only optimization.

**Impact**: MaybeUninit vs initialized buffers:

- Zeroing cost: ~0.5-1ns per byte
- 1MB buffer: 0.5-1ms overhead eliminated
- 100MB buffer: 50-100ms overhead eliminated
- Risk: Reading uninitialized data = UB
- Use case: I/O buffers, temporary scratch space

**How memory initialization works:**

```
ZERO-INITIALIZED (vec![0u8; size]):
┌─────────────────────────────────────────────────────────────┐
│  1. Allocate memory (malloc)                                │
│  2. memset(ptr, 0, size)  ← OVERHEAD                       │
│  3. Return Vec<u8>                                          │
│                                                             │
│  For 1MB: ~1ms just to write zeros that get overwritten    │
└─────────────────────────────────────────────────────────────┘

MAYBEUNINIT (uninitialized):
┌─────────────────────────────────────────────────────────────┐
│  1. Allocate memory (malloc)                                │
│  2. Return Vec<MaybeUninit<u8>>                             │
│                                                             │
│  For 1MB: ~10µs allocation only                            │
│  BUT: Reading before writing = UNDEFINED BEHAVIOR!          │
└─────────────────────────────────────────────────────────────┘

Memory layout comparison:
┌────────────────────────────────────────────────────────────┐
│ vec![0u8; 4]:   [0x00][0x00][0x00][0x00]  (deterministic)  │
│ MaybeUninit:    [????][????][????][????]  (garbage/random) │
│                                                             │
│ Reading ???? before writing = UB (could be anything!)      │
└────────────────────────────────────────────────────────────┘
```

**Incorrect (various UB patterns):**

```rust
use std::mem::MaybeUninit;

// WRONG: Reading uninitialized memory
fn read_uninit_bad() -> u8 {
    let buf: MaybeUninit<u8> = MaybeUninit::uninit();
    unsafe { buf.assume_init() }  // UB! Reading uninitialized data
}

// WRONG: Partial initialization then assume_init
fn partial_init_bad() -> [u8; 4] {
    let mut buf: [MaybeUninit<u8>; 4] = unsafe { MaybeUninit::uninit().assume_init() };
    buf[0] = MaybeUninit::new(1);
    buf[1] = MaybeUninit::new(2);
    // buf[2] and buf[3] still uninitialized!
    unsafe { std::mem::transmute(buf) }  // UB!
}

// WRONG: set_len without initialization
fn vec_set_len_bad() -> Vec<u8> {
    let mut vec: Vec<u8> = Vec::with_capacity(1000);
    unsafe { vec.set_len(1000); }  // UB! Elements are uninitialized
    vec  // Returning uninitialized memory
}

// WRONG: Assuming zeroed = initialized for non-zero types
fn zeroed_bool_bad() -> bool {
    unsafe { MaybeUninit::zeroed().assume_init() }  // bool must be 0 or 1
    // 0 is valid, but pattern is fragile
}

// WRONG: Using transmute instead of MaybeUninit
fn transmute_bad() -> [u8; 1000] {
    unsafe { std::mem::transmute([0u8; 0]) }  // Complete nonsense, UB
}
```

**Correct (proper MaybeUninit patterns):**

```rust
use std::mem::MaybeUninit;

// CORRECT: I/O buffer that gets completely overwritten
fn read_file_efficient(file: &mut File, size: usize) -> io::Result<Vec<u8>> {
    // Allocate without zeroing
    let mut buf: Vec<MaybeUninit<u8>> = Vec::with_capacity(size);

    // Get raw pointer for read
    let ptr = buf.as_mut_ptr() as *mut u8;

    // Read fills the buffer
    let bytes_read = unsafe {
        file.read(std::slice::from_raw_parts_mut(ptr, size))?
    };

    // Set length to what was actually read
    unsafe { buf.set_len(bytes_read); }

    // Transmute to Vec<u8> - safe because all bytes are now initialized
    Ok(unsafe { std::mem::transmute::<Vec<MaybeUninit<u8>>, Vec<u8>>(buf) })
}

// CORRECT: Using MaybeUninit::uninit_array (nightly) or manual equivalent
fn init_array<T: Default, const N: usize>() -> [T; N] {
    let mut arr: [MaybeUninit<T>; N] = unsafe {
        MaybeUninit::uninit().assume_init()
    };

    for elem in &mut arr {
        elem.write(T::default());  // Initialize each element
    }

    // Safe: all elements initialized
    unsafe { (&arr as *const _ as *const [T; N]).read() }
}

// CORRECT: Scratch buffer for temporary use
fn process_chunk(data: &[u8]) -> Vec<u8> {
    const BUF_SIZE: usize = 64 * 1024;  // 64KB scratch

    // Stack-allocated uninitialized buffer
    let mut scratch: [MaybeUninit<u8>; BUF_SIZE] =
        unsafe { MaybeUninit::uninit().assume_init() };

    // Process into scratch (writing before reading)
    let output_len = transform(data, &mut scratch);

    // Only read initialized portion
    unsafe {
        std::slice::from_raw_parts(scratch.as_ptr() as *const u8, output_len)
    }.to_vec()
}

// CORRECT: Box::new_uninit (stable since 1.82)
fn large_boxed_array() -> Box<[u8; 1_000_000]> {
    let mut boxed = Box::new_uninit();

    // Initialize the contents
    let ptr = boxed.as_mut_ptr() as *mut u8;
    unsafe {
        std::ptr::write_bytes(ptr, 0, 1_000_000);
    }

    // Safe: all bytes initialized
    unsafe { boxed.assume_init() }
}
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};
use std::mem::MaybeUninit;

fn bench_buffer_alloc(c: &mut Criterion) {
    const SIZE: usize = 1_000_000;  // 1MB

    c.bench_function("vec_zeroed", |b| {
        b.iter(|| {
            let buf: Vec<u8> = vec![0u8; SIZE];
            black_box(buf)
        })
    });

    c.bench_function("vec_maybeuninit", |b| {
        b.iter(|| {
            let mut buf: Vec<MaybeUninit<u8>> = Vec::with_capacity(SIZE);
            unsafe { buf.set_len(SIZE); }
            black_box(buf)
        })
    });

    c.bench_function("box_zeroed", |b| {
        b.iter(|| {
            let buf: Box<[u8; SIZE]> = Box::new([0u8; SIZE]);
            black_box(buf)
        })
    });

    c.bench_function("box_uninit", |b| {
        b.iter(|| {
            let buf: Box<MaybeUninit<[u8; SIZE]>> = Box::new_uninit();
            black_box(buf)
        })
    });
}
// Typical results (1MB buffer):
// vec_zeroed:       [980 µs 1.0 ms 1.1 ms]
// vec_maybeuninit:  [45 µs 48 µs 51 µs]  (20x faster!)
// box_zeroed:       [950 µs 1.0 ms 1.1 ms]
// box_uninit:       [8 µs 9 µs 10 µs]    (100x faster!)
```

**Safe wrappers for common patterns:**

```rust
use std::mem::MaybeUninit;
use std::io::{self, Read};

/// Allocate a buffer for reading without zeroing
pub fn alloc_read_buffer(size: usize) -> ReadBuffer {
    ReadBuffer {
        inner: Vec::with_capacity(size),
        initialized: 0,
    }
}

pub struct ReadBuffer {
    inner: Vec<MaybeUninit<u8>>,
    initialized: usize,
}

impl ReadBuffer {
    /// Get slice of initialized data
    pub fn data(&self) -> &[u8] {
        unsafe {
            std::slice::from_raw_parts(
                self.inner.as_ptr() as *const u8,
                self.initialized,
            )
        }
    }

    /// Read into the buffer, extending initialized region
    pub fn read_from<R: Read>(&mut self, reader: &mut R) -> io::Result<usize> {
        let cap = self.inner.capacity();
        unsafe { self.inner.set_len(cap); }

        let buf = unsafe {
            std::slice::from_raw_parts_mut(
                self.inner.as_mut_ptr() as *mut u8,
                cap,
            )
        };

        let n = reader.read(&mut buf[self.initialized..])?;
        self.initialized += n;

        // Shrink to initialized length for safety
        unsafe { self.inner.set_len(self.initialized); }

        Ok(n)
    }
}

// Usage:
fn read_file(path: &str) -> io::Result<Vec<u8>> {
    let mut file = std::fs::File::open(path)?;
    let size = file.metadata()?.len() as usize;

    let mut buf = alloc_read_buffer(size);
    while buf.read_from(&mut file)? > 0 {}

    Ok(buf.data().to_vec())
}
```

**MaybeUninit for arrays:**

```rust
use std::mem::MaybeUninit;

// Pattern 1: Initialize array elements one by one
fn init_array_manual<T, F, const N: usize>(mut f: F) -> [T; N]
where
    F: FnMut(usize) -> T,
{
    let mut arr: [MaybeUninit<T>; N] = unsafe {
        MaybeUninit::uninit().assume_init()
    };

    for (i, elem) in arr.iter_mut().enumerate() {
        elem.write(f(i));
    }

    // All elements initialized - safe to transmute
    unsafe { (&arr as *const _ as *const [T; N]).read() }
}

// Usage:
let squares: [i32; 10] = init_array_manual(|i| (i * i) as i32);

// Pattern 2: Partially initialized array with tracking
struct PartialArray<T, const N: usize> {
    data: [MaybeUninit<T>; N],
    len: usize,
}

impl<T, const N: usize> PartialArray<T, N> {
    fn new() -> Self {
        Self {
            data: unsafe { MaybeUninit::uninit().assume_init() },
            len: 0,
        }
    }

    fn push(&mut self, value: T) -> Result<(), T> {
        if self.len >= N {
            return Err(value);
        }
        self.data[self.len].write(value);
        self.len += 1;
        Ok(())
    }

    fn as_slice(&self) -> &[T] {
        unsafe {
            std::slice::from_raw_parts(
                self.data.as_ptr() as *const T,
                self.len,
            )
        }
    }
}

impl<T, const N: usize> Drop for PartialArray<T, N> {
    fn drop(&mut self) {
        // Only drop initialized elements
        for i in 0..self.len {
            unsafe { self.data[i].assume_init_drop(); }
        }
    }
}
```

**When NOT to use MaybeUninit:**

```rust
// 1. Small buffers - zeroing overhead is negligible
let small: [u8; 64] = [0; 64];  // ~64ns, not worth optimizing

// 2. Security-sensitive contexts - uninitialized memory might leak secrets
fn handle_password() {
    // ALWAYS zero password buffers
    let mut password = vec![0u8; 256];
    // ... use password ...
    password.iter_mut().for_each(|b| *b = 0);  // Secure erase
}

// 3. When you can't guarantee complete initialization
fn maybe_partial_fill(data: &[u8], buf: &mut [u8]) {
    // If data.len() < buf.len(), some bytes remain uninitialized
    // Don't use MaybeUninit unless you track initialized length
}

// 4. Types with validity invariants
struct NonZeroWrapper(std::num::NonZeroU32);
// MaybeUninit<NonZeroWrapper> is dangerous - zero is invalid!

// 5. When initialization is cheap relative to other work
fn process(data: &mut [u8]) {
    // If processing takes 100ms, saving 1ms on zeroing doesn't matter
}
```

**MaybeUninit gotchas:**

```rust
use std::mem::MaybeUninit;

// GOTCHA 1: MaybeUninit<T> has same layout as T
// But MaybeUninit<&T> is NOT a valid reference!
let mut r: MaybeUninit<&i32> = MaybeUninit::uninit();
// r is garbage, not a null pointer

// GOTCHA 2: assume_init_drop for types with Drop
struct NeedsDrop(String);
let mut m: MaybeUninit<NeedsDrop> = MaybeUninit::uninit();
m.write(NeedsDrop("hello".to_string()));
// WRONG: let _ = unsafe { m.assume_init() };  // Moves out, drop runs
// If you don't want to move, use:
unsafe { m.assume_init_drop(); }  // Drops in place

// GOTCHA 3: Vec::set_len doesn't initialize
let mut v: Vec<String> = Vec::with_capacity(10);
unsafe { v.set_len(10); }  // UB! Strings are uninitialized
// v[0] is garbage - reading it is UB

// GOTCHA 4: MaybeUninit array initialization
// This is UB:
let arr: [MaybeUninit<u8>; 4] = [MaybeUninit::uninit(); 4];
// This is correct:
let arr: [MaybeUninit<u8>; 4] = unsafe {
    MaybeUninit::uninit().assume_init()
};
```

**Common mistakes:**

1. **Reading before writing**: Any read of uninitialized data is UB
2. **Partial initialization**: Assuming entire buffer is initialized when it's not
3. **Using for small buffers**: Zeroing overhead is negligible for <1KB
4. **Forgetting Drop**: Types with destructors need assume_init_drop
5. **Security-sensitive data**: Uninitialized memory might leak previous secrets
6. **Not tracking initialization**: Losing track of which bytes are valid

**Profiling initialization overhead:**

```bash
# Profile memory operations
perf record -e cache-misses ./target/release/myapp
perf report

# Look for memset calls
objdump -d target/release/myapp | grep -A2 memset

# Benchmark specific allocation
hyperfine './target/release/alloc_zeroed' './target/release/alloc_uninit'

# Check LLVM optimizations
RUSTFLAGS="--emit=llvm-ir" cargo build --release
grep -E "zeroinitializer|memset" target/release/deps/*.ll
```

**References:**

- [MaybeUninit](https://doc.rust-lang.org/std/mem/union.MaybeUninit.html)
- [Uninitialized Memory](https://doc.rust-lang.org/nomicon/uninitialized.html)
- [Box::new_uninit](https://doc.rust-lang.org/std/boxed/struct.Box.html#method.new_uninit)
