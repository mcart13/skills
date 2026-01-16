---
title: Use repr(transparent) for Newtypes
impact: MEDIUM
impactDescription: Guarantees zero-cost abstraction, enables safe FFI and transmutes
tags: data, repr, transparent, newtype, ffi, layout, performance
---

## Use repr(transparent) for Newtypes

`#[repr(transparent)]` guarantees that a single-field struct has exactly the same memory layout and ABI as its inner type. Without this attribute, Rust makes no guarantees about struct layout. This is critical for newtypes used in FFI, transmutes, or when you need guaranteed zero overhead.

**Impact**: repr(transparent) provides:

- Layout guarantee: Identical to inner type (zero overhead)
- ABI compatibility: Safe to pass to FFI expecting inner type
- Transmute safety: Safe to transmute between wrapper and inner
- Optimization: Compiler knows layout, may optimize better

**What repr(transparent) guarantees:**

```rust
// Without repr(transparent):
struct UserId(u64);
// Layout is UNSPECIFIED. Rust may add padding, reorder, etc.
// In practice, current Rust likely gives same layout, but NO GUARANTEE.

// With repr(transparent):
#[repr(transparent)]
struct UserId(u64);
// GUARANTEED: Same size, alignment, and ABI as u64
// Safe to: transmute, pass to FFI, use in unions
```

**Memory layout visualization:**

```
#[repr(transparent)]
struct Meters(f64);

Memory layout (guaranteed):
Meters: [f64]
f64:    [f64]
        ↑ Identical!

Without repr(transparent):
struct Meters(f64);

Memory layout (unspecified):
Meters: [???] (probably [f64], but not guaranteed)
f64:    [f64]
```

**When to use repr(transparent):**

```rust
// 1. FFI wrappers
#[repr(transparent)]
pub struct Handle(*mut c_void);

extern "C" {
    fn create_handle() -> Handle;  // Safe: Handle has same ABI as *mut c_void
    fn destroy_handle(h: Handle);
}

// 2. Type-safe wrappers that must be zero-cost
#[repr(transparent)]
pub struct NonEmptyString(String);  // Same layout as String

// 3. Marker types for compile-time safety
#[repr(transparent)]
pub struct Validated<T>(T);  // Zero overhead validation marker

// 4. Newtypes that will be transmuted
#[repr(transparent)]
pub struct Le32(u32);  // Little-endian u32

impl Le32 {
    pub fn from_slice(bytes: &[u8]) -> &[Le32] {
        // Safe because repr(transparent) guarantees layout
        unsafe { std::mem::transmute(bytes) }
    }
}
```

**Incorrect (layout not guaranteed):**

```rust
// WRONG: No layout guarantee for FFI
struct Handle(*mut c_void);

extern "C" {
    fn create_handle() -> Handle;  // UNSAFE: Layout might differ
}

// WRONG: Transmute without layout guarantee
struct Wrapper(u64);

fn dangerous(values: &[u64]) -> &[Wrapper] {
    // UNDEFINED BEHAVIOR: Wrapper layout not guaranteed to match u64
    unsafe { std::mem::transmute(values) }
}
```

**Correct (guaranteed layout):**

```rust
// CORRECT: Layout guaranteed for FFI
#[repr(transparent)]
struct Handle(*mut c_void);

extern "C" {
    fn create_handle() -> Handle;  // Safe: identical to *mut c_void
}

// CORRECT: Safe transmute with repr(transparent)
#[repr(transparent)]
struct Wrapper(u64);

fn safe(values: &[u64]) -> &[Wrapper] {
    // Safe: Wrapper guaranteed to have same layout as u64
    unsafe { std::mem::transmute(values) }
}
```

**Multiple fields with repr(transparent):**

```rust
// repr(transparent) allows additional zero-sized fields

#[repr(transparent)]
struct Tagged<T> {
    value: T,
    _marker: PhantomData<SomeType>,  // Zero-sized, allowed
}
// Layout identical to T

// But NOT multiple non-zero-sized fields:
// #[repr(transparent)]
// struct Invalid {
//     a: u64,
//     b: u32,  // ERROR: multiple non-zero-sized fields
// }
```

**Common newtype patterns:**

