---
title: Avoid transmute When Safer Options Exist
impact: CORRECTNESS
impactDescription: transmute is the most dangerous unsafe operation, prefer type-safe alternatives for zero-cost conversions
tags: unsafe, transmute, type-punning, correctness, safety
---

## Avoid transmute When Safer Options Exist

`std::mem::transmute` reinterprets the bits of one type as another type. It's the most dangerous unsafe operation in Rust - it can produce invalid values, violate invariants, cause UB, and create security vulnerabilities. In most cases, safer alternatives exist that provide the same zero-cost conversion without the foot-guns.

**Impact**: transmute dangers:

- **Zero runtime cost**: Same as safe alternatives, but much more dangerous
- **Type system bypass**: Can create invalid values
- **Silent corruption**: No runtime checks, bugs may only appear later
- **Security**: Can break memory safety guarantees
- **Maintenance**: Future type changes silently break transmutes

**The transmute danger spectrum:**

```
SAFE ALTERNATIVES (prefer these):
┌─────────────────────────────────────────────────────────────┐
│  as casts           - numeric conversions, pointer casts   │
│  to_ne_bytes()      - integer to bytes                     │
│  from_ne_bytes()    - bytes to integer                     │
│  from_bits()        - float from raw bits                  │
│  to_bits()          - float to raw bits                    │
│  ptr::cast()        - pointer type casts                   │
│  slice::from_raw_parts() - slice construction              │
│  String::from_utf8_unchecked() - bytes to String          │
└─────────────────────────────────────────────────────────────┘

SOMETIMES NECESSARY (careful analysis required):
┌─────────────────────────────────────────────────────────────┐
│  transmute          - layout-compatible type conversion     │
│  transmute_copy     - like transmute but doesn't move      │
│  ptr::read/write    - manual memory operations             │
└─────────────────────────────────────────────────────────────┘

WHAT CAN GO WRONG WITH TRANSMUTE:
┌─────────────────────────────────────────────────────────────┐
│  1. Size mismatch: transmute<[u8; 4], [u8; 8]> - UB!       │
│  2. Invalid values: transmute<u8, bool>(2) - UB!           │
│  3. Lifetime: transmute<&'a T, &'static T> - dangling ref │
│  4. Alignment: transmute<&u8, &u64> - misaligned read     │
│  5. Padding: struct layout differences across platforms   │
│  6. Invariants: NonZero, NonNull, etc.                    │
└─────────────────────────────────────────────────────────────┘
```

**Incorrect (transmute for common conversions):**

```rust
use std::mem::transmute;

// WRONG: Integer to bytes (use to_ne_bytes)
fn int_to_bytes_bad(val: u32) -> [u8; 4] {
    unsafe { transmute(val) }
}
// Risk: Endianness confusion, maintenance burden

// WRONG: Bytes to integer (use from_ne_bytes)
fn bytes_to_int_bad(bytes: [u8; 4]) -> u32 {
    unsafe { transmute(bytes) }
}

// WRONG: Float bit manipulation (use to_bits/from_bits)
fn float_bits_bad(f: f32) -> u32 {
    unsafe { transmute(f) }
}

// WRONG: Pointer casts (use as or ptr::cast)
fn ptr_cast_bad<T, U>(ptr: *const T) -> *const U {
    unsafe { transmute(ptr) }
}

// WRONG: Slice conversion (use from_raw_parts)
fn slice_cast_bad(slice: &[u8]) -> &[u32] {
    unsafe { transmute(slice) }  // Size can differ!
}

// WRONG: Enum to int (use as cast or explicit repr)
#[repr(u8)]
enum Color { Red = 0, Green = 1, Blue = 2 }
fn color_to_u8_bad(c: Color) -> u8 {
    unsafe { transmute(c) }  // Just use `c as u8`
}

// WRONG: Extending lifetime
fn extend_lifetime_bad<'a>(s: &'a str) -> &'static str {
    unsafe { transmute(s) }  // Creates dangling reference!
}
```

**Correct (safe alternatives):**

