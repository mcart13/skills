---
title: Tune http.Transport
impact: HIGH
impactDescription: 2-10x throughput increase - defaults are too conservative for high-load services
tags: io, go, performance, http, transport, connection, pooling, tuning
---

## Tune http.Transport

Default http.Transport settings are conservative: 2 idle connections per host, 100 total. For services making many concurrent requests to the same host, this bottleneck causes connection churn. Tuning MaxIdleConns, MaxIdleConnsPerHost, and timeouts dramatically improves throughput.

**Impact**: Major throughput improvement for HTTP-heavy services

- Default MaxIdleConnsPerHost: 2 (far too low)
- Concurrent requests > 2: creates new connections
- Connection setup: 50-200ms (TLS)
- Properly tuned: connection reuse, minimal latency
- Critical for API clients, microservice communication

**Default vs tuned comparison:**

| Setting               | Default | Recommended       | Notes                      |
| --------------------- | ------- | ----------------- | -------------------------- |
| MaxIdleConns          | 100     | 100-1000          | Total pool size            |
| MaxIdleConnsPerHost   | 2       | 10-100            | Per-host limit (critical!) |
| MaxConnsPerHost       | 0       | Match concurrency | Hard limit per host        |
| IdleConnTimeout       | 90s     | 30-120s           | When to close idle         |
| TLSHandshakeTimeout   | 10s     | 5-15s             | TLS setup timeout          |
| ResponseHeaderTimeout | 0       | 10-60s            | Header wait timeout        |
| ExpectContinueTimeout | 1s      | 1s                | 100-continue timeout       |

**Benchmark comparison:**

```go
func BenchmarkDefaultTransport(b *testing.B) {
  ts := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
    w.Write([]byte("ok"))
  }))
  defer ts.Close()

  client := &http.Client{}  // Default transport
  b.RunParallel(func(pb *testing.PB) {
    for pb.Next() {
      resp, _ := client.Get(ts.URL)
      io.Copy(io.Discard, resp.Body)
      resp.Body.Close()
    }
  })
}
// With 100 goroutines: connection thrashing, high latency

func BenchmarkTunedTransport(b *testing.B) {
  ts := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
    w.Write([]byte("ok"))
  }))
  defer ts.Close()

  client := &http.Client{
    Transport: &http.Transport{
      MaxIdleConns:        100,
      MaxIdleConnsPerHost: 100,
    },
  }
  b.RunParallel(func(pb *testing.PB) {
    for pb.Next() {
      resp, _ := client.Get(ts.URL)
      io.Copy(io.Discard, resp.Body)
      resp.Body.Close()
    }
  })
}
// With 100 goroutines: stable connections, 5-10x throughput
```

**Incorrect (default transport):**

```go
// Default: MaxIdleConnsPerHost = 2
client := &http.Client{}

// 10 concurrent requests to same host:
// - 2 reuse connections
// - 8 create new connections (50-200ms each!)
// - Poor performance under load
```

**Correct (tuned transport):**

```go
client := &http.Client{
  Timeout: 30 * time.Second,
  Transport: &http.Transport{
    // Connection pool
    MaxIdleConns:        100,
    MaxIdleConnsPerHost: 100,  // Match expected concurrency
    MaxConnsPerHost:     100,  // Hard limit

    // Timeouts
    IdleConnTimeout:       90 * time.Second,
    TLSHandshakeTimeout:   10 * time.Second,
    ResponseHeaderTimeout: 10 * time.Second,
    ExpectContinueTimeout: 1 * time.Second,

    // Connection settings
    DialContext: (&net.Dialer{
      Timeout:   10 * time.Second,
      KeepAlive: 30 * time.Second,
    }).DialContext,

    // Enable HTTP/2
    ForceAttemptHTTP2: true,
  },
}
```

**BOMvault example:**

```go
// In graph-ingest, fetching SBOMs from multiple sources
type SBOMFetcher struct {
  client *http.Client
}

func NewSBOMFetcher(maxConcurrency int) *SBOMFetcher {
  return &SBOMFetcher{
    client: &http.Client{
      Timeout: 2 * time.Minute,  // Large SBOMs can be slow
      Transport: &http.Transport{
        // Match concurrency to expected parallel fetches
        MaxIdleConns:        maxConcurrency * 2,
        MaxIdleConnsPerHost: maxConcurrency,
        MaxConnsPerHost:     maxConcurrency,

        // Generous timeouts for large transfers
        IdleConnTimeout:       120 * time.Second,
        TLSHandshakeTimeout:   15 * time.Second,
        ResponseHeaderTimeout: 30 * time.Second,

        // Read buffer for large responses
        ReadBufferSize:  64 * 1024,
        WriteBufferSize: 64 * 1024,

        // Compression
        DisableCompression: false,
      },
    },
  }
}

func (f *SBOMFetcher) FetchConcurrently(ctx context.Context, urls []string) error {
  g, ctx := errgroup.WithContext(ctx)
  g.SetLimit(50)  // Match transport settings

  for _, url := range urls {
    url := url
    g.Go(func() error {
      return f.fetchOne(ctx, url)
    })
  }
  return g.Wait()
}

// Fetching 100 SBOMs concurrently:
// Default transport: 45 seconds (connection thrashing)
// Tuned transport: 8 seconds (proper pooling)
```

**Tuning for specific scenarios:**

