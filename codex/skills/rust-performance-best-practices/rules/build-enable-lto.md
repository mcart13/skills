---
title: Enable Link-Time Optimization (LTO)
impact: CRITICAL
impactDescription: 10-20% faster runtime, 10-20% smaller binaries, 30s-30min longer link time
tags: build, lto, optimization, linking, performance, binary-size
---

## Enable Link-Time Optimization (LTO)

Link-Time Optimization allows LLVM to optimize across crate boundaries at link time, enabling inlining and dead code elimination that's impossible during normal compilation. This is one of the highest-impact optimizations available, but comes with significant compile time cost.

**Impact**: LTO typically provides:

- Runtime speed: 10-20% faster (sometimes more for cross-crate hot paths)
- Binary size: 10-20% smaller (dead code elimination)
- Link time: 30 seconds to 30+ minutes additional time depending on project size
- Memory usage: Can require 8-16GB+ RAM for large projects with fat LTO

**LTO types compared:**

| Type             | Runtime Gain | Size Reduction | Link Time | Memory Use | Use Case               |
| ---------------- | ------------ | -------------- | --------- | ---------- | ---------------------- |
| `false`          | Baseline     | Baseline       | Fast      | Low        | Development            |
| `"thin"`         | 10-15%       | 10-15%         | Moderate  | Moderate   | Most production builds |
| `"fat"` / `true` | 10-20%       | 15-20%         | Slow      | High       | Maximum optimization   |

**Incorrect (LTO disabled - misses cross-crate optimization):**

```toml
# Cargo.toml
[profile.release]
lto = false  # Default - no cross-crate optimization
```

**Correct (thin LTO - best tradeoff for most projects):**

```toml
# Cargo.toml
[profile.release]
lto = "thin"  # Good optimization with reasonable compile time
```

**Maximum optimization (fat LTO):**

```toml
# Cargo.toml - for final releases, CI builds
[profile.release]
lto = "fat"  # Or just lto = true
codegen-units = 1  # Required for full benefit
```

**Why LTO matters - the cross-crate problem:**

```rust
// crate_a/src/lib.rs
pub fn process(data: &[u8]) -> Vec<u8> {
    data.iter().map(|b| b.wrapping_add(1)).collect()
}

// crate_b/src/main.rs
fn main() {
    let result = crate_a::process(&[1, 2, 3]);
    // Without LTO: function call overhead, no vectorization across boundary
    // With LTO: inlined, vectorized, potentially 10x faster
}
```

**Thin LTO vs Fat LTO:**

```
Thin LTO ("thin"):
- Parallelizable - LLVM processes modules concurrently
- Good optimization - similar results to fat in most cases
- Lower memory - doesn't need to load entire program at once
- Recommended for: Most projects, CI pipelines, iterative development

Fat LTO ("fat" or true):
- Single-threaded - entire program optimized as one unit
- Maximum optimization - can find optimizations thin misses
- High memory - loads entire program into memory
- Recommended for: Final releases, small-medium projects, maximum speed
```

**When NOT to use LTO:**

- **Development builds**: Adds minutes to each build cycle
- **Quick iteration on release builds**: Use thin LTO or disable
- **Memory-constrained CI**: Fat LTO can OOM on 4GB runners
- **Projects with FFI**: Some C/C++ interop can break with LTO
- **Debugging optimized builds**: LTO makes stack traces harder to read

**Trade-offs in practice:**

```bash
# Real-world example: Medium Rust project (50 crates)
# Without LTO
cargo build --release  # 2 minutes
# Binary: 15MB, Cold start: 45ms

# With thin LTO
cargo build --release  # 3 minutes (+50%)
# Binary: 13MB (-13%), Cold start: 40ms (-11%)

# With fat LTO + codegen-units=1
cargo build --release  # 8 minutes (+300%)
# Binary: 12MB (-20%), Cold start: 38ms (-16%)
```

**How to measure LTO impact:**

```bash
# Compare link times
cargo build --release --timings
# Look for "Linking" step duration in cargo-timing.html

# Compare binary sizes
cargo build --release
ls -la target/release/mybinary

# Modify Cargo.toml to add lto = "thin"
cargo build --release
ls -la target/release/mybinary

# Compare runtime
hyperfine ./target/release/mybinary-without-lto ./target/release/mybinary-with-lto
```

**Debugging LTO issues:**

```bash
# LTO causing linker errors? Check for:
# 1. Symbol conflicts with C libraries
# 2. Inline assembly issues
# 3. Proc-macro crate interactions

# Try thin LTO first - it's more compatible
# If fat LTO fails, thin usually works

# For C interop issues, try:
[profile.release]
lto = "thin"
# Or exclude problematic crates:
[profile.release.package.problematic-crate]
lto = false
```

**Common mistakes:**

1. **Using fat LTO in CI without enough RAM**: Fat LTO can use 10GB+ for large projects
2. **Not combining with codegen-units = 1**: LTO works best with single codegen unit
3. **Expecting thin and fat to be equivalent**: Fat can be 5-10% better for some workloads
4. **Disabling LTO for "faster builds"**: Consider it for release/CI only, not dev

**The recommended configuration:**

```toml
# Cargo.toml

# Development - fast iteration
[profile.dev]
lto = false

# Release - good tradeoff
[profile.release]
lto = "thin"

# Maximum optimization (custom profile)
[profile.release-max]
inherits = "release"
lto = "fat"
codegen-units = 1
```

**LTO and incremental compilation:**

LTO and incremental compilation are mutually exclusive. When LTO is enabled, incremental is automatically disabled for that profile because LTO requires seeing the entire program.

**References:**

- [Cargo Profiles - LTO](https://doc.rust-lang.org/cargo/reference/profiles.html#lto)
- [The Rust Performance Book](https://nnethercote.github.io/perf-book/build-configuration.html)
- [Rust Blog - LTO Improvements](https://blog.rust-lang.org/inside-rust/2020/06/29/lto-improvements/)
- [rustc Codegen Options](https://doc.rust-lang.org/rustc/codegen-options/index.html#lto)
