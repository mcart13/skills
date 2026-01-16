---
title: Set Server Timeouts
impact: HIGH
impactDescription: Prevents resource exhaustion - slowloris attack uses 0 server memory without timeouts
tags: io, go, performance, http, server, timeout, security, dos
---

## Set Server Timeouts

An http.Server without timeouts is vulnerable to slowloris attacks and resource exhaustion. A malicious client can open connections, send data slowly (or not at all), and hold resources indefinitely. Proper timeouts bound resource usage and protect against DoS.

**Impact**: Security and stability critical

- No timeout: single client can exhaust server resources
- Slowloris attack: 10K connections, 0 server memory, server dies
- ReadHeaderTimeout: protects header read phase
- IdleTimeout: reclaims inactive connections
- WriteTimeout: prevents stuck writers
- Critical for any public-facing service

**Timeout types explained:**

| Timeout           | What it bounds                  | Recommended | Notes                              |
| ----------------- | ------------------------------- | ----------- | ---------------------------------- |
| ReadTimeout       | Entire request read             | 10-30s      | Includes body                      |
| ReadHeaderTimeout | Header read only                | 5-10s       | Critical for slowloris defense     |
| WriteTimeout      | Response write                  | 10-60s      | Includes body                      |
| IdleTimeout       | Keep-alive connection idle time | 60-120s     | Reclaims inactive connections      |
| Handler timeout   | Your handler execution          | varies      | Use context or http.TimeoutHandler |

**Timeline of HTTP request:**

```
Client connects
    ↓
[--- ReadHeaderTimeout ---]
Headers received
    ↓
[------ ReadTimeout ------]  (includes headers + body)
Body received
    ↓
Handler executes
    ↓
[------ WriteTimeout -----]
Response sent
    ↓
[------ IdleTimeout ------]  (waiting for next request on same conn)
Next request or close
```

**Incorrect (no timeouts):**

```go
// Vulnerable to slowloris and resource exhaustion
srv := &http.Server{
  Addr: ":8080",
}
srv.ListenAndServe()

// Attack: nc -v localhost 8080
// Then type nothing... connection held forever
// Repeat 10,000 times = server unusable
```

**Correct (timeouts set):**

```go
srv := &http.Server{
  Addr: ":8080",

  // Critical: prevents slowloris
  ReadHeaderTimeout: 5 * time.Second,

  // Bound total request read time
  ReadTimeout: 30 * time.Second,

  // Bound response write time
  WriteTimeout: 30 * time.Second,

  // Reclaim idle keep-alive connections
  IdleTimeout: 120 * time.Second,

  // Limit header size
  MaxHeaderBytes: 1 << 20,  // 1MB
}
```

**BOMvault example:**

```go
// In api-gateway, handling large SBOM uploads
func NewServer(handler http.Handler) *http.Server {
  return &http.Server{
    Handler: handler,

    // Quick header timeout - slow headers are suspicious
    ReadHeaderTimeout: 5 * time.Second,

    // Long read timeout for large SBOM uploads
    ReadTimeout: 5 * time.Minute,

    // Long write timeout for large vulnerability reports
    WriteTimeout: 5 * time.Minute,

    // Keep connections for API clients
    IdleTimeout: 120 * time.Second,

    // Reasonable header limit
    MaxHeaderBytes: 1 << 20,  // 1MB

    // Connection settings
    ConnState: func(conn net.Conn, state http.ConnState) {
      // Track connection states for monitoring
      metrics.ConnectionState(state.String())
    },
  }
}

// For specific endpoints needing longer timeouts
func wrapWithTimeout(h http.Handler, timeout time.Duration) http.Handler {
  return http.TimeoutHandler(h, timeout, "request timeout")
}

// SBOM upload: 10 minutes
mux.Handle("/api/sbom/upload", wrapWithTimeout(uploadHandler, 10*time.Minute))

// Quick health check: 5 seconds
mux.Handle("/health", wrapWithTimeout(healthHandler, 5*time.Second))
```

**Per-handler timeouts:**

```go
// http.TimeoutHandler wraps handler with timeout
handler := http.TimeoutHandler(myHandler, 30*time.Second, "timeout")

// Or use context in handler
func handler(w http.ResponseWriter, r *http.Request) {
  ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
  defer cancel()

  // Use ctx for all operations
  result, err := doWork(ctx)
  if err == context.DeadlineExceeded {
    http.Error(w, "request took too long", http.StatusGatewayTimeout)
    return
  }
  // ...
}

// Middleware approach
func TimeoutMiddleware(timeout time.Duration) func(http.Handler) http.Handler {
  return func(next http.Handler) http.Handler {
    return http.TimeoutHandler(next, timeout, "timeout")
  }
}
```

**Different timeouts for different endpoints:**

```go
func setupRoutes() *http.ServeMux {
  mux := http.NewServeMux()

  // Quick endpoints - tight timeout
  quickTimeout := http.TimeoutHandler
  mux.Handle("/api/health", quickTimeout(healthHandler, 5*time.Second, ""))
  mux.Handle("/api/status", quickTimeout(statusHandler, 5*time.Second, ""))

  // Normal API - moderate timeout
  apiTimeout := func(h http.Handler) http.Handler {
    return http.TimeoutHandler(h, 30*time.Second, "request timeout")
  }
  mux.Handle("/api/projects", apiTimeout(projectsHandler))
  mux.Handle("/api/sboms", apiTimeout(sbomsHandler))

  // Long operations - extended timeout
  longTimeout := func(h http.Handler) http.Handler {
    return http.TimeoutHandler(h, 5*time.Minute, "operation timeout")
  }
  mux.Handle("/api/scan", longTimeout(scanHandler))
  mux.Handle("/api/export", longTimeout(exportHandler))

  return mux
}
```

