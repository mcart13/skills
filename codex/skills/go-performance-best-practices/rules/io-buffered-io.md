---
title: Use Buffered I/O
impact: HIGH
impactDescription: 10-100x faster for many small writes - reduces syscalls from N to ~N/4096
tags: io, go, performance, bufio, syscalls, disk, network
---

## Use Buffered I/O

Unbuffered I/O makes a syscall for every read/write operation. Syscalls are expensive (context switch, kernel transition). bufio batches operations - a 4KB buffer turns 4096 single-byte writes into ~1 syscall. For network and disk I/O, this is often the single biggest performance win.

**Impact**: Order of magnitude improvement for small operations

- Unbuffered: 1 syscall per operation
- Buffered: 1 syscall per buffer-full (~4KB default)
- File writes: 10-50x faster with buffering
- Network writes: 5-20x faster with buffering
- Critical for log files, CSV export, streaming output

**Benchmark comparison:**

```go
func BenchmarkUnbufferedWrite(b *testing.B) {
  f, _ := os.CreateTemp("", "unbuf")
  defer os.Remove(f.Name())
  defer f.Close()

  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    f.Write([]byte("line\n"))
  }
}
// 2500 ns/op - syscall every write

func BenchmarkBufferedWrite(b *testing.B) {
  f, _ := os.CreateTemp("", "buf")
  defer os.Remove(f.Name())
  defer f.Close()
  bw := bufio.NewWriter(f)

  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    bw.WriteString("line\n")
  }
  bw.Flush()
}
// 45 ns/op - batched syscalls (55x faster)
```

**Incorrect (unbuffered writes):**

```go
func writeLines(w io.Writer, lines []string) error {
  for _, line := range lines {
    _, err := w.Write([]byte(line + "\n"))  // Syscall every iteration!
    if err != nil {
      return err
    }
  }
  return nil
}
// 10K lines = 10K syscalls = slow
```

**Correct (buffered writer):**

```go
func writeLines(w io.Writer, lines []string) error {
  bw := bufio.NewWriter(w)
  for _, line := range lines {
    bw.WriteString(line)
    bw.WriteByte('\n')
  }
  return bw.Flush()  // Don't forget to flush!
}
// 10K lines = ~3 syscalls = fast
```

**Buffer size selection:**

```go
// Default buffer: 4KB (good for most cases)
bw := bufio.NewWriter(w)

// Custom size for large writes
bw := bufio.NewWriterSize(w, 64*1024)  // 64KB

// Custom size for reading
br := bufio.NewReaderSize(r, 32*1024)  // 32KB
```

| Buffer Size | Use Case                | Memory | Syscall Reduction |
| ----------- | ----------------------- | ------ | ----------------- |
| 4KB         | Default, most uses      | Low    | ~4000x            |
| 16KB        | Network, moderate files | Medium | ~16000x           |
| 64KB        | Large files, streaming  | Higher | ~64000x           |
| 1MB         | Bulk data processing    | High   | Max throughput    |

**BOMvault example:**

```go
// In alert-writer, generating compliance reports
func (w *ReportWriter) WriteCSV(alerts []*Alert, out io.Writer) error {
  // WRONG: unbuffered CSV writing
  // csvWriter := csv.NewWriter(out)  // csv.Writer buffers, but...

  // RIGHT: buffer the underlying writer for optimal syscalls
  bw := bufio.NewWriterSize(out, 32*1024)  // 32KB buffer for report files
  csvWriter := csv.NewWriter(bw)

  // Write header
  csvWriter.Write([]string{"CVE", "Severity", "Component", "Status"})

  // Write data rows
  for _, alert := range alerts {
    csvWriter.Write([]string{
      alert.CVEID,
      alert.Severity,
      alert.ComponentName,
      alert.Status,
    })
  }

  csvWriter.Flush()
  if err := csvWriter.Error(); err != nil {
    return err
  }
  return bw.Flush()  // Flush outer buffer too
}

// Exporting 50K alerts:
// Unbuffered: 2.3s, high CPU in syscalls
// Buffered: 0.1s, minimal syscall overhead
```

