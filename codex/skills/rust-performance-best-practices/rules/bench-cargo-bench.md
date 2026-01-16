---
title: Use cargo bench and Criterion for Reliable Benchmarks
impact: HIGH
impactDescription: Accurate measurements require proper harness, criterion provides statistical analysis
tags: bench, criterion, cargo-bench, measurement, statistics
---

## Use cargo bench and Criterion for Reliable Benchmarks

Performance measurement requires a proper benchmarking harness that handles warm-up, statistical analysis, and outlier detection. The built-in `cargo bench` provides basic infrastructure, but Criterion.rs is the gold standard for Rust benchmarking with detailed statistical analysis and regression detection.

**Impact**: Proper benchmarking methodology:

- Accuracy: Catches 5-10% regressions that ad-hoc timing misses
- Reliability: Statistical analysis eliminates noise
- Reproducibility: Warm-up and iteration count handled automatically
- **Trade-off**: Criterion adds ~30s per benchmark group for proper statistics

**Why ad-hoc timing fails:**

```rust
// WRONG: Ad-hoc timing misses everything important
use std::time::Instant;
let start = Instant::now();
for _ in 0..1000 {
    my_function();
}
println!("Time: {:?}", start.elapsed() / 1000);

// Problems:
// 1. No warm-up - first iterations are slow (cold cache, lazy init)
// 2. No statistical analysis - single number has no confidence interval
// 3. Optimizer may eliminate the loop entirely
// 4. System noise (other processes) affects results
// 5. No outlier detection
```

**Incorrect (using tests for performance):**

```bash
# Tests don't run optimized code
cargo test  # opt-level = 0, debug assertions on
```

**Correct (using cargo bench with Criterion):**

```bash
# Benchmarks run with the bench profile (optimized)
cargo bench
```

**Setting up Criterion:**

```toml
# Cargo.toml
[dev-dependencies]
criterion = { version = "0.5", features = ["html_reports"] }

[[bench]]
name = "my_benchmark"
harness = false  # Don't use built-in harness
```

```rust
// benches/my_benchmark.rs
use criterion::{black_box, criterion_group, criterion_main, Criterion};

fn fibonacci(n: u64) -> u64 {
    match n {
        0 => 0,
        1 => 1,
        n => fibonacci(n - 1) + fibonacci(n - 2),
    }
}

fn bench_fibonacci(c: &mut Criterion) {
    c.bench_function("fib 20", |b| b.iter(|| fibonacci(black_box(20))));
}

criterion_group!(benches, bench_fibonacci);
criterion_main!(benches);
```

**What Criterion provides:**

```
my_benchmark/fib 20
                        time:   [26.143 µs 26.258 µs 26.397 µs]
                        change: [-0.8258% +0.2076% +1.2462%] (p = 0.71 > 0.05)
                        No change in performance detected.
Found 3 outliers among 100 measurements (3.00%)
  2 (2.00%) high mild
  1 (1.00%) high severe

1. Point estimate: 26.258 µs (median of 100 samples)
2. Confidence interval: [26.143 µs, 26.397 µs] at 95%
3. Comparison to baseline: No significant change detected
4. Outlier analysis: Identified and handled
5. Statistical significance: p-value shown
```

**Benchmarking different inputs:**

```rust
use criterion::{criterion_group, criterion_main, BenchmarkId, Criterion};

fn bench_with_sizes(c: &mut Criterion) {
    let mut group = c.benchmark_group("vector_sum");

    for size in [100, 1000, 10000, 100000].iter() {
        let data: Vec<i32> = (0..*size).collect();

        group.bench_with_input(
            BenchmarkId::from_parameter(size),
            &data,
            |b, data| b.iter(|| data.iter().sum::<i32>()),
        );
    }
    group.finish();
}

criterion_group!(benches, bench_with_sizes);
criterion_main!(benches);
```

**Comparing implementations:**

```rust
fn bench_implementations(c: &mut Criterion) {
    let mut group = c.benchmark_group("parse_int");
    let input = "12345";

    group.bench_function("std_parse", |b| {
        b.iter(|| input.parse::<i32>().unwrap())
    });

    group.bench_function("manual_parse", |b| {
        b.iter(|| manual_parse(black_box(input)))
    });

    group.finish();
}
```

**When NOT to use cargo bench:**

- **Quick sanity checks**: Use `hyperfine` or `time` for whole-program timing
- **I/O-bound code**: Benchmarks should isolate CPU work
- **Tests**: Benchmarks aren't tests - they don't assert correctness

**Common benchmark mistakes:**

1. **Benchmarking debug builds**: Always use `--release` (cargo bench does this automatically)
2. **Not using black_box**: Optimizer removes unused computation
3. **Including setup in measurement**: Use `iter_batched` for expensive setup
4. **Ignoring variance**: High variance means noisy results
5. **Comparing across machines**: Results aren't portable

**Advanced: Batched iteration for setup-heavy benchmarks:**

```rust
use criterion::{criterion_group, criterion_main, BatchSize, Criterion};

fn bench_with_setup(c: &mut Criterion) {
    c.bench_function("process_large_data", |b| {
        b.iter_batched(
            // Setup (not measured)
            || generate_large_data(),
            // Benchmark (measured)
            |data| process(data),
            // How often to run setup
            BatchSize::SmallInput,
        )
    });
}
```

**Profiling guided by benchmarks:**

```bash
# Run benchmarks to identify what to profile
cargo bench

# Then profile the slow functions
cargo build --release
samply record ./target/release/mybinary

# Or use Criterion's profiling integration
# CARGO_PROFILE_BENCH_DEBUG=true cargo bench --bench my_benchmark -- --profile-time 10
```

**CI integration:**

```yaml
# GitHub Actions
- name: Run benchmarks
  run: cargo bench --bench my_benchmark -- --noplot

- name: Check for regressions
  run: |
    cargo bench --bench my_benchmark -- --save-baseline new
    cargo bench --bench my_benchmark -- --baseline new --load-baseline old
    # Criterion will report if new is slower than old
```

**References:**

- [Criterion.rs User Guide](https://bheisler.github.io/criterion.rs/book/)
- [cargo bench](https://doc.rust-lang.org/cargo/commands/cargo-bench.html)
- [The Rust Performance Book - Benchmarking](https://nnethercote.github.io/perf-book/benchmarking.html)
