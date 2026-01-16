---
title: Use panic = "abort" for Smaller Binaries
impact: CRITICAL
impactDescription: 3-10% smaller binaries, slightly faster panics, incompatible with catch_unwind
tags: build, panic, abort, binary-size, unwind, optimization
---

## Use panic = "abort" for Smaller Binaries

By default, Rust compiles with `panic = "unwind"`, which includes unwinding tables and cleanup code so that destructors run and `catch_unwind` works. If you don't need to catch panics, `panic = "abort"` eliminates this overhead, producing smaller and slightly faster binaries.

**Impact**: Switching from unwind to abort:

- Binary size: 3-10% smaller (no unwind tables, no landing pads)
- Panic speed: Immediate termination vs stack unwinding
- Compile time: Slightly faster (less code generated)
- **Trade-off**: Cannot catch panics with `catch_unwind`, FFI cleanup may not run

**Incorrect (panic = "unwind" - includes unwinding overhead):**

```toml
# Cargo.toml
[profile.release]
panic = "unwind"  # Default - includes unwind tables
```

**Correct (panic = "abort" for smaller binaries):**

```toml
# Cargo.toml
[profile.release]
panic = "abort"  # Immediate termination, no unwind overhead
```

**What the compiler generates:**

```rust
// With panic = "unwind":
fn process() {
    let file = File::open("data.txt").unwrap();  // May panic
    // Compiler generates:
    // - Landing pad for stack unwinding
    // - Cleanup code to run Drop for `file`
    // - Unwind tables for debuggers/catch_unwind
}

// With panic = "abort":
fn process() {
    let file = File::open("data.txt").unwrap();  // May panic
    // Compiler generates:
    // - Direct call to abort() on panic
    // - No landing pads
    // - No unwind tables
}
```

**Real-world binary size impact:**

```bash
# Example: Medium CLI application
# With panic = "unwind"
cargo build --release
ls -la target/release/mycli  # 4.2 MB

# With panic = "abort"
cargo build --release
ls -la target/release/mycli  # 3.9 MB (-7%)

# Combined with other optimizations:
[profile.release]
panic = "abort"
lto = "thin"
codegen-units = 1
strip = "symbols"
# Binary: 2.1 MB (50% of original)
```

**When NOT to use panic = "abort":**

- **Libraries**: Users might need `catch_unwind` for their use cases
- **FFI with C++ exceptions**: Unwinding may be needed for C++ destructors
- **Long-running services that catch panics**: Web servers that recover from handler panics
- **Testing with `should_panic`**: Tests that check for panics need unwinding

```rust
// This code requires panic = "unwind"
use std::panic::catch_unwind;

fn safe_compute(input: i32) -> Result<i32, ()> {
    catch_unwind(|| {
        risky_computation(input)  // Might panic
    }).map_err(|_| ())
}
```

**The middle ground - per-profile settings:**

```toml
# Cargo.toml

# Development - need backtraces and catch_unwind for debugging
[profile.dev]
panic = "unwind"

# Tests - need should_panic to work
[profile.test]
panic = "unwind"

# Release - optimize for size and speed
[profile.release]
panic = "abort"
```

**Interaction with std::panic::catch_unwind:**

```rust
use std::panic;

fn main() {
    // With panic = "abort", this is UNDEFINED BEHAVIOR
    // The process will abort before catch_unwind can catch anything
    let result = panic::catch_unwind(|| {
        panic!("oops");
    });

    // This code will never execute with panic = "abort"
    match result {
        Ok(_) => println!("no panic"),
        Err(_) => println!("caught panic"),
    }
}
```

**Interaction with Drop:**

```rust
struct CleanupRequired {
    resource: SomeResource,
}

impl Drop for CleanupRequired {
    fn drop(&mut self) {
        // With panic = "unwind": This runs during unwinding
        // With panic = "abort": This DOES NOT run if we're panicking
        self.resource.cleanup();
    }
}

fn risky() {
    let guard = CleanupRequired { resource: acquire() };
    might_panic();
    // If might_panic() panics:
    // - unwind: guard.drop() runs
    // - abort: process terminates, drop() doesn't run
}
```

**Best practice for services:**

```rust
// Instead of relying on catch_unwind, handle errors explicitly
fn handle_request(req: Request) -> Response {
    // Don't do this (relies on catch_unwind):
    // catch_unwind(|| process_request(req)).unwrap_or(error_response())

    // Do this (explicit error handling):
    match process_request(req) {
        Ok(response) => response,
        Err(e) => {
            log::error!("Request failed: {}", e);
            error_response(e)
        }
    }
}
```

**Common mistakes:**

1. **Using abort in libraries**: Breaks users who need catch_unwind
2. **Forgetting about FFI cleanup**: C++ destructors may not run
3. **Not testing with both modes**: Panic behavior differs significantly
4. **Relying on Drop during panics**: With abort, Drop doesn't run on panic

**How to check if your code needs unwind:**

```bash
# Search for catch_unwind usage
grep -r "catch_unwind" src/

# Search for should_panic tests
grep -r "should_panic" tests/

# If neither found, panic = "abort" is safe
```

**The complete size-optimized profile:**

```toml
[profile.release]
opt-level = "z"       # Optimize for size
lto = "fat"           # Maximum dead code elimination
codegen-units = 1     # Best optimization
panic = "abort"       # No unwind tables
strip = "symbols"     # Remove symbol table

# For maximum size reduction, also consider:
# - cargo-bloat to find large dependencies
# - #![no_std] if you don't need std
```

**References:**

- [Cargo Profiles - panic](https://doc.rust-lang.org/cargo/reference/profiles.html#panic)
- [std::panic::catch_unwind](https://doc.rust-lang.org/std/panic/fn.catch_unwind.html)
- [The Rust Performance Book](https://nnethercote.github.io/perf-book/build-configuration.html)
- [min-sized-rust](https://github.com/johnthagen/min-sized-rust)
