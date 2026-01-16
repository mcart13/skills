---
title: Reuse http.Client
impact: HIGH
impactDescription: 10-100x faster requests - enables connection pooling and keep-alive
tags: io, go, performance, http, connection, pooling, network
---

## Reuse http.Client

Creating a new http.Client for each request defeats connection pooling. Each new client creates fresh TCP connections, TLS handshakes (expensive!), and transport state. A shared client reuses connections via HTTP keep-alive, amortizing connection setup across many requests.

**Impact**: Order of magnitude improvement for repeated requests

- New client per request: TCP handshake + TLS handshake every time
- Shared client: connection reused, handshake once
- TLS handshake alone: 50-200ms
- Keep-alive request: 1-5ms
- Critical for API clients, service-to-service calls

**Cost breakdown:**

| Operation         | Time      | Notes                   |
| ----------------- | --------- | ----------------------- |
| TCP handshake     | 1-50ms    | RTT dependent           |
| TLS handshake     | 50-200ms  | Multiple round trips    |
| Keep-alive reuse  | 0ms       | Already connected       |
| DNS lookup        | 1-100ms   | Cached after first      |
| HTTP request/resp | 1-50ms    | Actual work             |
| **New client**    | 100-400ms | All overhead every time |
| **Reused client** | 1-50ms    | Just the request        |

**Benchmark comparison:**

```go
func BenchmarkNewClient(b *testing.B) {
  ts := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
    w.Write([]byte("ok"))
  }))
  defer ts.Close()

  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    client := &http.Client{}  // New client each time
    resp, _ := client.Get(ts.URL)
    io.Copy(io.Discard, resp.Body)
    resp.Body.Close()
  }
}
// 450000 ns/op - new connection every request

func BenchmarkReusedClient(b *testing.B) {
  ts := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
    w.Write([]byte("ok"))
  }))
  defer ts.Close()

  client := &http.Client{}  // Shared client
  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    resp, _ := client.Get(ts.URL)
    io.Copy(io.Discard, resp.Body)
    resp.Body.Close()
  }
}
// 45000 ns/op - connection reused (10x faster)
```

**Incorrect (new client per request):**

```go
func fetch(url string) ([]byte, error) {
  client := &http.Client{}  // Creates new transport, new connection pool
  resp, err := client.Get(url)
  if err != nil {
    return nil, err
  }
  defer resp.Body.Close()
  return io.ReadAll(resp.Body)
}

// Called 1000 times = 1000 TCP connections, 1000 TLS handshakes
```

**Correct (shared client):**

```go
var httpClient = &http.Client{
  Timeout: 30 * time.Second,
}

func fetch(url string) ([]byte, error) {
  resp, err := httpClient.Get(url)
  if err != nil {
    return nil, err
  }
  defer resp.Body.Close()
  return io.ReadAll(resp.Body)
}

// Called 1000 times = ~10 TCP connections (pooled), reused
```

**Proper client configuration:**

```go
var httpClient = &http.Client{
  Timeout: 30 * time.Second,
  Transport: &http.Transport{
    // Connection pool settings
    MaxIdleConns:        100,
    MaxIdleConnsPerHost: 10,
    IdleConnTimeout:     90 * time.Second,

    // Timeouts
    DialContext: (&net.Dialer{
      Timeout:   10 * time.Second,
      KeepAlive: 30 * time.Second,
    }).DialContext,
    TLSHandshakeTimeout: 10 * time.Second,

    // HTTP/2
    ForceAttemptHTTP2: true,
  },
}
```

**BOMvault example:**

```go
// In vulnerability-enricher, fetching CVE data from NVD
type NVDClient struct {
  client  *http.Client
  baseURL string
  apiKey  string
}

func NewNVDClient(apiKey string) *NVDClient {
  return &NVDClient{
    client: &http.Client{
      Timeout: 60 * time.Second,
      Transport: &http.Transport{
        MaxIdleConns:        20,
        MaxIdleConnsPerHost: 20,  // All to same host (NVD)
        IdleConnTimeout:     120 * time.Second,
        TLSHandshakeTimeout: 10 * time.Second,
        ForceAttemptHTTP2:   true,
      },
    },
    baseURL: "https://services.nvd.nist.gov/rest/json/cves/2.0",
    apiKey:  apiKey,
  }
}

func (c *NVDClient) GetCVE(ctx context.Context, cveID string) (*CVE, error) {
  req, err := http.NewRequestWithContext(ctx, "GET",
    c.baseURL+"?cveId="+cveID, nil)
  if err != nil {
    return nil, err
  }
  req.Header.Set("apiKey", c.apiKey)

  resp, err := c.client.Do(req)  // Reuses connection
  if err != nil {
    return nil, err
  }
  defer resp.Body.Close()

  var result nvdResponse
  if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
    return nil, err
  }
  return &result.CVE, nil
}

// Enriching 1000 CVEs:
// New client per request: 150 seconds (TLS overhead)
// Shared client: 15 seconds (connection reuse)
```

