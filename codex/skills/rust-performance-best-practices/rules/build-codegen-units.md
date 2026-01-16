---
title: Reduce Codegen Units for Better Optimization
impact: CRITICAL
impactDescription: 5-10% faster runtime, 10% smaller binaries, 10-50% longer compile time
tags: build, codegen-units, optimization, parallelism, llvm
---

## Reduce Codegen Units for Better Optimization

Codegen units control how Cargo splits your crate for parallel LLVM compilation. More units means faster compilation but fewer optimization opportunities. Setting `codegen-units = 1` lets LLVM see your entire crate at once, enabling the best possible optimization.

**Impact**: Reducing codegen-units from default (16) to 1:

- Runtime speed: 5-10% faster (more inlining, better optimization)
- Binary size: 10% smaller (better dead code elimination)
- Compile time: 10-50% slower (less parallelism)

**How codegen units work:**

```
codegen-units = 16 (default for release):
┌─────────┐ ┌─────────┐ ┌─────────┐     ┌─────────┐
│ Unit 1  │ │ Unit 2  │ │ Unit 3  │ ... │ Unit 16 │
└────┬────┘ └────┬────┘ └────┬────┘     └────┬────┘
     │           │           │               │
     ▼           ▼           ▼               ▼
  LLVM 1     LLVM 2     LLVM 3    ...    LLVM 16  (parallel)
     │           │           │               │
     └───────────┴───────────┴───────────────┘
                         │
                      Linker
                         │
                    ┌────▼────┐
                    │ Binary  │
                    └─────────┘

codegen-units = 1:
┌─────────────────────────────────┐
│         Entire Crate            │
└────────────────┬────────────────┘
                 │
                 ▼
            LLVM (single)  ← Can see everything, optimize globally
                 │
                 ▼
            ┌────────┐
            │ Binary │
            └────────┘
```

**Incorrect (many codegen units - splits optimization opportunities):**

```toml
# Cargo.toml
[profile.release]
codegen-units = 16  # Default - fast compile, less optimized
```

**Correct (single codegen unit for maximum optimization):**

```toml
# Cargo.toml
[profile.release]
codegen-units = 1  # Maximum optimization
lto = "thin"       # Combine with LTO for cross-crate optimization
```

**Real benchmark data (Alacritty project):**

```
codegen-units = 16 (default):
- Compile time: 1 min 41 sec
- Binary size: 47.2 MB

codegen-units = 1:
- Compile time: 1 min 52 sec (+11 seconds, +11%)
- Binary size: 42.8 MB (-4.4 MB, -9.4%)
```

**What gets optimized with codegen-units = 1:**

```rust
// With multiple codegen units, these might end up in different units:

// Unit 1
fn process_item(item: &Item) -> Result {
    // LLVM can't inline this across unit boundaries
    validate(item)?;
    transform(item)
}

// Unit 2
fn validate(item: &Item) -> Result<(), Error> {
    // Hot path, should be inlined
    if item.is_valid() { Ok(()) } else { Err(Error::Invalid) }
}

// With codegen-units = 1, LLVM can inline validate() into process_item()
// and potentially eliminate the Result wrapper entirely
```

**When NOT to use codegen-units = 1:**

- **Development builds**: The extra compile time isn't worth it
- **Large crates with many CPUs**: Parallel compilation is much faster
- **Build time is critical**: CI jobs with time limits
- **Debugging builds**: More units = faster iteration

**The interaction with LTO:**

```toml
# Maximum optimization (these work together)
[profile.release]
codegen-units = 1  # Best intra-crate optimization
lto = "thin"       # Best inter-crate optimization

# LTO can partially recover from multiple codegen units, but not fully
# For maximum speed: use both codegen-units = 1 AND LTO
```

**ThinLTO does NOT fully compensate:**

There's a known issue where `codegen-units > 1 + ThinLTO` produces worse code than `codegen-units = 1` alone. ThinLTO is designed for cross-crate optimization, not recovering from crate fragmentation.

**How to measure the difference:**

```bash
# Build with default settings
cargo build --release
ls -la target/release/mybinary
hyperfine ./target/release/mybinary

# Add codegen-units = 1 to Cargo.toml, rebuild
cargo build --release
ls -la target/release/mybinary
hyperfine ./target/release/mybinary

# Check compile time difference
cargo build --release --timings
# Look at cargo-timing.html for detailed breakdown
```

**Profile for different scenarios:**

```toml
# Cargo.toml

# Development - maximize compile speed
[profile.dev]
codegen-units = 256  # Maximum parallelism (default is 256 for dev)

# Release - good tradeoff
[profile.release]
codegen-units = 1    # Better optimization
lto = "thin"

# CI/testing - faster builds acceptable
[profile.ci]
inherits = "release"
codegen-units = 16   # Faster compile for CI
lto = "thin"
```

**Common mistakes:**

1. **Setting codegen-units = 1 for dev builds**: Wastes time on every compile
2. **Expecting LTO to compensate**: ThinLTO helps but doesn't fully recover
3. **Ignoring compile time impact**: Measure both runtime AND compile time
4. **Using high values for release**: Default 16 is already a compromise

**What to look for in profiling:**

```bash
# Check if functions are being inlined
cargo asm --release crate::hot_function

# With codegen-units = 1, you should see more inlined code
# With codegen-units = 16, you might see call instructions to other units
```

**The sweet spot for your project:**

```bash
# Run benchmarks with different settings
for units in 1 2 4 8 16; do
  echo "Testing codegen-units = $units"
  cargo clean
  time cargo build --release
  hyperfine ./target/release/mybinary
done

# Often: 1 or 2 is optimal for runtime, 8-16 for compile time
```

**References:**

- [Cargo Profiles - codegen-units](https://doc.rust-lang.org/cargo/reference/profiles.html#codegen-units)
- [rustc Codegen Options](https://doc.rust-lang.org/rustc/codegen-options/index.html#codegen-units)
- [The Rust Performance Book](https://nnethercote.github.io/perf-book/build-configuration.html)
- [Issue: ThinLTO + codegen-units](https://github.com/rust-lang/rust/issues/47745)
