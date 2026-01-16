---
title: Target the Deployment CPU Architecture
impact: CRITICAL
impactDescription: 5-30% faster for SIMD-heavy code, requires matching deployment target
tags: build, target-cpu, simd, avx, sse, optimization, native
---

## Target the Deployment CPU Architecture

By default, rustc generates code compatible with a baseline x86-64 CPU (SSE2 only on x86-64). Using `-C target-cpu=native` or specifying a specific CPU enables AVX, AVX2, AVX-512, and other advanced instructions that can dramatically speed up vectorizable code.

**Impact**: Targeting specific CPU features:

- SIMD-heavy code: 10-30% faster (or more with AVX-512)
- General code: 2-5% faster from better instruction selection
- String/parsing operations: 5-15% faster from SIMD string ops
- **Trade-off**: Binary only runs on CPUs with those features

**The default is conservative:**

```
Default (x86-64):
- SSE, SSE2 only
- No AVX, AVX2, AVX-512
- No BMI1, BMI2 (bit manipulation)
- No FMA (fused multiply-add)
- Works on any x86-64 CPU from 2003+

target-cpu=native (on modern CPU):
- AVX, AVX2 (256-bit SIMD)
- AVX-512 (if available)
- BMI1, BMI2
- FMA
- POPCNT, LZCNT
- Works only on similar or newer CPUs
```

**Incorrect (generic CPU - misses SIMD opportunities):**

```toml
# .cargo/config.toml
[build]
# No rustflags - uses baseline x86-64
```

**Correct (target native CPU for deployment on same machine):**

```toml
# .cargo/config.toml
[build]
rustflags = ["-C", "target-cpu=native"]
```

**Correct (target specific CPU for known deployment):**

```toml
# .cargo/config.toml - for AWS Graviton2 (ARM)
[target.aarch64-unknown-linux-gnu]
rustflags = ["-C", "target-cpu=neoverse-n1"]

# For modern Intel servers (Skylake+)
[target.x86_64-unknown-linux-gnu]
rustflags = ["-C", "target-cpu=skylake"]

# For AMD EPYC servers
[target.x86_64-unknown-linux-gnu]
rustflags = ["-C", "target-cpu=znver3"]
```

**What SIMD enables:**

```rust
// This loop can be auto-vectorized with AVX2
fn sum_array(data: &[f32]) -> f32 {
    data.iter().sum()
}

// Without AVX2: Processes 1-4 floats per iteration (SSE)
// With AVX2: Processes 8 floats per iteration (256-bit registers)
// With AVX-512: Processes 16 floats per iteration

// Performance difference for 1M elements:
// SSE only: ~2.5 ms
// AVX2: ~1.2 ms (2x faster)
// AVX-512: ~0.7 ms (3.5x faster)
```

**Common CPU targets:**

| Target        | Instructions   | Use Case                        |
| ------------- | -------------- | ------------------------------- |
| `x86-64`      | SSE2           | Maximum compatibility (default) |
| `x86-64-v2`   | SSE4.2, POPCNT | ~2009+ CPUs                     |
| `x86-64-v3`   | AVX, AVX2, FMA | ~2015+ CPUs                     |
| `x86-64-v4`   | AVX-512        | Recent Intel/AMD server CPUs    |
| `native`      | Auto-detect    | Build machine's CPU             |
| `skylake`     | AVX2, FMA      | Intel 6th gen+                  |
| `znver3`      | AVX2, FMA      | AMD Zen 3                       |
| `neoverse-n1` | ARM NEON       | AWS Graviton2                   |
| `apple-m1`    | ARM NEON       | Apple Silicon                   |

**When NOT to use target-cpu:**

- **Distributing binaries**: Users may have older CPUs
- **Cross-compilation**: Native detection doesn't work
- **Containers on unknown hosts**: Can't guarantee CPU features
- **Libraries**: Users compile for their own targets

**The portable SIMD approach:**

```rust
// Instead of relying on auto-vectorization, use explicit SIMD
#[cfg(target_arch = "x86_64")]
use std::arch::x86_64::*;

// Runtime feature detection for maximum compatibility
fn process_fast(data: &[f32]) -> f32 {
    if is_x86_feature_detected!("avx2") {
        unsafe { process_avx2(data) }
    } else if is_x86_feature_detected!("sse4.1") {
        unsafe { process_sse41(data) }
    } else {
        process_scalar(data)
    }
}
```

**How to check what instructions are used:**

```bash
# See what CPU features your binary uses
objdump -d target/release/mybinary | grep -E "(vaddps|vmulps|vfmadd)"
# vaddps, vmulps = AVX
# vfmadd = FMA

# Or use cargo-show-asm
cargo install cargo-show-asm
cargo asm --release mylib::hot_function

# Check what target-cpu enables
rustc --print=cfg -C target-cpu=native | grep target_feature
# Output: target_feature="avx2", target_feature="fma", etc.
```

**Environment variable alternative:**

```bash
# Set for current shell session
export RUSTFLAGS="-C target-cpu=native"
cargo build --release

# Or inline with command
RUSTFLAGS="-C target-cpu=native" cargo build --release
```

**Combining with target features:**

```toml
# .cargo/config.toml
# Enable specific features without full CPU target
[build]
rustflags = ["-C", "target-feature=+avx2,+fma"]

# This is more portable than target-cpu=native
# because it only requires the specific features you use
```

**Common mistakes:**

1. **Using native for distributed binaries**: Will crash on older CPUs
2. **Forgetting cross-compilation doesn't detect native**: Always specify explicitly
3. **Not benchmarking the difference**: Sometimes auto-vectorization doesn't trigger
4. **Ignoring ARM**: Graviton/M1 have their own SIMD (NEON)

**How to benchmark the impact:**

```bash
# Build baseline
cargo build --release
hyperfine ./target/release/mybinary

# Build with native
RUSTFLAGS="-C target-cpu=native" cargo build --release
hyperfine ./target/release/mybinary

# Check binary compatibility
# This will fail on CPUs without required features:
./target/release/mybinary
# "Illegal instruction" = CPU doesn't have required features
```

**Docker/container considerations:**

```dockerfile
# Don't use target-cpu=native in Docker builds
# Instead, target a specific baseline

# For AWS EC2 (Intel Xeon)
ENV RUSTFLAGS="-C target-cpu=skylake"

# For AWS Graviton (ARM)
ENV RUSTFLAGS="-C target-cpu=neoverse-n1"

# Or use feature detection at runtime
# and build with default target
```

**The recommended approach:**

```toml
# .cargo/config.toml

# For local development/benchmarking - use native
[build]
rustflags = ["-C", "target-cpu=native"]

# For CI/distribution - use a reasonable baseline
# Override in CI with: RUSTFLAGS="-C target-cpu=x86-64-v3"
```

**References:**

- [rustc Codegen Options - target-cpu](https://doc.rust-lang.org/rustc/codegen-options/index.html#target-cpu)
- [The Rust Performance Book](https://nnethercote.github.io/perf-book/build-configuration.html)
- [x86-64 Microarchitecture Levels](https://en.wikipedia.org/wiki/X86-64#Microarchitecture_levels)
- [std::arch - Platform Intrinsics](https://doc.rust-lang.org/std/arch/index.html)
