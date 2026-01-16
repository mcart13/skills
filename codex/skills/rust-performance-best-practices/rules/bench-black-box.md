---
title: Use black_box to Prevent Optimizer Elimination
impact: HIGH
impactDescription: Without black_box, LLVM may optimize away 100% of benchmark work
tags: bench, black-box, optimization, llvm, criterion
---

## Use black_box to Prevent Optimizer Elimination

LLVM is extremely good at eliminating code with unused results. In benchmarks, if the computed value isn't "used" in a way the optimizer can't see through, it may remove the entire computation, making your benchmark measure nothing. `std::hint::black_box` creates an optimization barrier that forces the compiler to actually perform the work.

**Impact**: Without black_box:

- LLVM may eliminate 100% of the benchmarked computation
- Benchmarks can show 0ns for complex operations
- Results become completely meaningless
- Subtle: sometimes only part of the work is eliminated

**How LLVM eliminates code:**

```rust
// LLVM sees this and thinks: "result is never used, delete everything"
fn bench_bad() {
    for _ in 0..1000 {
        let result = expensive_computation();
        // result is dropped, LLVM removes the loop
    }
}

// Assembly generated: literally nothing
// Benchmark shows: 0ns (misleading!)
```

**Incorrect (optimizer eliminates computation):**

```rust
use criterion::{criterion_group, criterion_main, Criterion};

fn bench_eliminated(c: &mut Criterion) {
    c.bench_function("eliminated", |b| {
        b.iter(|| {
            let x = fibonacci(30);
            // x is unused, LLVM removes fibonacci() entirely
        })
    });
}
// Result: ~0ns (but fibonacci(30) takes microseconds!)
```

**Correct (black_box prevents elimination):**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};

fn bench_correct(c: &mut Criterion) {
    c.bench_function("correct", |b| {
        b.iter(|| {
            let x = fibonacci(black_box(30));
            black_box(x)  // Force LLVM to compute x
        })
    });
}
// Result: ~26µs (actual time for fibonacci(30))
```

**Where to use black_box:**

```rust
use std::hint::black_box;

// 1. Wrap inputs to prevent constant folding
let result = black_box(expensive_fn(black_box(input)));

// 2. Wrap the output to prevent dead code elimination
let result = expensive_fn(input);
black_box(result);

// 3. For in-place mutations, black_box the container after
let mut vec = vec![1, 2, 3];
process_in_place(&mut vec);
black_box(&vec);  // Prevents optimizing away process_in_place

// 4. For Criterion, black_box is re-exported
use criterion::black_box;
b.iter(|| black_box(my_function(black_box(input))))
```

**What black_box actually does:**

```rust
// Simplified explanation of black_box:
pub fn black_box<T>(dummy: T) -> T {
    // Uses inline assembly to create an optimization barrier
    // LLVM sees: "something unknown happens to this value"
    // LLVM concludes: "I can't eliminate this computation"

    // The actual implementation varies by architecture:
    // x86: uses a memory clobber
    // Other: may use volatile operations
    dummy
}
```

**Common scenarios:**

```rust
// Scenario 1: Pure computation
b.iter(|| {
    black_box(compute(black_box(input)))
});

// Scenario 2: Multiple outputs
b.iter(|| {
    let (a, b) = compute_pair(black_box(input));
    black_box((a, b))
});

// Scenario 3: Allocation
b.iter(|| {
    let vec: Vec<i32> = (0..1000).collect();
    black_box(vec)  // Prevents optimizing away the allocation
});

// Scenario 4: Iterator chains
b.iter(|| {
    let sum: i32 = black_box(&data).iter().map(|x| x * 2).sum();
    black_box(sum)
});

// Scenario 5: Mutating a reference
b.iter(|| {
    let mut data = black_box(data.clone());
    sort_in_place(&mut data);
    black_box(data)
});
```

**When NOT to use black_box:**

```rust
// DON'T wrap time-critical operations that should be optimized
b.iter(|| {
    // This is fine - the benchmark measures optimized code
    let result = optimized_function(black_box(input));
    black_box(result)
});

// DON'T use black_box on the hot path if you want LLVM to optimize it
// black_box prevents optimization of what's inside
```

**Detecting eliminated code:**

```bash
# If a benchmark shows suspiciously fast results (~0ns), suspect elimination

# Check the generated assembly
cargo asm --release --bench my_benchmark my_crate::bench_function

# If the assembly is nearly empty, your code was eliminated
# Add black_box and check again
```

**Common mistakes:**

1. **Forgetting to wrap outputs**: Input black_box alone may not be enough
2. **Over-using black_box**: Don't put it around everything, just inputs and outputs
3. **Black_box on types that Copy**: Works, but may need to wrap the container
4. **Expecting black_box to prevent all optimizations**: It only prevents DCE, not all opts

**The Criterion pattern:**

```rust
use criterion::{black_box, Criterion};

fn comprehensive_bench(c: &mut Criterion) {
    let input = setup_input();

    c.bench_function("my_function", |b| {
        b.iter(|| {
            // black_box input: prevent constant folding
            // black_box output: prevent dead code elimination
            black_box(my_function(black_box(&input)))
        })
    });
}
```

**Alternative: volatile operations:**

```rust
// For benchmarking I/O or memory operations
use std::ptr;

fn bench_write(c: &mut Criterion) {
    let mut buffer = vec![0u8; 1024];
    c.bench_function("write", |b| {
        b.iter(|| {
            // volatile prevents write elimination
            unsafe {
                ptr::write_volatile(buffer.as_mut_ptr(), 42);
            }
        })
    });
}
```

**References:**

- [std::hint::black_box](https://doc.rust-lang.org/std/hint/fn.black_box.html)
- [Criterion black_box](https://bheisler.github.io/criterion.rs/book/user_guide/black_box.html)
- [The Rust Performance Book](https://nnethercote.github.io/perf-book/benchmarking.html)
