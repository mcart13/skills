---
title: Use repr(transparent) for FFI Newtypes
impact: HIGH
impactDescription: Guarantees layout compatibility for zero-cost FFI wrappers and enables safe type-erased operations
tags: unsafe, repr, transparent, ffi, newtype, performance
---

## Use repr(transparent) for FFI Newtypes

`#[repr(transparent)]` guarantees that a struct has the exact same memory layout as its single non-zero-sized field. This enables zero-cost newtype wrappers that are ABI-compatible with the inner type - essential for FFI and for safe transmutation between wrapper and inner type. Without it, Rust makes no guarantees about struct layout.

**Impact**: repr(transparent) benefits:

- **Zero overhead**: Wrapper has identical layout to inner type
- **FFI safety**: Can pass newtype where C expects inner type
- **Safe transmute**: Can convert between wrapper and inner
- **Type safety**: Strong types at compile time, no cost at runtime
- **Documentation**: Makes layout guarantee explicit and compiler-verified

**How repr(transparent) works:**

```
WITHOUT repr(transparent):
┌─────────────────────────────────────────────────────────────┐
│  struct Wrapper(Inner);                                     │
│                                                             │
│  Layout: UNSPECIFIED                                        │
│  - Compiler may add padding                                 │
│  - Alignment might differ                                  │
│  - Field offset could be non-zero                          │
│  - Different between compiler versions                     │
│                                                             │
│  FFI: UNSAFE - layout may not match C expectations         │
└─────────────────────────────────────────────────────────────┘

WITH repr(transparent):
┌─────────────────────────────────────────────────────────────┐
│  #[repr(transparent)]                                       │
│  struct Wrapper(Inner);                                     │
│                                                             │
│  Layout: IDENTICAL TO INNER                                 │
│  - Same size as Inner                                       │
│  - Same alignment as Inner                                  │
│  - Field at offset 0                                        │
│  - Guaranteed stable across compiler versions               │
│                                                             │
│  FFI: SAFE - can use Wrapper where Inner is expected       │
└─────────────────────────────────────────────────────────────┘

Memory visualization:
┌──────────────────────────────────────────────────────────────┐
│                                                              │
│  Inner (i32):     [b0][b1][b2][b3]         size=4, align=4  │
│                                                              │
│  Without repr:    [??][b0][b1][b2][b3][??] size=?, align=?  │
│                   (padding/layout unspecified)               │
│                                                              │
│  With repr:       [b0][b1][b2][b3]         size=4, align=4  │
│                   (identical to Inner)                       │
│                                                              │
└──────────────────────────────────────────────────────────────┘
```

**Incorrect (layout unspecified):**

```rust
// WRONG: Layout not guaranteed for FFI
struct FileDescriptor(i32);

extern "C" {
    fn read(fd: FileDescriptor, buf: *mut u8, count: usize) -> isize;
    // UNSAFE! FileDescriptor layout might not match i32
}

// WRONG: Transmute without repr guarantee
struct UserId(u64);

fn get_raw_id(id: UserId) -> u64 {
    unsafe { std::mem::transmute(id) }  // UB! Layout not guaranteed
}

// WRONG: Mixing repr(C) wrapper with non-repr inner
struct Point { x: f32, y: f32 }  // Default repr

#[repr(C)]  // This doesn't help!
struct PointWrapper(Point);  // Inner doesn't have guaranteed layout

// WRONG: Multiple non-ZST fields
#[repr(transparent)]  // ERROR: won't compile
struct BadWrapper {
    a: i32,
    b: i32,  // Two non-ZST fields
}
```

**Correct (repr(transparent)):**

