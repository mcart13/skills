---
title: Use BufReader for Small Reads
impact: HIGH
impactDescription: 10-100x faster for small reads, reduces syscalls from millions to thousands
tags: io, bufreader, buffering, syscalls, performance
---

## Use BufReader for Small Reads

Every unbuffered read is a system call - a context switch from user space to kernel space. For a 1MB file read 1 byte at a time, that's 1 million syscalls at ~100ns each = 100ms just in syscall overhead. `BufReader` reads 8KB chunks internally, reducing syscalls from 1 million to 128.

**Impact**: BufReader vs unbuffered reads:

- Unbuffered 1-byte reads: 1 syscall per byte (~100ns each)
- BufReader (8KB buffer): 1 syscall per 8KB
- 1MB file: 1,000,000 syscalls vs 128 syscalls
- Speedup: 10-100x for small reads
- Memory cost: 8KB buffer (default, configurable)

**How buffering works:**

```
UNBUFFERED (syscall per read):
Application        Kernel           Disk
    │                │                │
    ├─ read(1) ─────→│──── seek ─────→│
    │←── 1 byte ─────│←─── data ─────│
    ├─ read(1) ─────→│──── seek ─────→│
    │←── 1 byte ─────│←─── data ─────│
    ├─ read(1) ─────→│──── seek ─────→│
    │←── 1 byte ─────│←─── data ─────│
    ...
    1 million syscalls for 1MB!

BUFFERED (BufReader):
Application        BufReader        Kernel           Disk
    │                │                │                │
    ├─ read(1) ─────→│                │                │
    │                ├─ read(8KB) ───→│──── seek ─────→│
    │                │←── 8KB ───────│←─── data ─────│
    │←── 1 byte ─────│ (from buffer) │                │
    ├─ read(1) ─────→│                │                │
    │←── 1 byte ─────│ (from buffer) │                │
    ...
    128 syscalls for 1MB!
```

**Incorrect (unbuffered reads):**

```rust
use std::fs::File;
use std::io::Read;

// WRONG: Every read is a syscall
fn count_bytes_bad(path: &str) -> io::Result<usize> {
    let mut f = File::open(path)?;
    let mut buf = [0u8; 1];
    let mut count = 0;
    while f.read(&mut buf)? != 0 {
        count += 1;
    }
    Ok(count)
}
// 1 syscall per byte = catastrophically slow

// WRONG: Small buffer still too many syscalls
fn read_lines_bad(path: &str) -> io::Result<Vec<String>> {
    let mut f = File::open(path)?;
    let mut buf = [0u8; 64];  // Small buffer
    let mut data = Vec::new();
    loop {
        let n = f.read(&mut buf)?;  // Syscall
        if n == 0 { break; }
        data.extend_from_slice(&buf[..n]);
    }
    // Parse lines...
}
// 64 bytes per syscall - still way too many
```

**Correct (BufReader):**

```rust
use std::fs::File;
use std::io::{BufRead, BufReader};

// CORRECT: Buffered reads
fn count_lines_good(path: &str) -> io::Result<usize> {
    let f = File::open(path)?;
    let reader = BufReader::new(f);  // 8KB buffer
    Ok(reader.lines().count())
}

// CORRECT: Reusing line buffer
fn process_lines_good(path: &str) -> io::Result<()> {
    let f = File::open(path)?;
    let mut reader = BufReader::new(f);
    let mut line = String::new();  // Reuse allocation
    while reader.read_line(&mut line)? != 0 {
        process(&line);
        line.clear();  // Reuse buffer
    }
    Ok(())
}

// CORRECT: Custom buffer size for large files
fn read_huge_file(path: &str) -> io::Result<Vec<u8>> {
    let f = File::open(path)?;
    // 1MB buffer for huge file streaming
    let mut reader = BufReader::with_capacity(1024 * 1024, f);
    let mut data = Vec::new();
    reader.read_to_end(&mut data)?;
    Ok(data)
}
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};
use std::fs::File;
use std::io::{BufRead, BufReader, Read};

fn bench_reading(c: &mut Criterion) {
    // Create test file
    let path = "/tmp/bench_file.txt";
    std::fs::write(path, "x".repeat(100_000)).unwrap();

    c.bench_function("unbuffered_byte_read", |b| {
        b.iter(|| {
            let mut f = File::open(path).unwrap();
            let mut buf = [0u8; 1];
            let mut count = 0;
            while f.read(&mut buf).unwrap() != 0 {
                count += 1;
            }
            black_box(count)
        })
    });

    c.bench_function("bufreader_byte_read", |b| {
        b.iter(|| {
            let f = File::open(path).unwrap();
            let mut reader = BufReader::new(f);
            let mut buf = [0u8; 1];
            let mut count = 0;
            while reader.read(&mut buf).unwrap() != 0 {
                count += 1;
            }
            black_box(count)
        })
    });
}
// Typical results (100KB file, 1-byte reads):
// unbuffered_byte_read: [45 ms 48 ms 51 ms]
// bufreader_byte_read:  [850 µs 900 µs 950 µs] (50x faster!)
```

**BufRead trait methods:**