**Reading with bufio:**

```go
// Buffered line reading (most common)
scanner := bufio.NewScanner(r)
for scanner.Scan() {
  line := scanner.Text()
  // process line
}

// Buffered byte reading
br := bufio.NewReader(r)
for {
  line, err := br.ReadString('\n')
  if err == io.EOF {
    break
  }
  // process line
}

// ReadSlice for zero-copy (advanced)
br := bufio.NewReader(r)
for {
  line, err := br.ReadSlice('\n')  // Returns slice into buffer
  if err == io.EOF {
    break
  }
  // line is only valid until next read!
  processSynchronously(line)
}
```

**When NOT to use bufio:**

```go
// 1. Already buffered (e.g., bytes.Buffer)
var buf bytes.Buffer
bw := bufio.NewWriter(&buf)  // Unnecessary double-buffering!

// 2. Single large write
data := make([]byte, 1<<20)  // 1MB
w.Write(data)  // One syscall anyway, bufio adds overhead

// 3. Need immediate delivery (real-time)
conn.Write(urgentData)  // Don't buffer time-sensitive data

// 4. Random access patterns
file.Seek(offset, 0)  // Buffering defeats random access
file.Read(small)

// 5. Memory-mapped files
mmap := syscall.Mmap(...)  // Already in memory
```

**Gotchas:**

```go
// WRONG: Forgetting to flush
bw := bufio.NewWriter(w)
bw.WriteString("data")
// Data may be lost if not flushed!

// RIGHT: Always flush
defer bw.Flush()

// WRONG: Ignoring flush errors
bw.Flush()  // Error discarded!

// RIGHT: Check flush errors
if err := bw.Flush(); err != nil {
  return fmt.Errorf("flush failed: %w", err)
}

// WRONG: Using WriteString result for position
n, _ := bw.WriteString("hello")  // n is bytes written to buffer
// NOT bytes written to underlying writer

// WRONG: Concurrent writes to bufio.Writer
// bufio.Writer is NOT safe for concurrent use
// Use sync.Mutex or separate writers
```

**Flush patterns:**

```go
// Pattern 1: defer flush (simple cases)
func write(w io.Writer) error {
  bw := bufio.NewWriter(w)
  defer bw.Flush()
  // ... writes ...
  return nil  // Flush error lost!
}

// Pattern 2: explicit flush with error (recommended)
func write(w io.Writer) error {
  bw := bufio.NewWriter(w)
  // ... writes ...
  return bw.Flush()
}

// Pattern 3: periodic flush for long operations
func writeLarge(w io.Writer, items []Item) error {
  bw := bufio.NewWriter(w)
  for i, item := range items {
    writeItem(bw, item)
    if i%10000 == 0 {
      if err := bw.Flush(); err != nil {
        return err
      }
    }
  }
  return bw.Flush()
}
```

**Combining with compression:**

```go
// Buffer before compression (most efficient)
func compressWrite(w io.Writer, data []byte) error {
  gw := gzip.NewWriter(w)
  bw := bufio.NewWriter(gw)  // Buffer feeds gzip

  _, err := bw.Write(data)
  if err != nil {
    return err
  }

  if err := bw.Flush(); err != nil {
    return err
  }
  return gw.Close()
}
```

**Profiling I/O syscalls:**

```bash
# Count syscalls with strace (Linux)
strace -c ./myprogram 2>&1 | grep -E "write|read"

# Before buffering: write() calls = N
# After buffering: write() calls = N/4096

# Profile with pprof
go tool pprof -http=:8080 http://localhost:8080/debug/pprof/profile?seconds=30
# Look for syscall.Write, syscall.Read in hot paths

# Check I/O wait time
go tool pprof -http=:8080 cpu.prof
# High time in syscall.Syscall6 = I/O bound
```

**References:**

- [bufio package](https://pkg.go.dev/bufio)
- [Effective Go: I/O](https://go.dev/doc/effective_go#io)
- [Linux syscall overhead](https://blog.packagecloud.io/the-definitive-guide-to-linux-system-calls/)