```rust
use std::marker::PhantomData;

// Pattern 1: Units and measurements
#[repr(transparent)]
pub struct Meters(pub f64);

#[repr(transparent)]
pub struct Seconds(pub f64);

impl Meters {
    pub fn as_f64(self) -> f64 { self.0 }
}

// Pattern 2: ID types
#[repr(transparent)]
pub struct UserId(pub u64);

#[repr(transparent)]
pub struct OrderId(pub u64);

// Pattern 3: Validated wrappers
#[repr(transparent)]
pub struct NonEmpty<T>(T);

impl<T> NonEmpty<Vec<T>> {
    pub fn new(v: Vec<T>) -> Option<Self> {
        if v.is_empty() { None } else { Some(Self(v)) }
    }
}

// Pattern 4: Branded types (phantom type)
#[repr(transparent)]
pub struct Branded<T, Brand> {
    value: T,
    _brand: PhantomData<Brand>,
}
```

**FFI safety with repr(transparent):**

```rust
// C function expects raw pointer
// extern void process(void* data);

#[repr(transparent)]
pub struct OpaquePtr(*mut std::ffi::c_void);

extern "C" {
    fn process(data: OpaquePtr);  // Safe: same ABI as *mut c_void
}

// Can safely create from raw pointer
impl OpaquePtr {
    pub fn new(ptr: *mut std::ffi::c_void) -> Self {
        Self(ptr)
    }

    pub fn as_ptr(self) -> *mut std::ffi::c_void {
        self.0
    }
}
```

**Transmuting with repr(transparent):**

```rust
#[repr(transparent)]
pub struct Wrapper(u32);

impl Wrapper {
    // Safe slice conversion
    pub fn slice_from_u32(slice: &[u32]) -> &[Wrapper] {
        // SAFETY: Wrapper has repr(transparent) over u32
        unsafe { std::mem::transmute(slice) }
    }

    pub fn slice_to_u32(slice: &[Wrapper]) -> &[u32] {
        // SAFETY: Wrapper has repr(transparent) over u32
        unsafe { std::mem::transmute(slice) }
    }

    // Safe single-value conversion
    pub fn from_u32(value: u32) -> Wrapper {
        // No transmute needed - can just construct
        Wrapper(value)
    }
}
```

**When NOT to use repr(transparent):**

```rust
// 1. Internal types that won't be FFI'd or transmuted
// repr(transparent) is unnecessary overhead in documentation
struct InternalId(u64);  // Fine without repr

// 2. Types that intentionally have different layout
#[repr(C)]
struct CCompatible {
    a: u32,
    b: u32,
}

// 3. Types where you want Rust to optimize layout
struct OptimizedStruct {
    flag: bool,
    data: u64,  // Rust may reorder for better packing
}
```

**Performance considerations:**

```rust
// repr(transparent) itself has NO runtime cost
// It's purely a compile-time guarantee

// But it ENABLES optimizations:

#[repr(transparent)]
struct Meters(f64);

fn sum_meters(values: &[Meters]) -> Meters {
    // Compiler knows Meters is just f64
    // Can use SIMD for f64 operations
    Meters(values.iter().map(|m| m.0).sum())
}

// Without repr(transparent), compiler might be more conservative
```

**Interaction with other repr attributes:**

```rust
// repr(transparent) is exclusive - can't combine with repr(C), repr(packed), etc.

// This is INVALID:
// #[repr(transparent, C)]  // ERROR
// struct Invalid(u64);

// If you need C layout with multiple fields, use repr(C):
#[repr(C)]
struct CStruct {
    a: u32,
    b: u32,
}
```

**Common mistakes:**

1. **Assuming layout without repr**: Default layout is unspecified
2. **Using repr(transparent) on multi-field structs**: Only one non-ZST field allowed
3. **FFI without repr(transparent)**: Undefined behavior risk
4. **Combining with other repr attributes**: They're mutually exclusive

**Detecting missing repr(transparent):**

```bash
# Find newtypes that might need repr(transparent)
rg "struct \w+\([^,)]+\);" src/  # Single-field tuple structs

# Check FFI boundaries for non-repr types
rg "extern.*fn.*-> \w+" src/  # Return types in extern blocks
```

**References:**

- [The Rustonomicon - repr(transparent)](https://doc.rust-lang.org/nomicon/other-reprs.html#reprtransparent)
- [RFC 1758 - repr(transparent)](https://rust-lang.github.io/rfcs/1758-repr-transparent.html)
- [Type Layout - Rust Reference](https://doc.rust-lang.org/reference/type-layout.html)
