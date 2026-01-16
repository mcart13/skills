---
title: Avoid Unnecessary Clone
impact: HIGH
impactDescription: Clone allocates and copies; borrow when ownership isn't required
tags: alloc, clone, borrow, ownership, cow, performance
---

## Avoid Unnecessary Clone

Every `.clone()` on a heap-allocated type triggers an allocation and a copy. In hot paths, unnecessary clones can dominate runtime. The Rust ownership system makes it clear when you actually need ownership vs when borrowing suffices. Prefer borrowing; use `Cow` for mixed ownership scenarios.

**Impact**: Avoiding unnecessary clones:

- Allocation: Each String clone allocates heap memory
- Copying: Each clone copies the entire contents
- For 1KB strings cloned 1M times: 1GB of allocations avoided
- **Caveat**: Clone on `Copy` types (i32, f64) is free - this is about heap types

**The cost hierarchy:**

```rust
// FREE - no allocation, no copy
fn use_ref(s: &str) { }
let s = String::from("hello");
use_ref(&s);  // Just passes a pointer

// FREE - Copy types are stack-copied (fast)
let x: i32 = 42;
let y = x;  // Copy, not Clone - no heap allocation

// EXPENSIVE - allocates and copies
fn take_owned(s: String) { }
let s = String::from("hello");
take_owned(s.clone());  // Allocates new String, copies bytes
```

**Incorrect (unnecessary clone):**

```rust
fn process(data: &User) -> String {
    // WRONG: Cloning just to return - creates unnecessary copy
    data.name.clone()
}

fn search(items: &[Item], query: &str) {
    for item in items {
        // WRONG: Cloning in a loop - N allocations
        let name = item.name.clone();
        if name.contains(query) {
            println!("{}", name);
        }
    }
}
```

**Correct (borrow when possible):**

```rust
fn process(data: &User) -> &str {
    // CORRECT: Return a reference, no allocation
    &data.name
}

fn search(items: &[Item], query: &str) {
    for item in items {
        // CORRECT: Borrow the name, no allocation
        if item.name.contains(query) {
            println!("{}", item.name);
        }
    }
}
```

**When clone IS necessary:**

```rust
// 1. Storing in a new data structure that outlives the source
fn collect_names(users: &[User]) -> Vec<String> {
    users.iter().map(|u| u.name.clone()).collect()
    // Need to clone - Vec will outlive the &[User] reference
}

// 2. Sending to another thread
let data = Arc::new(data);  // Not clone, but similar - shared ownership
let handle = thread::spawn(move || use_data(data));

// 3. When the API requires owned data
fn external_api(s: String);  // You can't change this signature
external_api(my_string.clone());  // Clone required

// 4. When you'll mutate the data
let mut copy = original.clone();
copy.modify();  // Can't modify borrowed data
```

**The middle ground: Cow (Clone on Write):**

```rust
use std::borrow::Cow;

// Cow lets you defer cloning until you actually need to mutate
fn process_maybe_modify(input: &str, should_modify: bool) -> Cow<'_, str> {
    if should_modify {
        // Only clone when we actually need to modify
        let mut owned = input.to_string();
        owned.push_str(" modified");
        Cow::Owned(owned)
    } else {
        // No clone - just return a reference
        Cow::Borrowed(input)
    }
}

// 90% of calls don't modify -> 90% fewer allocations
```

**Cow in practice:**

```rust
// Function that normalizes strings - most are already normalized
fn normalize(s: &str) -> Cow<'_, str> {
    if s.chars().all(|c| c.is_ascii_lowercase()) {
        Cow::Borrowed(s)  // Already normalized, no allocation
    } else {
        Cow::Owned(s.to_lowercase())  // Needs work, allocate
    }
}

// Process 1M strings where 99% are already normalized
for s in strings {
    let normalized = normalize(&s);
    // Only 1% trigger allocation instead of 100%
}
```

**Detecting unnecessary clones:**

```bash
# Search for .clone() calls
rg "\.clone\(\)" src/

# For each one, ask:
# 1. Is this in a hot path?
# 2. Could I use a reference instead?
# 3. Does the downstream code actually need ownership?
```

**Common patterns to refactor:**

```rust
// BEFORE: Clone to iterate
for item in items.clone() {  // Clones entire Vec!
    process(item);
}
// AFTER: Borrow to iterate
for item in &items {
    process(item);
}

// BEFORE: Clone to pass to function
fn process(data: Vec<i32>) { }
process(my_vec.clone());
// AFTER: Take a reference
fn process(data: &[i32]) { }
process(&my_vec);

// BEFORE: Clone for HashMap key
let key = user.name.clone();
map.insert(key, value);
// AFTER: If user outlives map, borrow
// Or consider interning strings for repeated keys
```

**When NOT to avoid clone:**

```rust
// Clone is correct for Copy types - it's just a copy
let x: i32 = expensive_calculation();
let y = x.clone();  // Same as y = x, it's fine

// Clone is correct for small types
let small = SmallStruct { a: 1, b: 2 };
let copy = small.clone();  // Probably fine - profile before optimizing

// Clone is correct when you need true independence
let mut a = data.clone();
let mut b = data.clone();
// Now a and b can be modified independently
```

**Rc/Arc: Shared ownership without cloning:**

```rust
use std::rc::Rc;
use std::sync::Arc;

// Instead of cloning large data for multiple owners:
let data = Rc::new(large_struct);  // Single heap allocation

let ref1 = Rc::clone(&data);  // Cheap: just increments counter
let ref2 = Rc::clone(&data);  // Cheap: just increments counter
// All three share the same heap allocation

// For thread-safety, use Arc instead of Rc
let data = Arc::new(large_struct);
let ref1 = Arc::clone(&data);
```

**Common mistakes:**

1. **Cloning to satisfy borrow checker**: Often a design issue - restructure code
2. **Cloning in loops**: Almost always avoidable with references
3. **Cloning HashMap keys**: Consider interned strings or indices
4. **Cloning for println!**: References work in format strings

**References:**

- [std::borrow::Cow](https://doc.rust-lang.org/std/borrow/enum.Cow.html)
- [The Rust Performance Book](https://nnethercote.github.io/perf-book/heap-allocations.html)
