---
title: Preallocate String Capacity
impact: HIGH
impactDescription: Eliminates O(log n) reallocations, 2-4x faster for known-size string building
tags: alloc, string, capacity, reallocation, performance
---

## Preallocate String Capacity

When you know (or can estimate) the final size of a String, use `String::with_capacity()` to allocate once up front. Without preallocation, String doubles its capacity each time it fills up, causing O(log n) reallocations and copies. For a 100KB string built incrementally, that's ~17 reallocations avoided.

**Impact**: Preallocation benefits:

- Allocations: O(log n) reallocations reduced to 1
- Performance: 2-4x faster for large string building
- Memory: No overallocation from capacity doubling
- Predictability: No surprise latency spikes during string operations

**How String grows without preallocation:**

```
String::new() then push_str to build 10KB:

Capacity:  0 → 8 → 16 → 32 → 64 → 128 → 256 → ... → 16384
           ↑   ↑    ↑    ↑    ↑     ↑     ↑           ↑
        alloc alloc ... (14 allocations, 13 copies of growing data)

String::with_capacity(10240) then push_str to build 10KB:
Capacity: 10240
          ↑
       1 allocation, 0 copies
```

**Incorrect (repeated reallocations):**

```rust
// Creates ~17 allocations for 100KB string
fn build_html(items: &[Item]) -> String {
    let mut html = String::new();  // Starts at 0 capacity
    html.push_str("<ul>\n");
    for item in items {  // 1000 items
        html.push_str(&format!("  <li>{}</li>\n", item.name));  // +30 bytes each
    }
    html.push_str("</ul>");
    html
}
```

**Correct (single allocation):**

```rust
fn build_html(items: &[Item]) -> String {
    // Estimate: 10 bytes header + 30 bytes per item + 10 bytes footer
    let estimated_size = 20 + items.len() * 30;
    let mut html = String::with_capacity(estimated_size);

    html.push_str("<ul>\n");
    for item in items {
        html.push_str("  <li>");
        html.push_str(&item.name);
        html.push_str("</li>\n");
    }
    html.push_str("</ul>");
    html
}
```

**Even better (use write! macro):**

```rust
use std::fmt::Write;

fn build_html(items: &[Item]) -> String {
    let mut html = String::with_capacity(20 + items.len() * 30);

    html.push_str("<ul>\n");
    for item in items {
        // write! is often faster than format! - no intermediate allocation
        write!(html, "  <li>{}</li>\n", item.name).unwrap();
    }
    html.push_str("</ul>");
    html
}
```

**Estimating string sizes:**

```rust
// Common estimation patterns:

// 1. JSON-like output: ~50 bytes per field
let json_estimate = fields.len() * 50;

// 2. CSV output: column widths + separators
let csv_estimate = rows.len() * (sum_of_column_widths + column_count);

// 3. Logging: timestamp (25) + level (5) + message (avg 100)
let log_estimate = 130;

// 4. URLs: base (50) + query params (20 each)
let url_estimate = 50 + params.len() * 20;

// 5. SQL: base query (100) + values (~10 each)
let sql_estimate = 100 + values.len() * 10;
```

**Benchmarking the difference:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};

fn bench_string_building(c: &mut Criterion) {
    let parts: Vec<String> = (0..1000).map(|i| format!("item_{}", i)).collect();

    c.bench_function("no_capacity", |b| {
        b.iter(|| {
            let mut s = String::new();
            for part in &parts {
                s.push_str(black_box(part));
                s.push('\n');
            }
            black_box(s)
        })
    });

    c.bench_function("with_capacity", |b| {
        b.iter(|| {
            // Average part is ~8 chars + newline
            let mut s = String::with_capacity(parts.len() * 9);
            for part in &parts {
                s.push_str(black_box(part));
                s.push('\n');
            }
            black_box(s)
        })
    });
}
// Typical results:
// no_capacity:   [15.2 µs 15.8 µs 16.3 µs]
// with_capacity: [5.1 µs 5.3 µs 5.5 µs] (3x faster)
```

**String vs format! vs write!:**

```rust
// SLOWEST: format! creates intermediate String
let s = format!("{} {} {}", a, b, c);