```rust
// CORRECT: FFI-safe newtype wrapper
#[repr(transparent)]
struct FileDescriptor(i32);

extern "C" {
    fn read(fd: FileDescriptor, buf: *mut u8, count: usize) -> isize;
    // SAFE: FileDescriptor is guaranteed to have same layout as i32
}

impl FileDescriptor {
    pub fn new(fd: i32) -> Self {
        FileDescriptor(fd)
    }

    pub fn raw(&self) -> i32 {
        self.0
    }
}

// CORRECT: Safe transmutation with repr guarantee
#[repr(transparent)]
struct UserId(u64);

impl UserId {
    pub fn into_raw(self) -> u64 {
        // Safe: repr(transparent) guarantees layout match
        unsafe { std::mem::transmute(self) }
    }

    pub fn from_raw(raw: u64) -> Self {
        // Also safe due to repr(transparent)
        unsafe { std::mem::transmute(raw) }
    }
}

// CORRECT: Wrapper with ZST fields (allowed)
use std::marker::PhantomData;

#[repr(transparent)]
struct TypedId<T> {
    value: u64,
    _marker: PhantomData<T>,  // ZST, doesn't affect layout
}

// CORRECT: Full FFI wrapper pattern
#[repr(transparent)]
pub struct Handle(*mut std::ffi::c_void);

impl Handle {
    pub fn is_null(&self) -> bool {
        self.0.is_null()
    }
}

// Pass Handle directly to C functions expecting void*
extern "C" {
    fn some_c_function(h: Handle);  // Works!
}
```

**Common FFI wrapper patterns:**

```rust
// Pattern 1: Opaque handle types
#[repr(transparent)]
pub struct WindowHandle(*mut std::ffi::c_void);

// Safety: WindowHandle has same layout as *mut c_void
extern "C" {
    fn create_window() -> WindowHandle;
    fn destroy_window(h: WindowHandle);
}

impl WindowHandle {
    pub fn is_valid(&self) -> bool {
        !self.0.is_null()
    }
}

impl Drop for WindowHandle {
    fn drop(&mut self) {
        if !self.0.is_null() {
            unsafe { destroy_window(*self); }
        }
    }
}

// Pattern 2: Typed numeric IDs
#[repr(transparent)]
#[derive(Copy, Clone, Debug, PartialEq, Eq, Hash)]
pub struct UserId(u64);

#[repr(transparent)]
#[derive(Copy, Clone, Debug, PartialEq, Eq, Hash)]
pub struct OrderId(u64);

// Type safety: can't mix UserId and OrderId
fn get_user(_id: UserId) { }
fn get_order(_id: OrderId) { }

// get_user(OrderId(1));  // Compile error!

// Pattern 3: Non-null pointer wrapper
#[repr(transparent)]
pub struct NonNullHandle(*mut std::ffi::c_void);

impl NonNullHandle {
    pub fn new(ptr: *mut std::ffi::c_void) -> Option<Self> {
        if ptr.is_null() {
            None
        } else {
            Some(NonNullHandle(ptr))
        }
    }
}

// Pattern 4: Reference wrapper for lifetime tracking
#[repr(transparent)]
pub struct BorrowedStr<'a>(&'a std::ffi::CStr);

impl<'a> BorrowedStr<'a> {
    pub fn as_ptr(&self) -> *const std::ffi::c_char {
        self.0.as_ptr()
    }
}
```

**Slice and array patterns:**

```rust
#[repr(transparent)]
struct Meters(f64);

// Converting slices is safe due to repr(transparent)
fn meters_slice_to_f64(meters: &[Meters]) -> &[f64] {
    // Safe: Meters and f64 have identical layout
    unsafe {
        std::slice::from_raw_parts(
            meters.as_ptr() as *const f64,
            meters.len(),
        )
    }
}

fn f64_slice_to_meters(values: &[f64]) -> &[Meters] {
    // Safe: f64 and Meters have identical layout
    unsafe {
        std::slice::from_raw_parts(
            values.as_ptr() as *const Meters,
            values.len(),
        )
    }
}

// For mutable slices too
fn meters_slice_to_f64_mut(meters: &mut [Meters]) -> &mut [f64] {
    unsafe {
        std::slice::from_raw_parts_mut(
            meters.as_mut_ptr() as *mut f64,
            meters.len(),
        )
    }
}
```

**Combining with other repr attributes:**

```rust
// repr(transparent) is incompatible with repr(C)
// Use one or the other depending on your needs

// For single-field wrappers: use transparent
#[repr(transparent)]
struct SingleField(i32);

// For multi-field FFI structs: use repr(C)
#[repr(C)]
struct Point {
    x: f32,
    y: f32,
}

// For enum discriminants: repr(u8/u16/etc)
#[repr(u8)]
enum Status {
    Ok = 0,
    Error = 1,
}

// Combining repr(C) with repr(align)
#[repr(C, align(16))]
struct AlignedData {
    values: [f32; 4],
}
```