```go
// Single host, high concurrency (API client)
transport := &http.Transport{
  MaxIdleConns:        200,
  MaxIdleConnsPerHost: 200,  // All to one host
  MaxConnsPerHost:     200,
  IdleConnTimeout:     120 * time.Second,
}

// Many hosts, moderate concurrency (web crawler)
transport := &http.Transport{
  MaxIdleConns:        1000,  // Many hosts
  MaxIdleConnsPerHost: 10,    // Few per host
  MaxConnsPerHost:     20,
  IdleConnTimeout:     30 * time.Second,  // Short - many hosts
}

// Internal service mesh (low latency)
transport := &http.Transport{
  MaxIdleConns:        500,
  MaxIdleConnsPerHost: 100,
  IdleConnTimeout:     300 * time.Second,  // Long - stable peers
  DisableKeepAlives:   false,
}

// Batch job (high throughput, few connections)
transport := &http.Transport{
  MaxIdleConns:        10,
  MaxIdleConnsPerHost: 10,
  ReadBufferSize:      256 * 1024,  // Large reads
  WriteBufferSize:     256 * 1024,  // Large writes
}
```

**HTTP/2 considerations:**

```go
// HTTP/2 multiplexes requests over single TCP connection
transport := &http.Transport{
  ForceAttemptHTTP2: true,
  // With HTTP/2, MaxIdleConnsPerHost less critical
  // Multiple requests share single connection
}

// Disable HTTP/2 if needed (rare)
transport := &http.Transport{
  ForceAttemptHTTP2: false,
  TLSNextProto:      make(map[string]func(string, *tls.Conn) http.RoundTripper),
}
```

**When NOT to tune aggressively:**

```go
// 1. Memory-constrained environments
// Each idle connection uses memory
transport := &http.Transport{
  MaxIdleConns:        10,  // Low to save memory
  MaxIdleConnsPerHost: 5,
}

// 2. Short-lived processes
// Connections won't be reused anyway
// Default is fine

// 3. Serverless functions
// Container may be recycled
transport := &http.Transport{
  DisableKeepAlives: true,  // No pooling benefit
}

// 4. Proxies or load balancers in between
// They may have their own limits
// Match their settings
```

**Gotchas:**

```go
// WRONG: MaxIdleConnsPerHost > MaxIdleConns
transport := &http.Transport{
  MaxIdleConns:        50,
  MaxIdleConnsPerHost: 100,  // Silently capped to 50!
}

// RIGHT: MaxIdleConns >= MaxIdleConnsPerHost
transport := &http.Transport{
  MaxIdleConns:        100,
  MaxIdleConnsPerHost: 100,
}

// WRONG: Not closing idle connections on shutdown
client := &http.Client{Transport: transport}
// On shutdown, connections leak

// RIGHT: Close idle connections
defer transport.CloseIdleConnections()

// WRONG: Sharing transport across incompatible uses
// One use needs proxy, another doesn't
var sharedTransport = &http.Transport{...}

// RIGHT: Separate transports for different needs
var proxyTransport = &http.Transport{Proxy: ...}
var directTransport = &http.Transport{}

// WRONG: Very long IdleConnTimeout with many hosts
transport := &http.Transport{
  MaxIdleConns:    10000,
  IdleConnTimeout: 300 * time.Second,
}
// Memory bloat from holding too many connections

// RIGHT: Balance timeout with host count
transport := &http.Transport{
  MaxIdleConns:    1000,
  IdleConnTimeout: 60 * time.Second,  // Reclaim faster
}
```

**Connection lifecycle:**

```go
// Connection states:
// 1. Dial → New connection
// 2. Active → Processing request
// 3. Idle → In pool, waiting for reuse
// 4. Expired → IdleConnTimeout reached, closed

// Connection pool behavior:
// - Request arrives
// - Check pool for idle connection to host
// - If found: reuse
// - If not found: dial new (up to MaxConnsPerHost)
// - If at limit: wait for available connection
// - After response: return to pool (if within limits)
```

**Monitoring transport metrics:**

```go
// Custom transport with metrics
type MetricsTransport struct {
  transport *http.Transport
  reused    atomic.Int64
  created   atomic.Int64
}

func (t *MetricsTransport) RoundTrip(req *http.Request) (*http.Response, error) {
  trace := &httptrace.ClientTrace{
    GotConn: func(info httptrace.GotConnInfo) {
      if info.Reused {
        t.reused.Add(1)
      } else {
        t.created.Add(1)
      }
    },
  }
  req = req.WithContext(httptrace.WithClientTrace(req.Context(), trace))
  return t.transport.RoundTrip(req)
}

// Log periodically
func (t *MetricsTransport) Stats() {
  reused := t.reused.Load()
  created := t.created.Load()
  total := reused + created
  if total > 0 {
    log.Printf("Connection reuse: %.1f%% (%d reused, %d created)",
      float64(reused)/float64(total)*100, reused, created)
  }
}

// Target: >90% reuse rate for repeated requests to same host
```

**Profiling transport performance:**

```bash
# Enable HTTP debug
GODEBUG=http2debug=1 ./myservice

# Trace connection events
import "net/http/httptrace"
# Add trace to requests

# Check for connection pool exhaustion
# Symptoms: requests waiting, high latency variance

# Monitor with runtime metrics
curl localhost:8080/debug/vars | jq '.memstats'
# High NumGC with transport churn

# Profile for TLS overhead
go tool pprof cpu.prof
# Look for: crypto/tls.*, net.(*Dialer).*
# High percentages = poor connection reuse
```

**References:**

- [net/http Transport](https://pkg.go.dev/net/http#Transport)
- [HTTP Client connection pooling](https://www.loginradius.com/blog/engineering/tune-the-go-http-client-for-high-performance/)
- [Optimizing HTTP client](https://stuartleeks.com/posts/connection-re-use-in-golang-with-http-client/)
