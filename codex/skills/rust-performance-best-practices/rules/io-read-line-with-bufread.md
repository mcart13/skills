---
title: Use BufRead::read_line for Line Reading
impact: HIGH
impactDescription: 10-100x faster than byte-by-byte, reduces allocations with buffer reuse
tags: io, bufread, read_line, lines, performance
---

## Use BufRead::read_line for Line Reading

Reading files line-by-line is one of the most common I/O patterns. The naive approach - reading byte-by-byte until newline - is catastrophically slow (one syscall per byte). `BufRead::read_line` uses internal buffering and can reuse a String buffer across iterations, making it 10-100x faster.

**Impact**: read_line vs byte-by-byte:

- Byte-by-byte: 1 syscall per byte, 1M syscalls for 1MB file
- read_line + BufReader: ~128 syscalls for 1MB file (8KB chunks)
- With buffer reuse: Zero allocations after first line
- Speedup: 10-100x for line-oriented file processing

**How read_line works:**

```
BYTE-BY-BYTE (catastrophically slow):
┌─────────────────────────────────────────────────────────────┐
│  for each character until newline:                          │
│    syscall: read(fd, buf, 1)  → 1 byte                     │
│    if byte == '\n': break                                  │
│                                                             │
│  100-byte line = 100 syscalls + 100 String::push calls     │
└─────────────────────────────────────────────────────────────┘

BufRead::read_line (efficient):
┌─────────────────────────────────────────────────────────────┐
│  BufReader has 8KB internal buffer                          │
│                                                             │
│  read_line():                                               │
│    1. If buffer has data: scan for newline                 │
│    2. If newline found: copy line to String, advance ptr   │
│    3. If not found: refill buffer (one syscall), repeat    │
│                                                             │
│  100-byte line in 8KB buffer = 0 syscalls, 1 copy          │
│  8KB+ worth of lines = 1 syscall for all of them           │
└─────────────────────────────────────────────────────────────┘
```

**Incorrect (byte-by-byte reading):**

```rust
use std::fs::File;
use std::io::Read;

// WRONG: One syscall per byte!
fn read_lines_bad(path: &str) -> io::Result<Vec<String>> {
    let mut f = File::open(path)?;
    let mut buf = [0u8; 1];
    let mut lines = Vec::new();
    let mut current_line = String::new();

    while f.read(&mut buf)? != 0 {
        if buf[0] == b'\n' {
            lines.push(current_line.clone());
            current_line.clear();
        } else {
            current_line.push(buf[0] as char);
        }
    }
    if !current_line.is_empty() {
        lines.push(current_line);
    }
    Ok(lines)
}
// For 1MB file with 10K lines: ~1M syscalls, ~1M String::push calls

// WRONG: Allocating new String per line (using lines())
fn process_lines_allocating(path: &str) -> io::Result<()> {
    let file = File::open(path)?;
    let reader = BufReader::new(file);

    for line in reader.lines() {
        let line = line?;  // New String allocation per line!
        process(&line);
    }
    Ok(())
}
// 10K lines = 10K allocations
```

**Correct (BufRead::read_line with reuse):**