// FASTER: push_str with preallocation
let mut s = String::with_capacity(100);
s.push_str(a);
s.push(' ');
s.push_str(b);
s.push(' ');
s.push_str(c);

// GOOD: write! directly to String (no intermediate)
use std::fmt::Write;
let mut s = String::with_capacity(100);
write!(s, "{} {} {}", a, b, c).unwrap();

// For simple concatenation, [].concat() is optimized
let s = [a, " ", b, " ", c].concat();
```

**When NOT to preallocate:**

```rust
// DON'T preallocate if size is truly unknown and varies wildly
let mut s = String::with_capacity(1_000_000);
// If you usually only need 100 bytes, you've wasted memory

// DON'T preallocate tiny strings (overhead isn't worth it)
let mut s = String::with_capacity(10);  // Default growth handles this fine

// DON'T trust untrusted size hints (DoS vector)
let size = user_input.parse::<usize>().unwrap();
let s = String::with_capacity(size);  // User could request 1TB allocation!

// DO use a reasonable cap
let size = user_input.parse::<usize>().unwrap_or(0);
let capped = size.min(10_000_000);  // Max 10MB
let mut s = String::with_capacity(capped);
```

**Reserve vs with_capacity:**

```rust
// with_capacity: Use when creating a new String
let mut s = String::with_capacity(1000);

// reserve: Use when you have an existing String that needs more space
let mut s = get_existing_string();
s.reserve(additional_bytes);  // Ensures capacity for len() + additional_bytes

// reserve_exact: Use when you know the exact additional amount
s.reserve_exact(100);  // No extra slack space
```

**Shrinking overallocated Strings:**

```rust
// If you overestimated significantly, shrink to fit
let mut s = String::with_capacity(10000);
build_string(&mut s);  // Only used 500 bytes
s.shrink_to_fit();  // Reallocates to capacity = len

// Or shrink to a minimum
s.shrink_to(1000);  // Capacity at least 1000
```

**Common patterns:**

```rust
// Pattern 1: Building from iterator
let parts = vec!["hello", "world"];
// BAD: Multiple allocations
let s: String = parts.join(" ");  // Optimized but still allocates

// BETTER: Pre-calculate and build
let total_len = parts.iter().map(|s| s.len()).sum::<usize>() + parts.len() - 1;
let mut s = String::with_capacity(total_len);
for (i, part) in parts.iter().enumerate() {
    if i > 0 { s.push(' '); }
    s.push_str(part);
}

// Pattern 2: Repeated formatting
let mut log_buffer = String::with_capacity(4096);
for event in events {
    log_buffer.clear();  // Keeps capacity!
    write!(log_buffer, "[{}] {}: {}", event.time, event.level, event.msg).unwrap();
    send_log(&log_buffer);
}

// Pattern 3: Known format
fn format_timestamp(secs: u64) -> String {
    // "2024-01-15T12:34:56Z" = exactly 20 chars
    let mut s = String::with_capacity(20);
    // ... format into s
    s
}
```

**Common mistakes:**

1. **Using format! in loops**: Creates new String each iteration
2. **Not reusing Strings**: clear() keeps capacity, new() doesn't
3. **Grossly overestimating**: Wastes memory, hurts cache
4. **Forgetting separators in estimates**: Off-by-N errors in sizing

**Profiling string allocations:**

```bash
# Check allocation patterns with DHAT
cargo install dhat
# Add #[global_allocator] with dhat::Alloc, run, check dhat-heap.json

# Or use perf to see allocation overhead
perf record -g ./target/release/my_binary
perf report  # Look for malloc/realloc in hot paths

# Quick check: add allocation counter
static ALLOCS: AtomicUsize = AtomicUsize::new(0);
// Increment in custom allocator, print at end
```

**References:**

- [String::with_capacity](https://doc.rust-lang.org/std/string/struct.String.html#method.with_capacity)
- [std::fmt::Write](https://doc.rust-lang.org/std/fmt/trait.Write.html)
- [The Rust Performance Book](https://nnethercote.github.io/perf-book/heap-allocations.html)