```rust
// CORRECT: Integer to bytes
fn int_to_bytes_good(val: u32) -> [u8; 4] {
    val.to_ne_bytes()  // or to_le_bytes(), to_be_bytes()
}

// CORRECT: Bytes to integer
fn bytes_to_int_good(bytes: [u8; 4]) -> u32 {
    u32::from_ne_bytes(bytes)
}

// CORRECT: Float bit manipulation
fn float_to_bits_good(f: f32) -> u32 {
    f.to_bits()
}

fn bits_to_float_good(bits: u32) -> f32 {
    f32::from_bits(bits)
}

// CORRECT: Pointer casts
fn ptr_cast_good<T, U>(ptr: *const T) -> *const U {
    ptr as *const U  // or ptr.cast::<U>()
}

// CORRECT: Slice conversion (with proper size calculation)
fn slice_u8_to_u32(bytes: &[u8]) -> &[u32] {
    assert!(bytes.len() % 4 == 0);
    assert!(bytes.as_ptr() as usize % std::mem::align_of::<u32>() == 0);
    unsafe {
        std::slice::from_raw_parts(
            bytes.as_ptr() as *const u32,
            bytes.len() / 4,
        )
    }
}

// CORRECT: Enum to int
#[repr(u8)]
enum Color { Red = 0, Green = 1, Blue = 2 }
fn color_to_u8_good(c: Color) -> u8 {
    c as u8  // Safe, well-defined for #[repr(u8)]
}

// CORRECT: Keep lifetime intact or use owned data
fn safe_string_handling(s: &str) -> String {
    s.to_owned()  // No lifetime tricks needed
}
```

**When transmute IS appropriate:**

```rust
use std::mem::transmute;

// CASE 1: repr(transparent) newtype conversion
#[repr(transparent)]
struct Meters(f64);

fn meters_to_f64(m: Meters) -> f64 {
    // Safe: repr(transparent) guarantees same layout
    unsafe { transmute(m) }
}
// But prefer: m.0 (field access is clearer)

// CASE 2: Converting between layout-compatible types
#[repr(C)]
struct Point2D { x: f32, y: f32 }
#[repr(C)]
struct Complex { real: f32, imag: f32 }

fn point_to_complex(p: Point2D) -> Complex {
    // Same layout guaranteed by #[repr(C)]
    unsafe { transmute(p) }
}

// CASE 3: Function pointer conversions (careful!)
type FnPtr = fn(i32) -> i32;
fn fn_ptr_to_usize(f: FnPtr) -> usize {
    unsafe { transmute(f) }  // For FFI/inspection
}

// CASE 4: Union-like access (but prefer actual unions)
fn inspect_float(f: f64) -> (u32, u32) {
    // Extract high and low 32 bits
    let bits: u64 = f.to_bits();  // Prefer this
    ((bits >> 32) as u32, bits as u32)
}
```

**The transmute_copy alternative:**

```rust
use std::mem::transmute_copy;

// transmute moves the value
// transmute_copy copies the bits without moving

struct Large([u8; 1000]);

fn inspect_without_move(large: &Large) -> [u8; 1000] {
    // Copy the bytes without moving ownership
    unsafe { transmute_copy(large) }
}

// Useful when you can't move the original value
// But still dangerous - same constraints apply
```

**Common transmute pitfalls:**

```rust
// PITFALL 1: Size mismatch (compile error, thankfully)
// let bad: [u8; 8] = transmute::<u32, [u8; 8]>(42);  // Won't compile

// PITFALL 2: Invalid enum variant
#[repr(u8)]
enum Bool { False = 0, True = 1 }
fn bad_bool() -> Bool {
    unsafe { transmute::<u8, Bool>(2) }  // UB! 2 is not a valid Bool
}

// PITFALL 3: Invalid reference
fn bad_ref() -> &'static str {
    let s = String::from("hello");
    unsafe { transmute::<&str, &'static str>(s.as_str()) }
    // UB! s is dropped, reference is dangling
}

// PITFALL 4: Alignment violation
fn bad_alignment(bytes: &[u8]) -> &u64 {
    // bytes might not be 8-byte aligned!
    unsafe { transmute::<&u8, &u64>(&bytes[0]) }  // UB!
}

// PITFALL 5: Non-nullable types
fn bad_option() -> Option<Box<i32>> {
    unsafe { transmute::<*const i32, Option<Box<i32>>>(std::ptr::null()) }
    // UB! Box is non-null, but we just made a null one
}

// PITFALL 6: Padding bytes
#[repr(C)]
struct Padded { a: u8, b: u32 }  // Has 3 padding bytes after a
fn inspect_padding(p: &Padded) -> [u8; 8] {
    unsafe { transmute_copy(p) }
    // Padding bytes are uninitialized! Reading them is UB
}
```

