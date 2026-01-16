---
title: Flush BufWriter Before Drop
impact: CRITICAL
impactDescription: Prevents silent data loss, ensures errors are properly reported
tags: io, bufwriter, flush, data-loss, correctness, safety
---

## Flush BufWriter Before Drop

`BufWriter` holds data in memory until flushed. When dropped, it attempts to flush - but **errors during drop are silently ignored**. If you don't explicitly flush, you may lose data without any indication. This is not a performance optimization; it's a correctness requirement.

**Impact**: Missing flush consequences:

- **Data loss**: Buffered data may not reach disk
- **Silent failure**: Drop ignores flush errors
- **Corruption**: Partial writes if error occurs
- **Debugging nightmare**: No error, but data missing

**The silent data loss problem:**

```
Without explicit flush:
┌─────────────────────────────────────────────────────────────┐
│  Application          BufWriter           File System       │
│      │                    │                    │            │
│      ├── write(data1) ───→│ [buffer: data1]   │            │
│      ├── write(data2) ───→│ [buffer: data1+2] │            │
│      ├── write(data3) ───→│ [buffer: data1+3] │            │
│      │                    │                    │            │
│      │  (BufWriter dropped)                    │            │
│      │                    ├── flush attempt ──→│            │
│      │                    │←── ERROR! ────────│  (disk full)│
│      │                    │ (error ignored)    │            │
│      │                    ▼                    │            │
│      │              (data lost)                │            │
│      │                                                      │
│  Function returns Ok(())  ← NO INDICATION OF DATA LOSS!    │
└─────────────────────────────────────────────────────────────┘

With explicit flush:
┌─────────────────────────────────────────────────────────────┐
│  Application          BufWriter           File System       │
│      │                    │                    │            │
│      ├── write(data) ────→│ [buffered]        │            │
│      ├── flush() ────────→│                    │            │
│      │                    ├── write ──────────→│            │
│      │                    │←── ERROR! ────────│  (disk full)│
│      │←── Err(io::Error) ─│                    │            │
│      │                                                      │
│  Function returns Err() ← ERROR PROPERLY REPORTED!          │
└─────────────────────────────────────────────────────────────┘
```

**Incorrect (missing flush):**

```rust
use std::fs::File;
use std::io::{BufWriter, Write};

// WRONG: No explicit flush - data may be lost!
fn write_report_bad(path: &str, data: &[String]) -> io::Result<()> {
    let file = File::create(path)?;
    let mut writer = BufWriter::new(file);
    for line in data {
        writeln!(writer, "{}", line)?;
    }
    Ok(())  // Returns Ok even if final flush fails!
}
// If disk fills up or I/O error during drop, data is lost silently

// WRONG: Assuming drop handles it
fn save_config_bad(config: &Config) -> io::Result<()> {
    let file = File::create("config.json")?;
    let mut writer = BufWriter::new(file);
    serde_json::to_writer(&mut writer, config)?;
    // BufWriter dropped here - flush errors ignored!
    Ok(())
}
```

**Correct (explicit flush):**

```rust
use std::fs::File;
use std::io::{BufWriter, Write};

// CORRECT: Explicit flush reports errors
fn write_report_good(path: &str, data: &[String]) -> io::Result<()> {
    let file = File::create(path)?;
    let mut writer = BufWriter::new(file);
    for line in data {
        writeln!(writer, "{}", line)?;
    }
    writer.flush()?;  // Errors properly propagated!
    Ok(())
}

// CORRECT: Using into_inner (also flushes)
fn save_config_good(config: &Config) -> io::Result<()> {
    let file = File::create("config.json")?;
    let mut writer = BufWriter::new(file);
    serde_json::to_writer(&mut writer, config)?;
    writer.into_inner()?;  // Flushes and returns error if it fails
    Ok(())
}

// CORRECT: Flush before any operation that needs complete data
fn write_and_verify(path: &str, data: &[u8]) -> io::Result<()> {
    let file = File::create(path)?;
    let mut writer = BufWriter::new(file);
    writer.write_all(data)?;
    writer.flush()?;  // Ensure written before verification

    // Now safe to verify
    let written = std::fs::read(path)?;
    assert_eq!(written, data);
    Ok(())
}
```

**Flush vs into_inner:**

```rust
use std::io::{BufWriter, Write};

let file = File::create("test.txt")?;
let mut writer = BufWriter::new(file);
writer.write_all(b"data")?;

// Option 1: flush() - keeps the BufWriter
writer.flush()?;
writer.write_all(b"more data")?;  // Can continue writing
writer.flush()?;

// Option 2: into_inner() - consumes BufWriter, returns inner writer
let file = writer.into_inner()?;  // Flushes, returns File
// writer no longer usable
// file can be used for other operations

// into_inner returns IntoInnerError if flush fails
match writer.into_inner() {
    Ok(file) => { /* success */ }
    Err(e) => {
        // e.error() - the I/O error
        // e.into_inner() - recover the BufWriter
        eprintln!("Flush failed: {}", e.error());
        let recovered_writer = e.into_inner();
    }
}
```

**Patterns for safe flushing:**