**Streaming responses and timeouts:**

```go
// WriteTimeout resets with each successful write
// So streaming works if you write regularly

func streamHandler(w http.ResponseWriter, r *http.Request) {
  flusher, ok := w.(http.Flusher)
  if !ok {
    http.Error(w, "streaming not supported", 500)
    return
  }

  for i := 0; i < 100; i++ {
    fmt.Fprintf(w, "data: %d\n\n", i)
    flusher.Flush()  // Resets WriteTimeout
    time.Sleep(100 * time.Millisecond)
  }
}

// For true long-polling, disable timeout or use hijack
func longPollHandler(w http.ResponseWriter, r *http.Request) {
  // Hijack for full control (no server timeouts apply)
  hijacker, ok := w.(http.Hijacker)
  if !ok {
    http.Error(w, "hijacking not supported", 500)
    return
  }
  conn, _, _ := hijacker.Hijack()
  defer conn.Close()

  // Now you control timeouts
  conn.SetDeadline(time.Now().Add(30 * time.Minute))
  // ...
}
```

**When NOT to use aggressive timeouts:**

```go
// 1. WebSocket connections
// Use hijack instead of server timeouts

// 2. Server-Sent Events (SSE)
// Need longer WriteTimeout or periodic writes

// 3. Large file uploads
srv := &http.Server{
  ReadTimeout: 10 * time.Minute,  // Allow large uploads
}

// 4. Proxy/reverse proxy
// Timeout should be longer than upstream
srv := &http.Server{
  ReadTimeout:  upstreamTimeout + 10*time.Second,
  WriteTimeout: upstreamTimeout + 10*time.Second,
}
```

**Gotchas:**

```go
// WRONG: WriteTimeout too short for large responses
srv := &http.Server{
  WriteTimeout: 5 * time.Second,
}
// Large JSON response may timeout mid-write

// RIGHT: Match timeout to response size
// Or use http.TimeoutHandler per-endpoint

// WRONG: ReadTimeout applies to entire request
srv := &http.Server{
  ReadTimeout: 5 * time.Second,  // Includes body!
}
// Large upload will fail

// RIGHT: Use ReadHeaderTimeout for slowloris
srv := &http.Server{
  ReadHeaderTimeout: 5 * time.Second,  // Just headers
  ReadTimeout:       5 * time.Minute,   // Includes body
}

// WRONG: http.TimeoutHandler writes 503 after timeout
handler := http.TimeoutHandler(h, 5*time.Second, "")
// If handler already wrote headers, panic!

// RIGHT: Don't write headers in long handlers
// Or don't use http.TimeoutHandler for streaming

// WRONG: Assuming IdleTimeout kills active requests
// IdleTimeout only applies between requests
```

**Graceful shutdown with timeouts:**

```go
srv := &http.Server{
  Addr: ":8080",
  ReadHeaderTimeout: 5 * time.Second,
  IdleTimeout:       120 * time.Second,
}

// Handle shutdown signals
go func() {
  sigint := make(chan os.Signal, 1)
  signal.Notify(sigint, os.Interrupt, syscall.SIGTERM)
  <-sigint

  // Give active requests time to complete
  ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
  defer cancel()

  if err := srv.Shutdown(ctx); err != nil {
    log.Printf("Shutdown error: %v", err)
  }
}()

srv.ListenAndServe()
```

**Monitoring timeout events:**

```go
// Wrap handler to track timeouts
func TimeoutTracker(next http.Handler, timeout time.Duration) http.Handler {
  return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
    done := make(chan struct{})
    go func() {
      next.ServeHTTP(w, r)
      close(done)
    }()

    select {
    case <-done:
      // Normal completion
    case <-time.After(timeout):
      metrics.TimeoutCount.Inc()
      log.Printf("Request timeout: %s %s", r.Method, r.URL.Path)
    }
  })
}

// Check server ConnState for connection lifecycle
srv := &http.Server{
  ConnState: func(conn net.Conn, state http.ConnState) {
    switch state {
    case http.StateNew:
      metrics.ConnectionsNew.Inc()
    case http.StateActive:
      metrics.ConnectionsActive.Inc()
    case http.StateIdle:
      metrics.ConnectionsIdle.Inc()
    case http.StateClosed:
      metrics.ConnectionsClosed.Inc()
    }
  },
}
```

**Testing timeout behavior:**

```bash
# Test slowloris (should timeout quickly with ReadHeaderTimeout)
nc localhost 8080
# Type slowly or not at all
# Should disconnect after ReadHeaderTimeout

# Test idle timeout
curl -v --keepalive-time 10 http://localhost:8080/
# Wait > IdleTimeout
# Connection should close

# Test large upload timeout
dd if=/dev/zero bs=1M count=100 | curl -X POST --data-binary @- http://localhost:8080/upload
# Should complete within ReadTimeout or fail
```

**References:**

- [net/http Server](https://pkg.go.dev/net/http#Server)
- [So you want to expose Go on the Internet](https://blog.cloudflare.com/exposing-go-on-the-internet/)
- [Complete Guide to HTTP Timeouts](https://blog.cloudflare.com/the-complete-guide-to-golang-net-http-timeouts/)
