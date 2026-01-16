---
title: Use the Bench Profile for Realistic Measurements
impact: HIGH
impactDescription: Debug benchmarks are 10-100x slower, bench profile matches production behavior
tags: bench, profiles, optimization, measurement
---

## Use the Bench Profile for Realistic Measurements

The bench profile enables optimizations similar to release while keeping debug symbols for profiling. Benchmarking with the wrong profile produces misleading results - debug builds can be 10-100x slower than optimized code, completely masking real performance characteristics.

**Impact**: Profile choice dramatically affects benchmark validity:

- Dev profile: 10-100x slower than reality, misleading results
- Bench profile: Optimized like release, with debug symbols for profiling
- Release profile: Similar to bench, but may lack debug info

**Profile comparison:**

| Setting            | dev  | bench | release |
| ------------------ | ---- | ----- | ------- |
| `opt-level`        | 0    | 3     | 3       |
| `debug`            | true | false | false   |
| `debug-assertions` | true | false | false   |
| `overflow-checks`  | true | false | false   |
| `incremental`      | true | false | false   |

**Incorrect (benchmarking dev builds):**

```bash
# NEVER do this - results are meaningless
cargo bench --profile=dev

# This is also wrong - tests use dev profile
cargo test my_benchmark_test
```

**Correct (using bench profile):**

```bash
# cargo bench automatically uses the bench profile
cargo bench

# Explicit profile (equivalent)
cargo bench --profile=bench
```

**Why dev profile benchmarks are wrong:**

```rust
fn sum_vec(v: &[i32]) -> i32 {
    v.iter().sum()
}

// Dev profile (opt-level=0):
// - No inlining: Iterator methods are function calls
// - No vectorization: Processes one element at a time
// - Bounds checks: Every access validates index
// - Debug assertions: Extra runtime checks
// Result: 1000 elements in ~50µs

// Bench profile (opt-level=3):
// - Full inlining: Iterator becomes a tight loop
// - SIMD vectorization: Processes 4-8 elements at once
// - Bounds checks eliminated by optimizer
// - No debug assertions
// Result: 1000 elements in ~0.5µs (100x faster!)
```

**Customizing the bench profile:**

```toml
# Cargo.toml

# Default bench profile is good, but you can customize:
[profile.bench]
opt-level = 3
debug = true        # Enable for profiling (flamegraphs work better)
lto = "thin"        # Optional: more realistic but slower to compile
codegen-units = 1   # Optional: more realistic optimization

# You can also inherit and customize:
[profile.my-bench]
inherits = "bench"
debug = true  # Keep symbols for profiling
```

**Benchmark with debug symbols for profiling:**

```bash
# Build bench with debug info
CARGO_PROFILE_BENCH_DEBUG=true cargo bench --no-run

# Profile the benchmark binary
samply record ./target/release/deps/my_benchmark-*

# Or use Criterion's built-in profiling
cargo bench -- --profile-time 10
```

**When to use each profile:**

```bash
# Measuring performance (almost always)
cargo bench  # Uses bench profile

# Profiling hot paths
CARGO_PROFILE_BENCH_DEBUG=true cargo bench --no-run
# Then use samply/flamegraph on the binary

# Quick iteration during optimization
cargo bench --bench specific_bench  # Only run one benchmark

# CI regression detection
cargo bench -- --save-baseline main
cargo bench -- --baseline main  # Compare current to main
```

**Common mistakes:**

1. **Using cargo test for benchmarks**: Tests use dev profile
2. **Forgetting opt-level matters**: 10-100x difference
3. **Comparing across profiles**: Never compare dev to bench numbers
4. **Assuming release = bench**: They're similar but not identical

**Verifying the right profile:**

```bash
# Check what profile is being used
cargo bench -v 2>&1 | head -20
# Should show: Compiling ... with `bench` profile

# Verify optimization level in binary
nm target/release/deps/my_benchmark-* | grep ' T ' | head
# Optimized code has fewer symbols (inlined away)
```

**The benchmark workflow:**

```bash
# 1. Write benchmark
# 2. Run to establish baseline
cargo bench -- --save-baseline before

# 3. Make optimizations
# 4. Compare to baseline
cargo bench -- --baseline before

# 5. If improved, save new baseline
cargo bench -- --save-baseline after
```

**References:**

- [Cargo Profiles - bench](https://doc.rust-lang.org/cargo/reference/profiles.html#bench)
- [cargo bench command](https://doc.rust-lang.org/cargo/commands/cargo-bench.html)
- [Criterion.rs Profiling](https://bheisler.github.io/criterion.rs/book/user_guide/profiling.html)
