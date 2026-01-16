---
title: Use Profile-Guided Optimization (PGO)
impact: CRITICAL
impactDescription: 10-25% faster runtime for hot paths, requires representative workload
tags: build, pgo, profile-guided, optimization, llvm
---

## Use Profile-Guided Optimization (PGO)

Profile-Guided Optimization (PGO) lets LLVM use runtime profile data to make better optimization decisions. By running your program with real workloads and feeding that data back to the compiler, it can optimize hot paths, inline the right functions, and arrange code for better cache behavior.

**Impact**: PGO typically provides:

- Hot path speedup: 10-25% (sometimes 40%+ for specific workloads)
- Cold start: Often faster due to better code layout
- Binary size: Usually similar or slightly larger
- **Trade-off**: Requires representative workload, multi-step build process

**The PGO workflow:**

```
1. Instrument Build
   cargo build with -Cprofile-generate
   ↓
2. Run with Representative Workload
   Execute instrumented binary
   ↓
3. Merge Profiles (optional)
   llvm-profdata merge *.profraw
   ↓
4. Optimized Build
   cargo build with -Cprofile-use
   ↓
5. Final Binary
   Optimized for your specific workload
```

**Incorrect (no PGO - compiler guesses hot paths):**

```bash
# Standard build - LLVM guesses what to optimize
cargo build --release
```

**Correct (full PGO workflow):**

```bash
# Step 1: Build instrumented binary
RUSTFLAGS="-Cprofile-generate=/tmp/pgo-data" cargo build --release

# Step 2: Run with representative workload
./target/release/mybinary < typical_input.txt
./target/release/mybinary < another_workload.txt
# Run multiple times with different inputs for better coverage

# Step 3: Merge profile data (if multiple runs)
llvm-profdata merge -o /tmp/pgo-data/merged.profdata /tmp/pgo-data/*.profraw

# Step 4: Build optimized binary using profile
RUSTFLAGS="-Cprofile-use=/tmp/pgo-data/merged.profdata" cargo build --release

# Step 5: Your optimized binary is ready
./target/release/mybinary  # 10-25% faster on profiled workloads
```

**What PGO optimizes:**

```rust
fn process_request(req: Request) -> Response {
    // PGO learns: 95% of requests hit this branch
    if req.is_common_case() {
        // LLVM inlines and optimizes this path
        handle_common(req)
    } else {
        // LLVM moves this to cold section
        handle_rare(req)
    }
}

// Without PGO: LLVM treats both branches equally
// With PGO: LLVM knows which branch is hot, optimizes accordingly
```

**PGO optimizations include:**

1. **Branch prediction hints**: Hot branches marked likely
2. **Function inlining**: Inline hot callsites, not cold ones
3. **Code layout**: Hot code together for better I-cache
4. **Register allocation**: Better allocation for hot loops
5. **Loop unrolling**: Unroll hot loops, not cold ones

**Complete script for PGO builds:**

```bash
#!/bin/bash
# pgo-build.sh - Complete PGO build workflow

set -e

PROJECT_NAME="mybinary"
PGO_DIR="/tmp/pgo-data-$$"
mkdir -p "$PGO_DIR"

echo "=== Step 1: Instrumented build ==="
cargo clean
RUSTFLAGS="-Cprofile-generate=$PGO_DIR" \
    cargo build --release

echo "=== Step 2: Gathering profile data ==="
# Run your representative workloads here
./target/release/$PROJECT_NAME benchmark
./target/release/$PROJECT_NAME --input large_file.txt
# Add more representative workloads

echo "=== Step 3: Merging profiles ==="
llvm-profdata merge -o "$PGO_DIR/merged.profdata" "$PGO_DIR"/*.profraw

echo "=== Step 4: Optimized build ==="
cargo clean
RUSTFLAGS="-Cprofile-use=$PGO_DIR/merged.profdata" \
    cargo build --release

echo "=== Done! ==="
ls -la target/release/$PROJECT_NAME
```

**When NOT to use PGO:**

- **Library crates**: You don't know the caller's workload
- **Highly variable workloads**: Profile may not be representative
- **Quick iteration**: Multi-step build is slow
- **No representative workload**: Bad profile = bad optimization

**The critical importance of representative workloads:**

```bash
# BAD: Profiling with trivial input
./instrumented-binary < tiny_test.txt
# Result: Optimizes for small data, may be slower for large data

# GOOD: Profiling with production-like input
./instrumented-binary < production_sample.txt
./instrumented-binary --mode=batch < large_dataset.txt
# Result: Optimizes for real usage patterns
```

**Combining PGO with other optimizations:**

```toml
# Cargo.toml - maximum optimization
[profile.release]
opt-level = 3
lto = "fat"
codegen-units = 1
panic = "abort"

# Then apply PGO on top:
# RUSTFLAGS="-Cprofile-use=..." cargo build --release
```

**Verifying PGO is working:**

```bash
# Check that profile data was generated
ls -la /tmp/pgo-data/*.profraw

# Check profile data is valid
llvm-profdata show /tmp/pgo-data/merged.profdata

# Compare binary sizes (PGO often slightly larger)
ls -la target/release/mybinary-without-pgo
ls -la target/release/mybinary-with-pgo

# Benchmark the difference
hyperfine \
  './mybinary-without-pgo < benchmark_input.txt' \
  './mybinary-with-pgo < benchmark_input.txt'
```

**Common mistakes:**

1. **Non-representative workload**: Profiling tests instead of production patterns
2. **Forgetting to clean**: Old profile data can confuse the build
3. **Missing llvm-profdata**: Need LLVM tools installed
4. **Profile mismatch**: Code changed since profile was generated (warnings appear)

**CI/CD integration:**

```yaml
# GitHub Actions example
jobs:
  pgo-build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Install LLVM tools
        run: sudo apt-get install llvm

      - name: Instrumented build
        run: |
          RUSTFLAGS="-Cprofile-generate=/tmp/pgo" \
            cargo build --release

      - name: Gather profiles
        run: |
          ./target/release/mybinary < benchmarks/workload1.txt
          ./target/release/mybinary < benchmarks/workload2.txt

      - name: Merge profiles
        run: |
          llvm-profdata merge -o /tmp/pgo/merged.profdata /tmp/pgo/*.profraw

      - name: Optimized build
        run: |
          cargo clean
          RUSTFLAGS="-Cprofile-use=/tmp/pgo/merged.profdata" \
            cargo build --release
```

**Alternative: BOLT (post-link optimization):**

For even more optimization, consider BOLT after PGO:

```bash
# BOLT optimizes the final binary layout
# (separate from PGO, can be combined)
llvm-bolt ./target/release/mybinary \
  -o ./target/release/mybinary-bolt \
  --data=perf.fdata
```

**References:**

- [rustc Codegen Options - PGO](https://doc.rust-lang.org/rustc/codegen-options/index.html#profile-generate)
- [The Rust Performance Book](https://nnethercote.github.io/perf-book/build-configuration.html)
- [PGO in the Rust Compiler](https://blog.rust-lang.org/inside-rust/2020/11/11/exploring-pgo-for-the-rust-compiler.html)
- [llvm-profdata documentation](https://llvm.org/docs/CommandGuide/llvm-profdata.html)
