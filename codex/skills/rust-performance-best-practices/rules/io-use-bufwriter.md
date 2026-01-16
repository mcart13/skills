---
title: Use BufWriter for Small Writes
impact: HIGH
impactDescription: 10-100x faster for small writes, reduces syscalls dramatically
tags: io, bufwriter, buffering, syscalls, performance
---

## Use BufWriter for Small Writes

Every unbuffered write is a system call. Writing a 1MB file with 1-byte writes means 1 million syscalls. `BufWriter` accumulates data in an 8KB buffer, flushing only when full or explicitly requested. For many small writes, this reduces syscalls from millions to hundreds.

**Impact**: BufWriter vs unbuffered writes:

- Unbuffered 1-byte writes: 1 syscall per byte (~100-1000ns each)
- BufWriter (8KB buffer): 1 syscall per 8KB
- 1MB file: 1,000,000 syscalls vs 128 syscalls
- Speedup: 10-100x for small writes
- Memory cost: 8KB buffer (default, configurable)

**How buffering works:**

```
UNBUFFERED (syscall per write):
Application        Kernel           Disk
    │                │                │
    ├─ write(1B) ───→│──── write ────→│
    ├─ write(1B) ───→│──── write ────→│
    ├─ write(1B) ───→│──── write ────→│
    ...
    1 million syscalls for 1MB!

BUFFERED (BufWriter):
Application        BufWriter        Kernel           Disk
    │                │                │                │
    ├─ write(1B) ───→│ [buffer: 1B]  │                │
    ├─ write(1B) ───→│ [buffer: 2B]  │                │
    ...              │ [buffer: 8KB] │                │
    │                ├─ write(8KB) ──→│──── write ────→│
    ...
    128 syscalls for 1MB!

Note: Last partial buffer written on flush() or drop
```

**Incorrect (unbuffered writes):**

```rust
use std::fs::File;
use std::io::Write;

// WRONG: Every write is a syscall
fn write_log_bad(path: &str, entries: &[LogEntry]) -> io::Result<()> {
    let mut f = File::create(path)?;
    for entry in entries {
        writeln!(f, "{}", entry)?;  // Syscall per line!
    }
    Ok(())
}
// 10,000 entries = 10,000 syscalls

// WRONG: Frequent small writes
fn generate_csv_bad(path: &str, data: &[Row]) -> io::Result<()> {
    let mut f = File::create(path)?;
    for row in data {
        for (i, field) in row.fields.iter().enumerate() {
            if i > 0 { f.write_all(b",")?; }  // Syscall
            f.write_all(field.as_bytes())?;   // Syscall
        }
        f.write_all(b"\n")?;  // Syscall
    }
    Ok(())
}
// 3+ syscalls per row = catastrophically slow
```

**Correct (BufWriter):**

```rust
use std::fs::File;
use std::io::{BufWriter, Write};

// CORRECT: Buffered writes
fn write_log_good(path: &str, entries: &[LogEntry]) -> io::Result<()> {
    let f = File::create(path)?;
    let mut writer = BufWriter::new(f);
    for entry in entries {
        writeln!(writer, "{}", entry)?;  // Writes to buffer
    }
    writer.flush()?;  // Ensure all data written
    Ok(())
}
// 10,000 entries, ~80 byte average = ~100 syscalls

// CORRECT: Explicit flush at end
fn generate_csv_good(path: &str, data: &[Row]) -> io::Result<()> {
    let f = File::create(path)?;
    let mut writer = BufWriter::new(f);
    for row in data {
        for (i, field) in row.fields.iter().enumerate() {
            if i > 0 { writer.write_all(b",")?; }
            writer.write_all(field.as_bytes())?;
        }
        writer.write_all(b"\n")?;
    }
    writer.flush()?;  // Don't forget!
    Ok(())
}

// CORRECT: Custom buffer size for large files
fn write_huge_file(path: &str, data: &[u8]) -> io::Result<()> {
    let f = File::create(path)?;
    let mut writer = BufWriter::with_capacity(1024 * 1024, f);  // 1MB buffer
    writer.write_all(data)?;
    writer.flush()?;
    Ok(())
}
```

**Benchmark comparison:**

```rust
use criterion::{black_box, criterion_group, criterion_main, Criterion};
use std::fs::File;
use std::io::{BufWriter, Write};

fn bench_writing(c: &mut Criterion) {
    let data = "x".repeat(100);  // 100 byte lines
    let lines = 10_000;

    c.bench_function("unbuffered_writeln", |b| {
        b.iter(|| {
            let mut f = File::create("/tmp/unbuf.txt").unwrap();
            for _ in 0..lines {
                writeln!(f, "{}", &data).unwrap();
            }
        })
    });

    c.bench_function("bufwriter_writeln", |b| {
        b.iter(|| {
            let f = File::create("/tmp/buf.txt").unwrap();
            let mut writer = BufWriter::new(f);
            for _ in 0..lines {
                writeln!(writer, "{}", &data).unwrap();
            }
            writer.flush().unwrap();
        })
    });
}
// Typical results (10K lines, 100 bytes each):
// unbuffered_writeln: [85 ms 90 ms 95 ms]
// bufwriter_writeln:  [4 ms 5 ms 6 ms] (18x faster!)
```

**BufWriter methods:**

```rust
use std::io::{BufWriter, Write};

let file = File::create("output.txt")?;
let mut writer = BufWriter::new(file);

// write_all - write entire buffer
writer.write_all(b"Hello, World!")?;

// write! / writeln! macros - formatted output
write!(writer, "Value: {}", 42)?;
writeln!(writer, "Line: {}", 1)?;

// flush - force write buffer to underlying writer
writer.flush()?;

// get_ref / get_mut - access underlying writer
let file_ref = writer.get_ref();
let file_mut = writer.get_mut();

// into_inner - consume BufWriter, return underlying writer
// Note: This flushes the buffer first!
let file = writer.into_inner()?;

// buffer - get reference to internal buffer (for debugging)
println!("Buffer has {} bytes", writer.buffer().len());

// capacity - get buffer capacity
println!("Buffer capacity: {}", writer.capacity());
```