**Multiple hosts pattern:**

```go
// For clients that hit multiple different hosts
type MultiHostClient struct {
  client *http.Client
}

func NewMultiHostClient() *MultiHostClient {
  return &MultiHostClient{
    client: &http.Client{
      Timeout: 30 * time.Second,
      Transport: &http.Transport{
        MaxIdleConns:        100,  // Total across all hosts
        MaxIdleConnsPerHost: 10,   // Per host limit
        IdleConnTimeout:     60 * time.Second,
      },
    },
  }
}

// Connections pooled separately per host
// Host A: up to 10 idle connections
// Host B: up to 10 idle connections
// Total: up to 100 idle connections
```

**Per-host client pattern:**

```go
// When you need different settings per service
type ServiceClients struct {
  nvd     *http.Client  // Long timeout for slow API
  github  *http.Client  // Fast, many concurrent
  internal *http.Client  // No TLS
}

func NewServiceClients() *ServiceClients {
  return &ServiceClients{
    nvd: &http.Client{
      Timeout: 120 * time.Second,
      Transport: &http.Transport{
        MaxIdleConnsPerHost: 5,  // Rate limited API
      },
    },
    github: &http.Client{
      Timeout: 30 * time.Second,
      Transport: &http.Transport{
        MaxIdleConnsPerHost: 20,  // High concurrency OK
      },
    },
    internal: &http.Client{
      Timeout: 5 * time.Second,
      Transport: &http.Transport{
        TLSClientConfig: nil,  // No TLS for internal
      },
    },
  }
}
```

**When NOT to reuse client:**

```go
// 1. Different TLS configurations needed
clientA := &http.Client{
  Transport: &http.Transport{
    TLSClientConfig: &tls.Config{
      RootCAs: customCAPool,  // Custom CA
    },
  },
}

// 2. Different proxy settings
clientProxy := &http.Client{
  Transport: &http.Transport{
    Proxy: http.ProxyURL(proxyURL),
  },
}

// 3. Per-request client certificates (rare)
// Each request needs different cert

// 4. Testing (want clean state)
func TestAPI(t *testing.T) {
  client := &http.Client{}  // Fresh for test isolation
  // ...
}
```

**Gotchas:**

```go
// WRONG: Not reading/closing body (leaks connection)
func fetch(url string) error {
  resp, err := httpClient.Get(url)
  if err != nil {
    return err
  }
  // Body not read - connection can't be reused!
  return nil
}

// RIGHT: Always drain and close body
func fetch(url string) error {
  resp, err := httpClient.Get(url)
  if err != nil {
    return err
  }
  defer resp.Body.Close()
  io.Copy(io.Discard, resp.Body)  // Drain body
  return nil
}

// WRONG: http.DefaultClient with default timeouts
resp, _ := http.Get(url)  // No timeout - can hang forever

// RIGHT: Custom client with timeouts
var client = &http.Client{Timeout: 30 * time.Second}
resp, _ := client.Get(url)

// WRONG: Sharing client across contexts without cancellation
func fetch(ctx context.Context, url string) error {
  resp, _ := httpClient.Get(url)  // Ignores context!
  // ...
}

// RIGHT: Use NewRequestWithContext
func fetch(ctx context.Context, url string) error {
  req, _ := http.NewRequestWithContext(ctx, "GET", url, nil)
  resp, _ := httpClient.Do(req)  // Respects context cancellation
  // ...
}
```

**Connection leak detection:**

```go
// Monitor idle connections
func monitorConnections() {
  ticker := time.NewTicker(10 * time.Second)
  for range ticker.C {
    // Check connection count via debug endpoint
    log.Printf("Open connections: check /debug/pprof/goroutine")
  }
}

// Look for goroutine leaks from unclosed connections
// go tool pprof http://localhost:8080/debug/pprof/goroutine
// Search for "net/http" in stack traces
```

**HTTP/2 multiplexing:**

```go
// HTTP/2 multiplexes requests over single connection
client := &http.Client{
  Transport: &http.Transport{
    ForceAttemptHTTP2: true,
  },
}

// With HTTP/2:
// - Single TCP connection per host
// - Multiple concurrent requests on same connection
// - Even better connection reuse
```

**Profiling HTTP client performance:**

```bash
# Trace HTTP requests
GODEBUG=http2debug=1 ./myservice

# Monitor connection reuse
curl localhost:8080/debug/vars | jq '.transport_pool'

# Profile for connection setup overhead
go tool pprof -http=:8080 cpu.prof
# Look for: crypto/tls.*, net.(*Dialer).DialContext

# Check goroutines for connection leaks
go tool pprof http://localhost:8080/debug/pprof/goroutine
# High count of "net/http" goroutines = leak
```

**References:**

- [net/http package](https://pkg.go.dev/net/http)
- [HTTP/2 in Go](https://go.dev/blog/http2-server-push)
- [Don't use Go's default HTTP client](https://medium.com/@nate510/don-t-use-go-s-default-http-client-4804cb19f779)