```rust
use std::fs::File;
use std::io::{BufRead, BufReader};

// CORRECT: Buffered reads with buffer reuse
fn read_lines_good(path: &str) -> io::Result<Vec<String>> {
    let file = File::open(path)?;
    let mut reader = BufReader::new(file);
    let mut lines = Vec::new();
    let mut line = String::new();  // Reused buffer

    while reader.read_line(&mut line)? != 0 {
        lines.push(line.trim_end().to_string());  // Clone only when needed
        line.clear();  // Reuse allocation
    }
    Ok(lines)
}
// ~128 syscalls for 1MB file, String buffer reused

// CORRECT: Process without collecting (zero extra allocations)
fn process_lines_good(path: &str) -> io::Result<Stats> {
    let file = File::open(path)?;
    let mut reader = BufReader::new(file);
    let mut line = String::new();
    let mut stats = Stats::default();

    while reader.read_line(&mut line)? != 0 {
        stats.process(&line);  // Process in place
        line.clear();          // Reuse for next line
    }
    Ok(stats)
}
// Zero allocations after initial line buffer
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};
use std::fs::File;
use std::io::{BufRead, BufReader, Read};

fn bench_line_reading(c: &mut Criterion) {
    // Create test file with 10K lines
    let path = "/tmp/lines_test.txt";
    let content = (0..10_000).map(|i| format!("Line number {}", i)).collect::<Vec<_>>().join("\n");
    std::fs::write(path, &content).unwrap();

    c.bench_function("byte_by_byte", |b| {
        b.iter(|| {
            let mut f = File::open(path).unwrap();
            let mut buf = [0u8; 1];
            let mut count = 0;
            let mut in_line = false;
            while f.read(&mut buf).unwrap() != 0 {
                if buf[0] == b'\n' {
                    count += 1;
                    in_line = false;
                } else {
                    in_line = true;
                }
            }
            if in_line { count += 1; }
            black_box(count)
        })
    });

    c.bench_function("lines_iterator", |b| {
        b.iter(|| {
            let file = File::open(path).unwrap();
            let reader = BufReader::new(file);
            let count = reader.lines().count();
            black_box(count)
        })
    });

    c.bench_function("read_line_reuse", |b| {
        b.iter(|| {
            let file = File::open(path).unwrap();
            let mut reader = BufReader::new(file);
            let mut line = String::new();
            let mut count = 0;
            while reader.read_line(&mut line).unwrap() != 0 {
                count += 1;
                line.clear();
            }
            black_box(count)
        })
    });
}
// Typical results (10K lines, ~150KB file):
// byte_by_byte:    [85 ms 90 ms 95 ms]
// lines_iterator:  [1.8 ms 2.0 ms 2.2 ms] (45x faster)
// read_line_reuse: [1.5 ms 1.7 ms 1.9 ms] (53x faster, fewer allocs)
```

**lines() vs read_line():**

```rust
use std::io::{BufRead, BufReader};

let reader = BufReader::new(file);

// lines() - Iterator, allocates new String per line
for line in reader.lines() {
    let line: String = line?;  // Owned String
    process(&line);
}
// Pros: Cleaner API, removes trailing newline
// Cons: Allocation per line

// read_line() - Manual, can reuse buffer
let mut line = String::new();
while reader.read_line(&mut line)? != 0 {
    // line includes trailing newline!
    let trimmed = line.trim_end();
    process(trimmed);
    line.clear();  // Reuse allocation
}
// Pros: Zero allocations, control over buffer
// Cons: Manual management, includes newline

// Decision:
// - Quick scripts, < 10K lines: Use lines() for simplicity
// - Performance critical, many lines: Use read_line() with reuse
```

**read_line details:**

```rust
// read_line appends to String, doesn't replace!
let mut line = String::new();
reader.read_line(&mut line)?;  // line = "first\n"
reader.read_line(&mut line)?;  // line = "first\nsecond\n"  (APPENDED!)

// CORRECT: Clear between reads
let mut line = String::new();
while reader.read_line(&mut line)? != 0 {
    process(&line);
    line.clear();  // Don't forget!
}

// read_line returns bytes read (0 = EOF)
let bytes_read = reader.read_line(&mut line)?;
if bytes_read == 0 {
    // End of file
}

// Line includes newline (\n or \r\n)
// Use trim_end() to remove
let content = line.trim_end();

// Or use strip_suffix for explicit control
if let Some(content) = line.strip_suffix('\n') {
    let content = content.strip_suffix('\r').unwrap_or(content);
}
```

**Common patterns:**