```rust
// Pattern 1: Flush at end of function
fn write_data(path: &str, data: &[u8]) -> io::Result<()> {
    let file = File::create(path)?;
    let mut writer = BufWriter::new(file);
    writer.write_all(data)?;
    writer.flush()  // Return flush result directly
}

// Pattern 2: Defer flush with scope guard (using scopeguard crate)
use scopeguard::defer;

fn write_with_guard(path: &str, data: &[u8]) -> io::Result<()> {
    let file = File::create(path)?;
    let mut writer = BufWriter::new(file);

    // Note: This is illustrative - scopeguard can't return errors
    // Better to use explicit flush

    writer.write_all(data)?;
    writer.flush()
}

// Pattern 3: RAII wrapper that requires flush
struct SafeBufWriter<W: Write> {
    inner: Option<BufWriter<W>>,
}

impl<W: Write> SafeBufWriter<W> {
    fn new(inner: W) -> Self {
        Self { inner: Some(BufWriter::new(inner)) }
    }

    fn finish(mut self) -> io::Result<W> {
        self.inner.take().unwrap().into_inner()
    }
}

impl<W: Write> Drop for SafeBufWriter<W> {
    fn drop(&mut self) {
        if self.inner.is_some() {
            eprintln!("WARNING: SafeBufWriter dropped without finish()!");
        }
    }
}

// Pattern 4: Function that takes ownership
fn write_completely(mut writer: BufWriter<File>, data: &[u8]) -> io::Result<File> {
    writer.write_all(data)?;
    writer.into_inner()
}
```

**When you might skip flush (rare):**

```rust
// 1. Process is about to exit anyway
// OS will flush on process exit, but errors still lost
fn write_before_exit(data: &[u8]) -> io::Result<()> {
    let file = File::create("log.txt")?;
    let mut writer = BufWriter::new(file);
    writer.write_all(data)?;
    // If we're about to std::process::exit(), OS flushes
    // BUT: Still better to flush explicitly!
    Ok(())
}

// 2. Best-effort logging where loss is acceptable
fn log_debug(msg: &str) {
    if let Ok(file) = OpenOptions::new().append(true).open("debug.log") {
        let mut writer = BufWriter::new(file);
        let _ = writeln!(writer, "{}", msg);
        // Intentionally ignoring errors for debug logging
    }
}
// This is a code smell - usually better to flush
```

**Common scenarios requiring flush:**

```rust
// 1. Before reading back from same file
{
    let mut writer = BufWriter::new(File::create("test.txt")?);
    writer.write_all(b"data")?;
    writer.flush()?;  // REQUIRED before read
}
let content = std::fs::read("test.txt")?;

// 2. Before passing file descriptor to another process
{
    let mut writer = BufWriter::new(File::create("test.txt")?);
    writer.write_all(b"data")?;
    writer.flush()?;  // REQUIRED before exec
}
Command::new("other_program").arg("test.txt").spawn()?;

// 3. Before syncing to ensure durability
{
    let file = File::create("important.txt")?;
    let mut writer = BufWriter::new(file);
    writer.write_all(b"critical data")?;
    let file = writer.into_inner()?;  // Flushes buffer
    file.sync_all()?;  // Flushes OS buffers to disk
}

// 4. Before returning success to caller
fn save_user_data(path: &str, data: &Data) -> io::Result<()> {
    let file = File::create(path)?;
    let mut writer = BufWriter::new(file);
    serde_json::to_writer(&mut writer, data)?;
    writer.flush()?;  // REQUIRED - caller expects data saved
    Ok(())
}
```

**Common mistakes:**

1. **Assuming drop flushes safely**: It tries, but ignores errors
2. **Returning Ok before flush**: Caller thinks operation succeeded
3. **Not flushing before read**: May read stale/incomplete data
4. **Using sync_all without flush**: BufWriter buffer not on disk yet
5. **Forgetting flush in error paths**: Use ? to propagate errors

**Detecting missing flushes:**

```bash
# Find BufWriter without flush
rg "BufWriter::new" -A 10 src/ | grep -B 10 "Ok\(\)" | grep -v "flush"

# Clippy lint (not built-in, but you can check manually)
# Look for functions returning io::Result that use BufWriter
# without calling flush() or into_inner()

# Pattern to find:
# let mut writer = BufWriter::new(...)
# ... writes ...
# Ok(())  <- missing flush!
```

**Lint suggestion (custom check):**

```rust
// This pattern should trigger a warning:
fn risky_write(path: &str) -> io::Result<()> {
    let file = File::create(path)?;
    let mut writer = BufWriter::new(file);
    writer.write_all(b"data")?;
    Ok(())  // WARNING: BufWriter dropped without flush!
}

// These are safe:
fn safe_write_1(path: &str) -> io::Result<()> {
    let file = File::create(path)?;
    let mut writer = BufWriter::new(file);
    writer.write_all(b"data")?;
    writer.flush()  // OK: returns flush result
}

fn safe_write_2(path: &str) -> io::Result<()> {
    let file = File::create(path)?;
    let mut writer = BufWriter::new(file);
    writer.write_all(b"data")?;
    writer.into_inner()?;  // OK: into_inner flushes
    Ok(())
}
```

**References:**

- [BufWriter::flush](https://doc.rust-lang.org/std/io/struct.BufWriter.html#method.flush)
- [BufWriter Drop behavior](https://doc.rust-lang.org/std/io/struct.BufWriter.html#impl-Drop)
- [into_inner](https://doc.rust-lang.org/std/io/struct.BufWriter.html#method.into_inner)