**Buffer size tuning:**

```rust
use std::io::BufWriter;

// Default: 8KB buffer
let writer = BufWriter::new(file);

// Custom sizes for different scenarios
let writer = BufWriter::with_capacity(64 * 1024, file);   // 64KB for large sequential writes
let writer = BufWriter::with_capacity(4 * 1024, file);    // 4KB for memory-constrained
let writer = BufWriter::with_capacity(1024 * 1024, file); // 1MB for streaming huge files

// Rule of thumb:
// - Default 8KB is good for most cases
// - Increase for high-throughput scenarios
// - Match to typical write batch size
// - Consider memory constraints

// Performance tuning:
// - Larger buffers = fewer syscalls but more memory
// - Diminishing returns past 64KB-128KB typically
// - Profile to find optimal for your workload
```

**Common patterns:**

```rust
// Pattern 1: Write with guaranteed flush
fn write_config(path: &str, config: &Config) -> io::Result<()> {
    let file = File::create(path)?;
    let mut writer = BufWriter::new(file);
    serde_json::to_writer_pretty(&mut writer, config)?;
    writer.flush()?;  // Ensure written before returning
    Ok(())
}

// Pattern 2: Write lines with buffer reuse
fn write_sorted_lines(path: &str, mut lines: Vec<String>) -> io::Result<()> {
    lines.sort();
    let file = File::create(path)?;
    let mut writer = BufWriter::new(file);
    for line in lines {
        writeln!(writer, "{}", line)?;
    }
    writer.flush()?;
    Ok(())
}

// Pattern 3: Streaming output
fn transform_and_write(input: &str, output: &str) -> io::Result<()> {
    let reader = BufReader::new(File::open(input)?);
    let mut writer = BufWriter::new(File::create(output)?);

    for line in reader.lines() {
        let transformed = transform(&line?);
        writeln!(writer, "{}", transformed)?;
    }
    writer.flush()?;
    Ok(())
}

// Pattern 4: Write to stdout efficiently
use std::io::{self, Write};

fn write_to_stdout(data: &[String]) -> io::Result<()> {
    let stdout = io::stdout();
    let mut writer = BufWriter::new(stdout.lock());
    for item in data {
        writeln!(writer, "{}", item)?;
    }
    writer.flush()?;
    Ok(())
}
```

**When NOT to use BufWriter:**

```rust
// 1. Single large write
let data = vec![0u8; 1_000_000];
file.write_all(&data)?;  // One syscall anyway, no need for buffer

// 2. Interactive output where immediate visibility matters
// Use unbuffered or call flush() after each interaction
println!("Enter name: ");  // println! flushes automatically
io::stdout().flush()?;     // Explicit flush

// 3. When you need write position tracking
// Buffer makes position tracking complex
file.write_all(b"test")?;
let pos = file.stream_position()?;  // Accurate position

// 4. Network protocols requiring immediate sends
// May need to send packets without buffering
socket.write_all(&packet)?;
// Or use with explicit flush after each logical message
```

**Flush behavior:**

```rust
// BufWriter flushes in these cases:
// 1. Buffer is full (auto-flush)
// 2. flush() called explicitly
// 3. BufWriter is dropped (best-effort, errors ignored!)
// 4. into_inner() called (returns error if flush fails)

// DANGER: Drop doesn't report errors!
{
    let mut writer = BufWriter::new(file);
    writer.write_all(b"data")?;
    // Drop here - if flush fails, error is SILENTLY IGNORED!
}

// SAFE: Explicit flush before drop
{
    let mut writer = BufWriter::new(file);
    writer.write_all(b"data")?;
    writer.flush()?;  // Errors properly propagated
}

// SAFE: Use into_inner to catch flush errors
let file = {
    let mut writer = BufWriter::new(file);
    writer.write_all(b"data")?;
    writer.into_inner()?  // Flushes and returns Result
};
```

**When NOT to use BufWriter:**

```rust
// 1. Single large write
let data = vec![0u8; 1_000_000];
file.write_all(&data)?;  // One syscall, buffering adds overhead

// 2. Real-time logging where immediate writes matter
// (But usually you want buffering even for logs)

// 3. Interactive terminal output
// println! already handles this correctly
println!("Prompt: ");  // Flushes automatically

// 4. Memory-mapped file writes
// mmap bypasses normal I/O entirely
```

**Common mistakes:**

1. **Forgetting to flush**: Data lost if not flushed before drop
2. **Relying on drop to flush**: Drop ignores flush errors
3. **BufWriter for single write**: Unnecessary overhead
4. **Not flushing before read**: If same file, flush writer first
5. **Excessive buffer size**: Memory waste, diminishing returns

**Profiling I/O:**

```bash
# Count syscalls (Linux)
strace -c ./target/release/myapp 2>&1 | grep -E "read|write"

# Find unbuffered File writes
rg "File::create" -A 5 src/ | grep -v "BufWriter"

# Profile with perf
perf record -e syscalls:sys_enter_write ./target/release/myapp
perf report

# Check write sizes
strace -e write ./target/release/myapp 2>&1 | head -20
# Look for write(fd, buf, small_number) patterns
```

**References:**

- [BufWriter](https://doc.rust-lang.org/std/io/struct.BufWriter.html)
- [Write trait](https://doc.rust-lang.org/std/io/trait.Write.html)
- [I/O efficiency](https://doc.rust-lang.org/std/io/index.html#buffering)
