---
title: Stream Large Bodies
impact: HIGH
impactDescription: Constant memory vs O(n) - 100MB file uses 32KB not 100MB
tags: io, go, performance, streaming, memory, http, files
---

## Stream Large Bodies

io.ReadAll loads entire content into memory before processing. For large files or HTTP responses, this causes memory spikes, GC pressure, and potential OOM. Streaming with io.Copy processes data in fixed-size chunks, keeping memory constant regardless of input size.

**Impact**: Memory usage becomes O(1) instead of O(n)

- io.ReadAll: allocates full content size (100MB file = 100MB RAM)
- io.Copy: uses 32KB buffer (100MB file = 32KB RAM)
- Prevents OOM for large uploads/downloads
- Reduces GC pause time from large allocations
- Enables processing files larger than available RAM

**Memory comparison:**

```go
// io.ReadAll memory usage
func readAllMemory(size int64) {
  // Allocates: size bytes for data
  //          + size bytes for copy (often)
  //          + reallocation overhead during growth
  // 100MB file often uses 200-300MB RAM
}

// io.Copy memory usage
func copyMemory(size int64) {
  // Allocates: 32KB buffer (fixed)
  // 100MB file uses 32KB RAM
}
```

**Benchmark comparison:**

```go
func BenchmarkReadAll(b *testing.B) {
  data := make([]byte, 10<<20)  // 10MB
  for i := 0; i < b.N; i++ {
    r := bytes.NewReader(data)
    all, _ := io.ReadAll(r)
    _ = all
  }
}
// 15000000 ns/op, 10485760 B/op, 1 allocs/op

func BenchmarkCopy(b *testing.B) {
  data := make([]byte, 10<<20)  // 10MB
  for i := 0; i < b.N; i++ {
    r := bytes.NewReader(data)
    io.Copy(io.Discard, r)
  }
}
// 3500000 ns/op, 32768 B/op, 1 allocs/op (4x faster, 320x less memory)
```

**Incorrect (read all then write):**

```go
func proxyDownload(w http.ResponseWriter, url string) error {
  resp, err := http.Get(url)
  if err != nil {
    return err
  }
  defer resp.Body.Close()

  // WRONG: loads entire file into memory
  data, err := io.ReadAll(resp.Body)
  if err != nil {
    return err
  }

  _, err = w.Write(data)
  return err
}
// 1GB download = 1GB+ RAM spike = potential OOM
```

**Correct (stream with io.Copy):**

```go
func proxyDownload(w http.ResponseWriter, url string) error {
  resp, err := http.Get(url)
  if err != nil {
    return err
  }
  defer resp.Body.Close()

  // Set content headers before streaming
  w.Header().Set("Content-Type", resp.Header.Get("Content-Type"))
  if cl := resp.ContentLength; cl > 0 {
    w.Header().Set("Content-Length", strconv.FormatInt(cl, 10))
  }

  // Stream directly - constant memory
  _, err = io.Copy(w, resp.Body)
  return err
}
// 1GB download = 32KB RAM = safe
```

**Custom buffer size:**

```go
// For very large files or slow networks
buf := make([]byte, 1<<20)  // 1MB buffer
_, err := io.CopyBuffer(w, r, buf)

// Buffer size guidelines:
// 32KB (default): Good for most cases
// 64KB-256KB: Fast networks, large files
// 1MB+: Bulk transfers, high-bandwidth
```

**BOMvault example:**

```go
// In sbom-scanner, downloading large container images
func (s *Scanner) DownloadImage(ctx context.Context, ref string, dest io.Writer) error {
  // WRONG: buffer entire image layer
  // layer, _ := io.ReadAll(layerReader)  // 500MB layer = OOM risk

  // RIGHT: stream layer directly to tar extractor
  resp, err := s.registryClient.GetBlob(ctx, ref)
  if err != nil {
    return err
  }
  defer resp.Body.Close()

  // Stream with progress tracking
  pr := &progressReader{
    reader: resp.Body,
    total:  resp.ContentLength,
    onProgress: func(n int64) {
      log.Printf("Downloaded %d / %d bytes", n, resp.ContentLength)
    },
  }

  // Decompress on the fly - never buffer compressed data
  gzr, err := gzip.NewReader(pr)
  if err != nil {
    return err
  }
  defer gzr.Close()

  // Stream directly to destination
  _, err = io.Copy(dest, gzr)
  return err
}

// Processing 2GB container image:
// ReadAll approach: OOM killed
// Streaming approach: 64KB peak memory, completes successfully
```

**Streaming JSON processing:**

```go
// WRONG: ReadAll then unmarshal
func parseJSON(r io.Reader) (*Data, error) {
  data, _ := io.ReadAll(r)  // 50MB JSON in memory
  var result Data
  json.Unmarshal(data, &result)
  return &result, nil
}

// RIGHT: Stream decode
func parseJSON(r io.Reader) (*Data, error) {
  var result Data
  err := json.NewDecoder(r).Decode(&result)
  return &result, err
}
// Decoder reads incrementally

// For large arrays - stream each element
func processLargeArray(r io.Reader) error {
  dec := json.NewDecoder(r)
  // Read opening bracket
  _, err := dec.Token()
  if err != nil {
    return err
  }
  // Process each element
  for dec.More() {
    var item Item
    if err := dec.Decode(&item); err != nil {
      return err
    }
    processItem(item)
  }
  return nil
}
```