**When NOT to use repr(transparent):**

```rust
// 1. Multiple non-ZST fields (won't compile anyway)
// #[repr(transparent)]
// struct Bad(i32, i32);  // Error!

// 2. When you want to hide the inner type's ABI
struct HiddenLayout(i32);  // Intentionally unspecified

// 3. When the inner type doesn't have a stable ABI
struct RustType { /* Rust-only fields */ }
// #[repr(transparent)]  // Don't do this
// struct Wrapper(RustType);  // RustType has no ABI guarantee

// 4. When using with generics that might be ZST
#[repr(transparent)]
struct MaybeZst<T>(T);  // Fine, but be aware T might be ()

// 5. When you need padding/alignment control
// Use repr(C, align(N)) instead
```

**repr(transparent) with generics:**

```rust
use std::marker::PhantomData;

// Generic newtype with phantom data
#[repr(transparent)]
pub struct Id<T> {
    value: u64,
    _phantom: PhantomData<T>,
}

impl<T> Id<T> {
    pub fn new(value: u64) -> Self {
        Id { value, _phantom: PhantomData }
    }

    pub fn value(&self) -> u64 {
        self.value
    }
}

// Type-safe: Id<User> and Id<Order> are different types
struct User;
struct Order;

fn process_user(_id: Id<User>) { }
fn process_order(_id: Id<Order>) { }

// process_user(Id::<Order>::new(1));  // Compile error!

// Generic wrapper over arbitrary inner type
#[repr(transparent)]
pub struct Wrapper<T>(pub T);

// For FFI, T must also have a defined ABI
extern "C" {
    fn c_function(wrapped: Wrapper<i32>);  // OK: i32 has defined ABI
    // fn c_function(wrapped: Wrapper<String>);  // BAD: String has no C ABI
}
```

**Verification and safety:**

```rust
#[repr(transparent)]
struct MyWrapper(i32);

// Compile-time verification
const _: () = {
    assert!(std::mem::size_of::<MyWrapper>() == std::mem::size_of::<i32>());
    assert!(std::mem::align_of::<MyWrapper>() == std::mem::align_of::<i32>());
};

// These transmutes are safe due to repr(transparent)
fn wrapper_to_inner(w: MyWrapper) -> i32 {
    unsafe { std::mem::transmute(w) }
}

fn inner_to_wrapper(i: i32) -> MyWrapper {
    unsafe { std::mem::transmute(i) }
}

// Preferred: just access the field
fn wrapper_to_inner_safe(w: MyWrapper) -> i32 {
    w.0  // No unsafe needed!
}

fn inner_to_wrapper_safe(i: i32) -> MyWrapper {
    MyWrapper(i)  // No unsafe needed!
}
```

**Common mistakes:**

1. **Assuming layout without repr**: Default struct layout is unspecified
2. **Using repr(C) when transparent is needed**: repr(C) for single field is wasteful
3. **Multiple non-ZST fields**: repr(transparent) only allows one
4. **FFI with non-ABI-stable inner type**: Inner must have defined C ABI
5. **Forgetting PhantomData is ZST**: It's allowed in repr(transparent)
6. **Transmuting without repr guarantee**: Always verify layout is guaranteed

**Finding missing repr(transparent):**

```bash
# Find newtype structs that might need repr(transparent)
rg "struct \w+\([^)]+\);" src/

# Find FFI functions using custom types
rg "extern \"C\"" -A 10 src/ | grep -E "fn \w+\("

# Verify sizes match (add as tests)
# assert_eq!(size_of::<Wrapper>(), size_of::<Inner>());

# Use clippy lints
cargo clippy -- -W clippy::transmute_undefined_repr
```

**References:**

- [repr(transparent)](https://doc.rust-lang.org/reference/type-layout.html#the-transparent-representation)
- [The Rustonomicon - repr](https://doc.rust-lang.org/nomicon/other-reprs.html)
- [FFI Guide](https://doc.rust-lang.org/nomicon/ffi.html)
