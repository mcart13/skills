---
title: Choose the Right Optimization Level
impact: CRITICAL
impactDescription: 5-20% runtime difference between levels, 2-10x binary size difference for z/s
tags: build, optimization, opt-level, binary-size, performance
---

## Choose the Right Optimization Level

The `opt-level` setting controls how aggressively LLVM optimizes your code. Higher levels enable more transformations (inlining, loop unrolling, vectorization) but take longer to compile and may produce larger binaries. Size-focused levels (`s`, `z`) trade runtime speed for smaller binaries.

**Impact**: Choosing the wrong opt-level can cost you 5-20% runtime performance or bloat binaries by 2-10x

- `opt-level = 3` vs `2`: Typically 5-15% faster, sometimes 20%+ for SIMD-heavy code
- `opt-level = "s"` vs `3`: 10-30% smaller binaries, 5-15% slower runtime
- `opt-level = "z"` vs `3`: 20-50% smaller binaries, 10-25% slower runtime

**The optimization levels explained:**

| Level | Speed   | Size     | Compile Time | Use Case                                |
| ----- | ------- | -------- | ------------ | --------------------------------------- |
| `0`   | Slowest | Largest  | Fastest      | Debug builds, never for benchmarks      |
| `1`   | Slow    | Large    | Fast         | Light optimization during dev           |
| `2`   | Fast    | Medium   | Medium       | Good balance, some projects prefer this |
| `3`   | Fastest | Larger   | Slower       | Maximum speed (release default)         |
| `"s"` | Medium  | Small    | Medium       | Embedded, WASM, size-constrained        |
| `"z"` | Slower  | Smallest | Medium       | Extreme size constraints                |

**Incorrect (using opt-level 0 for release builds):**

```toml
# Cargo.toml - this produces unoptimized code
[profile.release]
opt-level = 0  # NEVER do this for production
```

**Correct (opt-level 3 for maximum speed):**

```toml
# Cargo.toml - default release profile
[profile.release]
opt-level = 3  # Maximum optimization (this is the default)
```

**For binary size optimization:**

```toml
# When binary size matters (CLI tools, WASM, embedded)
[profile.release]
opt-level = "s"  # Size-optimize, keeps some vectorization
# OR
opt-level = "z"  # Aggressive size optimization, disables vectorization
```

**What each level does under the hood:**

```rust
// opt-level = 0: No optimization
// - Functions are never inlined
// - Loops are not unrolled
// - No vectorization
// - Debug assertions enabled

// opt-level = 1: Basic optimization
// - Some inlining of small functions
// - Simple loop optimizations
// - Still relatively fast to compile

// opt-level = 2: Standard optimization
// - Aggressive inlining
// - Loop unrolling for known bounds
// - Some vectorization
// - Good compile time / runtime balance

// opt-level = 3: Maximum optimization
// - Very aggressive inlining (even large functions)
// - Aggressive loop unrolling (can bloat code)
// - Full auto-vectorization
// - Loop fusion, strength reduction, etc.

// opt-level = "s": Size optimization
// - Conservative inlining (only tiny functions)
// - No loop unrolling
// - Some vectorization (unlike "z")
// - Focuses on code sharing over specialization

// opt-level = "z": Aggressive size optimization
// - Minimal inlining
// - No loop unrolling
// - No vectorization
// - Maximum code sharing
```

**When opt-level 2 beats opt-level 3:**

Surprisingly, level 3 is not always faster. The aggressive inlining and loop unrolling can:

- Blow out the instruction cache on CPU-bound workloads
- Create too many specialized function variants
- Slow down cold paths that rarely execute

```toml
# If level 3 is slower than 2 for your workload, use 2
[profile.release]
opt-level = 2  # Sometimes faster due to better cache behavior
```

**How to measure the difference:**

```bash
# Build with different opt-levels and compare
RUSTFLAGS="-C opt-level=2" cargo build --release
hyperfine ./target/release/mybinary --warmup 3

RUSTFLAGS="-C opt-level=3" cargo build --release
hyperfine ./target/release/mybinary --warmup 3

# Compare binary sizes
ls -la target/release/mybinary
```

**Per-crate optimization (optimize deps but keep your code fast to compile):**

```toml
# Cargo.toml - fast iteration during development
[profile.dev.package."*"]
opt-level = 2  # Optimize dependencies

[profile.dev]
opt-level = 0  # Keep your code unoptimized for fast compile
```

**Common mistakes:**

1. **Using `"z"` without measuring**: It disables vectorization, which can make SIMD-heavy code 10x slower
2. **Assuming `3` is always best**: Cache effects can make `2` faster
3. **Not testing size-optimized builds**: `"s"` often has minimal speed penalty with significant size savings
4. **Applying one level to all crates**: Use per-crate settings when appropriate

**What to look for in benchmarks:**

```bash
# Profile to see if inlining is helping
RUSTFLAGS="-C opt-level=3" cargo build --release
samply record ./target/release/mybinary

# Look for:
# - Hot functions that aren't inlined (consider #[inline])
# - Vectorized loops (good) vs scalar fallbacks (bad)
# - Large instruction footprint in hot loops (maybe try opt-level=2)
```

**The middle ground (per-function control):**

```rust
// Force optimization on critical paths even in debug builds
#[optimize(speed)]  // Nightly only
fn hot_path() { ... }

// Or use inline hints to guide the optimizer
#[inline(always)]  // Force inlining regardless of opt-level
fn tiny_hot_function() { ... }

#[inline(never)]   // Prevent inlining to reduce code size
fn cold_error_path() { ... }
```

**References:**

- [Cargo Profiles - opt-level](https://doc.rust-lang.org/cargo/reference/profiles.html#opt-level)
- [The Rust Performance Book](https://nnethercote.github.io/perf-book/build-configuration.html)
- [The Embedded Rust Book - Speed vs Size](https://docs.rust-embedded.org/book/unsorted/speed-vs-size.html)