```rust
// Pattern 1: Count lines efficiently
fn count_lines(path: &str) -> io::Result<usize> {
    let file = File::open(path)?;
    let reader = BufReader::new(file);
    Ok(reader.lines().count())
    // Or with read_line for slightly better perf
}

// Pattern 2: Process lines with line numbers
fn process_with_numbers(path: &str) -> io::Result<()> {
    let file = File::open(path)?;
    let mut reader = BufReader::new(file);
    let mut line = String::new();
    let mut line_num = 0;

    while reader.read_line(&mut line)? != 0 {
        line_num += 1;
        if let Some(error) = validate(&line) {
            eprintln!("Line {}: {}", line_num, error);
        }
        line.clear();
    }
    Ok(())
}

// Pattern 3: Filter and collect lines
fn grep_lines(path: &str, pattern: &str) -> io::Result<Vec<String>> {
    let file = File::open(path)?;
    let reader = BufReader::new(file);
    let mut matches = Vec::new();

    for line in reader.lines() {
        let line = line?;
        if line.contains(pattern) {
            matches.push(line);
        }
    }
    Ok(matches)
}

// Pattern 4: Read lines with limit
fn read_first_n_lines(path: &str, n: usize) -> io::Result<Vec<String>> {
    let file = File::open(path)?;
    let reader = BufReader::new(file);
    reader.lines().take(n).collect()
}

// Pattern 5: Parse CSV-like format
fn parse_csv(path: &str) -> io::Result<Vec<Record>> {
    let file = File::open(path)?;
    let mut reader = BufReader::new(file);
    let mut line = String::new();
    let mut records = Vec::new();

    while reader.read_line(&mut line)? != 0 {
        let fields: Vec<&str> = line.trim_end().split(',').collect();
        records.push(Record::from_fields(&fields)?);
        line.clear();
    }
    Ok(records)
}
```

**When NOT to use read_line:**

```rust
// 1. Binary files (no lines!)
// Use read() or read_exact() instead

// 2. Very long lines
// read_line loads entire line into memory
// For multi-GB lines, use chunked reading

// 3. Fixed-record formats
// Use read_exact() with fixed buffer
let mut record = [0u8; 100];
reader.read_exact(&mut record)?;

// 4. When you need bytes, not strings
// Use read_until() for byte-delimited data
let mut buf = Vec::new();
reader.read_until(b'\0', &mut buf)?;  // Read until null byte

// 5. Performance-critical with known format
// mmap + custom parsing can be faster
```

**fill_buf/consume for zero-copy:**

```rust
use std::io::BufRead;

// For ultimate performance: zero-copy access to buffer
fn count_newlines_fast(path: &str) -> io::Result<usize> {
    let file = File::open(path)?;
    let mut reader = BufReader::new(file);
    let mut count = 0;

    loop {
        let buf = reader.fill_buf()?;  // Get reference to internal buffer
        if buf.is_empty() { break; }

        count += buf.iter().filter(|&&b| b == b'\n').count();
        let len = buf.len();
        reader.consume(len);  // Advance past what we've read
    }
    Ok(count)
}
// No String allocation, no copying!
```

**Common mistakes:**

1. **Not clearing line buffer**: Appends to previous content
2. **Forgetting newline in line**: Use `trim_end()` if needed
3. **byte-by-byte reading**: Use BufReader
4. **lines() for performance-critical**: Use read_line with reuse
5. **read_line without BufRead**: Needs BufReader wrapper

**Profiling:**

```bash
# Find unbuffered file reading
rg "File::open" -A 5 src/ | grep -v "BufReader"

# Find byte-by-byte patterns
rg "read\(&mut buf\)" src/ | grep "\[0u8; 1\]"

# Profile syscall count (Linux)
strace -c ./target/release/myapp 2>&1 | grep read
```

**References:**

- [BufRead::read_line](https://doc.rust-lang.org/std/io/trait.BufRead.html#method.read_line)
- [BufRead::lines](https://doc.rust-lang.org/std/io/trait.BufRead.html#method.lines)
- [BufRead::fill_buf](https://doc.rust-lang.org/std/io/trait.BufRead.html#tymethod.fill_buf)
