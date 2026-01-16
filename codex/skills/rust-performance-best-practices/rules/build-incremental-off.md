---
title: Disable Incremental Compilation for Release
impact: CRITICAL
impactDescription: 2-5% faster runtime, faster clean builds, 2-3x slower incremental rebuilds
tags: build, incremental, optimization, compilation
---

## Disable Incremental Compilation for Release

Incremental compilation caches intermediate results between builds for faster recompilation, but this caching prevents some optimizations and can produce slightly slower code. For release builds where runtime performance matters more than compile time, disable incremental compilation.

**Impact**: Disabling incremental for release:

- Runtime: 2-5% faster (better optimization without caching constraints)
- Clean build: Often faster (no cache management overhead)
- Incremental rebuild: 2-3x slower (recompiles everything)
- Disk usage: Less (no incremental cache files)

**How incremental compilation works:**

```
With incremental = true:
┌─────────────────────────────────────────────┐
│ Crate split into small compilation units    │
│ Each unit cached separately                 │
│ Changed unit → recompile only that unit     │
│ Unchanged units → reuse cached object files │
└─────────────────────────────────────────────┘
Trade-off: Faster rebuilds, but units optimized in isolation

With incremental = false:
┌─────────────────────────────────────────────┐
│ Entire crate compiled as larger units       │
│ LLVM sees more code at once                 │
│ Better cross-unit optimization              │
│ Any change → full recompile                 │
└─────────────────────────────────────────────┘
Trade-off: Slower rebuilds, but better optimization
```

**Incorrect (incremental enabled for release):**

```toml
# Cargo.toml
[profile.release]
incremental = true  # Caches hurt optimization
```

**Correct (incremental disabled for release):**

```toml
# Cargo.toml
[profile.release]
incremental = false  # This is actually the default for release
```

**The defaults are sensible:**

```toml
# These are Cargo's built-in defaults:

[profile.dev]
incremental = true  # Fast iteration matters most

[profile.release]
incremental = false  # Runtime performance matters most

# You usually don't need to set these explicitly
```

**When incremental matters:**

```rust
// Development workflow - incremental helps
fn main() {
    println!("Hello");  // Change this
    // Only recompiles the changed unit
}
// With incremental: rebuild in 1-2 seconds
// Without incremental: rebuild in 10-30 seconds

// Release build - you want best optimization
fn hot_loop(data: &[u8]) -> u64 {
    data.iter().map(|&b| b as u64).sum()
}
// With incremental: may miss cross-unit optimizations
// Without incremental: LLVM can optimize globally
```

**When to override the defaults:**

```toml
# Scenario 1: You're iterating on a release build (debugging optimizations)
[profile.release]
incremental = true  # Accept slower runtime for faster rebuilds

# Scenario 2: CI builds where you always build from clean
[profile.release]
incremental = false  # Default, but explicit for clarity
# Incremental is useless in CI anyway (no cache between jobs)

# Scenario 3: Large crate with slow release builds during dev
[profile.release]
incremental = true  # Trade runtime for compile time during development
```

**Incremental and LTO are mutually exclusive:**

```toml
[profile.release]
lto = "thin"  # This automatically disables incremental
# incremental has no effect when LTO is enabled
# because LTO requires seeing the whole program
```

**How to measure the difference:**

```bash
# Build from clean with incremental
cargo clean
time cargo build --release

# Make a small change
echo "// comment" >> src/main.rs

# Incremental rebuild
time cargo build --release

# Compare to non-incremental
cargo clean
CARGO_INCREMENTAL=0 cargo build --release
# Should be similar to clean build time
```

**Environment variable override:**

```bash
# Force incremental on (even if Cargo.toml says false)
CARGO_INCREMENTAL=1 cargo build --release

# Force incremental off
CARGO_INCREMENTAL=0 cargo build --release

# Useful for testing without modifying Cargo.toml
```

**Disk space considerations:**

```bash
# Incremental cache can be large
du -sh target/release/incremental/
# Often 100MB-1GB depending on crate size

# Delete incremental cache
rm -rf target/release/incremental/

# Or use cargo clean for everything
cargo clean
```

**CI configuration:**

```yaml
# GitHub Actions - incremental is useless, disable it
env:
  CARGO_INCREMENTAL: 0 # No cache between CI runs anyway

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: cargo build --release
```

**Common mistakes:**

1. **Enabling incremental for release "to save time"**: Usually not worth the runtime cost
2. **Expecting incremental with LTO**: LTO disables incremental
3. **Keeping huge incremental caches**: Clean occasionally
4. **Using incremental in CI**: No benefit, wastes time on cache management

**The recommended configuration:**

```toml
# Cargo.toml

# Development - fast iteration
[profile.dev]
incremental = true  # Default, but explicit

# Release - maximum optimization
[profile.release]
incremental = false  # Default
lto = "thin"         # Also disables incremental

# Fast release iteration (when you need it)
[profile.dev-release]
inherits = "release"
incremental = true
lto = false          # Can't have both
debug = true         # For debugging release issues
```

**References:**

- [Cargo Profiles - incremental](https://doc.rust-lang.org/cargo/reference/profiles.html#incremental)
- [Incremental Compilation](https://doc.rust-lang.org/cargo/reference/config.html#buildincremental)
- [The Rust Performance Book](https://nnethercote.github.io/perf-book/build-configuration.html)