**HTTP upload streaming:**

```go
// WRONG: Buffer upload then send
func upload(url string, data []byte) error {
  // Already buffered - can't stream
  return http.Post(url, "application/octet-stream", bytes.NewReader(data))
}

// RIGHT: Stream from reader
func uploadStream(url string, r io.Reader, size int64) error {
  req, err := http.NewRequest("POST", url, r)
  if err != nil {
    return err
  }
  req.ContentLength = size  // Important for progress
  req.Header.Set("Content-Type", "application/octet-stream")

  resp, err := http.DefaultClient.Do(req)
  if err != nil {
    return err
  }
  defer resp.Body.Close()
  return nil
}
```

**When NOT to stream:**

```go
// 1. Need random access
data, _ := io.ReadAll(r)
// Process data[1000:2000], then data[500:600]

// 2. Small payloads (< 64KB)
// Streaming overhead exceeds benefit
small, _ := io.ReadAll(r)  // OK for small data

// 3. Need to retry/replay
data, _ := io.ReadAll(r)
// First attempt
process(data)
// Retry with same data
process(data)

// 4. Need content length before reading
data, _ := io.ReadAll(r)
w.Header().Set("Content-Length", len(data))
w.Write(data)

// 5. Validation requires full content
data, _ := io.ReadAll(r)
if !isValid(data) {
  return errors.New("invalid")
}
process(data)
```

**Gotchas:**

```go
// WRONG: io.Copy without closing body
func fetch(url string) error {
  resp, _ := http.Get(url)
  io.Copy(io.Discard, resp.Body)
  // Connection not reusable - body not closed!
  return nil
}

// RIGHT: Always close body
func fetch(url string) error {
  resp, _ := http.Get(url)
  defer resp.Body.Close()
  io.Copy(io.Discard, resp.Body)
  return nil
}

// WRONG: Ignoring copy errors
io.Copy(w, r)  // Error lost!

// RIGHT: Handle errors
n, err := io.Copy(w, r)
if err != nil {
  return fmt.Errorf("copy failed after %d bytes: %w", n, err)
}

// WRONG: Assuming complete copy
io.Copy(w, r)
// May have partial copy on error

// RIGHT: Verify completion
n, err := io.Copy(w, r)
if err != nil {
  // Handle partial copy
}
if n != expectedSize {
  // Handle incomplete
}
```

**LimitReader for safety:**

```go
// Prevent unbounded reads
const maxSize = 100 << 20  // 100MB limit

func safeReadAll(r io.Reader) ([]byte, error) {
  limited := io.LimitReader(r, maxSize+1)
  data, err := io.ReadAll(limited)
  if err != nil {
    return nil, err
  }
  if len(data) > maxSize {
    return nil, errors.New("input too large")
  }
  return data, nil
}

// Stream with limit
func safeCopy(w io.Writer, r io.Reader) error {
  limited := io.LimitReader(r, maxSize)
  n, err := io.Copy(w, limited)
  if n == maxSize {
    return errors.New("input truncated at limit")
  }
  return err
}
```

**TeeReader for inspection while streaming:**

```go
// Hash while streaming
func copyWithHash(w io.Writer, r io.Reader) ([]byte, error) {
  h := sha256.New()
  tr := io.TeeReader(r, h)  // Writes to h while reading

  _, err := io.Copy(w, tr)
  if err != nil {
    return nil, err
  }

  return h.Sum(nil), nil
}

// Log while streaming (debug)
func debugStream(w io.Writer, r io.Reader) error {
  var logged bytes.Buffer
  tr := io.TeeReader(r, io.LimitWriter(&logged, 1000))  // First 1KB

  _, err := io.Copy(w, tr)
  log.Printf("Stream started with: %s...", logged.String())
  return err
}
```

**Profiling memory for streaming:**

```bash
# Check heap allocations
go tool pprof -inuse_space http://localhost:8080/debug/pprof/heap

# Look for large allocations from io.ReadAll, bytes.Buffer
(pprof) top
(pprof) list readAll

# Compare with streaming - should see flat memory profile

# Monitor during large transfer
watch -n1 'curl -s localhost:8080/debug/vars | jq .memstats.HeapAlloc'

# Before streaming: HeapAlloc spikes with file size
# After streaming: HeapAlloc stays constant (~32KB above baseline)
```

**References:**

- [io package](https://pkg.go.dev/io)
- [io.Copy vs io.ReadAll](https://blog.golang.org/io2013)
- [Streaming JSON in Go](https://medium.com/google-cloud/streaming-json-with-go-8144156f2bb4)