```rust
use std::io::{BufRead, BufReader};

let reader = BufReader::new(file);

// read_line - read until newline
let mut line = String::new();
reader.read_line(&mut line)?;

// lines - iterator over lines (allocates per line)
for line in reader.lines() {
    let line = line?;
    process(&line);
}

// read_until - read until delimiter
let mut buf = Vec::new();
reader.read_until(b'\0', &mut buf)?;  // Read until null

// split - iterator splitting on byte
for chunk in reader.split(b',') {
    let chunk = chunk?;
    process(&chunk);
}

// fill_buf / consume - zero-copy access to internal buffer
loop {
    let buf = reader.fill_buf()?;  // Get reference to internal buffer
    if buf.is_empty() { break; }
    let consumed = process_chunk(buf);
    reader.consume(consumed);  // Advance internal pointer
}
```

**Buffer size tuning:**

```rust
use std::io::BufReader;

// Default: 8KB buffer
let reader = BufReader::new(file);

// Custom sizes for different scenarios
let reader = BufReader::with_capacity(64 * 1024, file);   // 64KB for large sequential reads
let reader = BufReader::with_capacity(4 * 1024, file);    // 4KB for memory-constrained
let reader = BufReader::with_capacity(1024 * 1024, file); // 1MB for streaming huge files

// Rule of thumb:
// - Default 8KB is good for most cases
// - Increase for sequential reads of large files
// - Match to typical record size if known
// - Consider memory constraints

// Check actual buffer capacity
println!("Buffer capacity: {}", reader.capacity());
```

**Common patterns:**

```rust
// Pattern 1: Process lines with BufRead
use std::io::{BufRead, BufReader};

fn process_log(path: &str) -> io::Result<Stats> {
    let file = File::open(path)?;
    let reader = BufReader::new(file);

    let mut stats = Stats::default();
    for line in reader.lines() {
        stats.process(&line?);
    }
    Ok(stats)
}

// Pattern 2: Zero-copy parsing with fill_buf
fn parse_binary_records(path: &str) -> io::Result<Vec<Record>> {
    let file = File::open(path)?;
    let mut reader = BufReader::with_capacity(64 * 1024, file);
    let mut records = Vec::new();

    loop {
        let buf = reader.fill_buf()?;
        if buf.is_empty() { break; }

        // Parse records directly from buffer
        let (record, consumed) = Record::parse(buf)?;
        records.push(record);
        reader.consume(consumed);
    }
    Ok(records)
}

// Pattern 3: Streaming JSON lines
fn process_jsonl(path: &str) -> io::Result<()> {
    let file = File::open(path)?;
    let reader = BufReader::new(file);

    for line in reader.lines() {
        let record: Record = serde_json::from_str(&line?)?;
        process(record);
    }
    Ok(())
}

// Pattern 4: Stdin buffering
use std::io::{self, BufRead};

fn process_stdin() -> io::Result<()> {
    let stdin = io::stdin();
    let reader = stdin.lock();  // Already buffered!

    for line in reader.lines() {
        process(&line?);
    }
    Ok(())
}
```

**When NOT to use BufReader:**

```rust
// 1. read_to_end / read_to_string - already efficient
let mut content = String::new();
file.read_to_string(&mut content)?;  // Reads in chunks internally

// 2. Large single reads
let mut buf = vec![0u8; 1_000_000];
file.read_exact(&mut buf)?;  // One syscall, no buffering needed

// 3. Memory-mapped files
use memmap2::Mmap;
let mmap = unsafe { Mmap::map(&file)? };
// Direct memory access, no buffering

// 4. When you need precise read positions
// BufReader may read ahead, complicating seek
// Use raw file if you need precise control

// 5. Network sockets with specific read patterns
// May want to control buffering more precisely
```

**BufReader with seeking:**

```rust
use std::io::{BufReader, Seek, SeekFrom};

let mut reader = BufReader::new(file);

// CAUTION: Seeking discards the buffer!
reader.seek(SeekFrom::Start(1000))?;  // Buffer discarded
// After seek, buffer refills on next read

// For random access patterns, BufReader may hurt performance
// Consider using unbuffered reads or mmap instead

// If you must seek with buffering:
// 1. Seek to desired position
// 2. Read from there (buffer refills)
// 3. Avoid frequent seeks
```

**Common mistakes:**

1. **Unbuffered small reads**: Always wrap File in BufReader for line-by-line
2. **Creating BufReader per line**: Create once, reuse
3. **Allocating String per line**: Reuse buffer with `read_line` + `clear()`
4. **Ignoring stdin buffering**: `stdin().lock()` is already buffered
5. **BufReader for single large read**: Unnecessary overhead

**Profiling I/O:**

```bash
# Count syscalls (Linux)
strace -c ./target/release/myapp 2>&1 | grep -E "read|write"

# Find unbuffered File reads
rg "File::open" -A 5 src/ | grep -v "BufReader"

# Profile with perf
perf record -e syscalls:sys_enter_read ./target/release/myapp
perf report

# Check read sizes
strace -e read ./target/release/myapp 2>&1 | head -20
# Look for read(fd, buf, 1) patterns = unbuffered
```

**References:**

- [BufReader](https://doc.rust-lang.org/std/io/struct.BufReader.html)
- [BufRead trait](https://doc.rust-lang.org/std/io/trait.BufRead.html)
- [I/O efficiency](https://doc.rust-lang.org/std/io/index.html#buffering)
