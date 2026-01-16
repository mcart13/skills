---
title: Build with Release Profile
impact: CRITICAL
impactDescription: 10-100x faster runtime, debug builds are for debugging only
tags: build, profiles, cargo, optimization, release
---

## Build with Release Profile

Debug builds exist for debugging. Release builds exist for performance. Running benchmarks or production code on debug builds produces meaningless results since the compiler disables nearly all optimizations, adds debug assertions, and includes expensive runtime checks.

**Impact**: Debug vs release can show 10-100x performance difference depending on workload

- CPU-bound code: 10-50x slower in debug mode
- Iterator chains: Often 20-100x slower due to missing inlining
- Bounds checking: Every array access adds overhead in debug
- Overflow checking: Integer math includes panic checks in debug

**Incorrect (debug build - no optimizations, includes debug assertions):**

```bash
# Builds to target/debug/ with opt-level=0
cargo build
cargo run

# Even worse: benchmarking debug builds gives meaningless data
cargo build && ./target/debug/mybinary  # NEVER benchmark this
```

**Correct (release build - enables optimizations):**

```bash
# Builds to target/release/ with opt-level=3
cargo build --release
cargo run --release

# For production deployment
cargo build --release && ./target/release/mybinary
```

**What the profiles actually do:**

```toml
# Cargo's built-in profiles (you don't write these, they're defaults)

[profile.dev]
opt-level = 0          # No optimization
debug = true           # Full debug info
debug-assertions = true # panic! on overflow, bounds, etc.
overflow-checks = true  # Check integer overflow
incremental = true     # Fast recompile

[profile.release]
opt-level = 3          # Maximum optimization
debug = false          # No debug info
debug-assertions = false
overflow-checks = false
incremental = false    # Better optimization
```

**Custom profiles for specific use cases:**

```toml
# Cargo.toml - create custom profiles when needed

# Fast compile + some optimization (good for integration tests)
[profile.dev.package."*"]
opt-level = 2  # Optimize dependencies, not your code

# Release with debug symbols (for profiling in production)
[profile.release-with-debug]
inherits = "release"
debug = true  # Keeps symbols for flamegraphs

# Maximum optimization (CI builds, final releases)
[profile.release-max]
inherits = "release"
lto = "fat"
codegen-units = 1
```

**When NOT to use release:**

- **Active development**: Debug builds compile 2-10x faster
- **Debugging crashes**: Release optimizations can obscure stack traces
- **Using debuggers**: LLDB/GDB need debug symbols and unoptimized code
- **Running tests**: `cargo test` uses dev profile by default (this is correct)

**Common mistakes:**

1. **Benchmarking dev builds**: Results are meaningless
2. **Deploying dev builds**: 10-100x slower than necessary
3. **Profiling dev builds**: Flamegraphs will be dominated by debug overhead
4. **Assuming `cargo run` is release**: It's debug unless you specify `--release`

**How to verify you're running release:**

```bash
# Check the binary path
cargo build --release 2>&1 | grep "Compiling\|Finished"
# Should show: Finished `release` profile [optimized] target(s)

# Check binary location
ls -la target/release/mybinary  # Release binary
ls -la target/debug/mybinary    # Debug binary (much larger)

# Compare sizes - release is typically 50-90% smaller
du -h target/debug/mybinary target/release/mybinary
```

**The development workflow:**

```bash
# Daily development - fast iteration
cargo check          # Type checking only (fastest)
cargo build          # Debug build for running
cargo test           # Tests run in dev profile

# Before committing - verify release works
cargo build --release
cargo test --release  # Catch release-only bugs

# Performance work - always release
cargo bench           # Uses bench profile (release + optimizations)
cargo build --release && hyperfine ./target/release/mybinary
```

**References:**

- [Cargo Profiles](https://doc.rust-lang.org/cargo/reference/profiles.html)
- [The Rust Performance Book - Build Configuration](https://nnethercote.github.io/perf-book/build-configuration.html)