**Safe patterns for type punning:**

```rust
// Pattern 1: Byte conversion with explicit endianness
fn pack_struct(x: u32, y: u32) -> [u8; 8] {
    let mut result = [0u8; 8];
    result[0..4].copy_from_slice(&x.to_le_bytes());
    result[4..8].copy_from_slice(&y.to_le_bytes());
    result
}

// Pattern 2: Using bytemuck crate (safe transmutes)
use bytemuck::{Pod, Zeroable, cast};

#[derive(Copy, Clone, Pod, Zeroable)]
#[repr(C)]
struct Vertex {
    pos: [f32; 3],
    color: [f32; 4],
}

fn vertices_to_bytes(vertices: &[Vertex]) -> &[u8] {
    bytemuck::cast_slice(vertices)  // Safe!
}

// Pattern 3: zerocopy crate for safe transmutes
use zerocopy::{AsBytes, FromBytes};

#[derive(AsBytes, FromBytes)]
#[repr(C)]
struct Header {
    magic: u32,
    version: u16,
    flags: u16,
}

fn parse_header(bytes: &[u8; 8]) -> Header {
    Header::read_from(bytes).unwrap()  // Safe!
}
```

**When NOT to use transmute:**

```rust
// 1. Numeric conversions - use as or From/Into
let x: i32 = unsafe { transmute::<f32, i32>(1.0) };  // NO
let x: i32 = 1.0f32.to_bits() as i32;                // YES

// 2. Pointer casts - use as or cast()
let p: *const u8 = unsafe { transmute(some_ptr) };   // NO
let p: *const u8 = some_ptr as *const u8;            // YES

// 3. Slice conversions - use from_raw_parts
let s: &[u32] = unsafe { transmute(byte_slice) };    // NO (wrong length!)
let s: &[u32] = slice::from_raw_parts(...);          // YES

// 4. String conversions - use from_utf8_unchecked
let s: String = unsafe { transmute(bytes) };         // NO
let s: String = String::from_utf8_unchecked(bytes);  // YES (if valid UTF-8)

// 5. Option/Result unwrapping - use unwrap_unchecked
let x: T = unsafe { transmute(some_option) };        // NO
let x: T = unsafe { some_option.unwrap_unchecked() };// YES
```

**Checking transmute safety:**

```rust
// Compile-time size check
const _: () = {
    assert!(std::mem::size_of::<Source>() == std::mem::size_of::<Target>());
};

// Runtime alignment check
fn safe_transmute<S, T>(src: &S) -> &T {
    assert_eq!(std::mem::size_of::<S>(), std::mem::size_of::<T>());
    assert_eq!(std::mem::align_of::<S>(), std::mem::align_of::<T>());
    unsafe { &*(src as *const S as *const T) }
}

// Use MIRI to catch UB
// MIRIFLAGS="-Zmiri-disable-isolation" cargo +nightly miri test
```

**Common mistakes:**

1. **Using transmute for simple conversions**: as casts, to_bytes, etc. exist
2. **Forgetting alignment requirements**: References must be aligned
3. **Invalid enum/bool values**: Not all bit patterns are valid
4. **Lifetime extension**: Creates dangling references
5. **Platform-dependent layout**: Non-repr(C) structs vary across platforms
6. **Padding bytes**: Uninitialized, reading is UB

**Linting transmute:**

```bash
# Clippy has several transmute lints
cargo clippy -- \
  -W clippy::transmute_ptr_to_ptr \
  -W clippy::transmute_int_to_char \
  -W clippy::transmute_bytes_to_str \
  -W clippy::transmute_float_to_int \
  -W clippy::useless_transmute

# Find all transmute usage
rg "transmute" src/

# Check with MIRI for UB
MIRIFLAGS="-Zmiri-disable-isolation" cargo +nightly miri test
```

**References:**

- [std::mem::transmute](https://doc.rust-lang.org/std/mem/fn.transmute.html)
- [The Rustonomicon - Transmutes](https://doc.rust-lang.org/nomicon/transmutes.html)
- [bytemuck crate](https://docs.rs/bytemuck/latest/bytemuck/)
- [zerocopy crate](https://docs.rs/zerocopy/latest/zerocopy/)
