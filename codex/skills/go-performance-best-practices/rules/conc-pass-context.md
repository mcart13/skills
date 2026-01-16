---
title: Pass Context Through Call Chains
impact: HIGH
impactDescription: Prevents wasted work and enables graceful cancellation across service boundaries
tags: conc, go, performance, context, timeout, cancellation
---

## Pass Context Through Call Chains

Context carries deadlines, cancellation signals, and request-scoped values across API boundaries. When context is not propagated, downstream operations continue even after the caller has cancelled or timed out. This wastes resources and can cause cascading failures. Always accept context as first parameter and pass it to all blocking calls.

**Impact**: Prevents wasted work and enables graceful degradation

- Without context: operations continue after cancellation
- With context: immediate termination on cancel/timeout
- Prevents cascading failures in microservices
- Enables request-scoped tracing and logging
- Standard Go convention for all I/O operations

**Wasted work example:**

```go
// Client cancels after 100ms, but server continues for 30s
func HandleRequest(w http.ResponseWriter, r *http.Request) {
  ctx := r.Context()  // Has deadline/cancellation from client

  // WRONG: Ignores context
  result := expensiveOperation()  // Runs for 30 seconds

  // Client disconnected 29.9 seconds ago!
  json.NewEncoder(w).Encode(result)  // Error: connection closed
}
```

**Incorrect (context not passed):**

```go
func ProcessOrder(ctx context.Context, orderID string) error {
  order, err := FetchOrder(orderID)  // No ctx - can't cancel
  if err != nil {
    return err
  }

  items, err := FetchItems(order.ItemIDs)  // No ctx - can't cancel
  if err != nil {
    return err
  }

  return ChargePayment(order.PaymentID, order.Total)  // No ctx
}
// If caller cancels, all three operations continue to completion
```

**Correct (context propagated):**

```go
func ProcessOrder(ctx context.Context, orderID string) error {
  order, err := FetchOrder(ctx, orderID)
  if err != nil {
    return err  // Returns immediately if ctx cancelled
  }

  items, err := FetchItems(ctx, order.ItemIDs)
  if err != nil {
    return err
  }

  return ChargePayment(ctx, order.PaymentID, order.Total)
}
```

**Context propagation patterns:**

```go
// HTTP client
func FetchData(ctx context.Context, url string) ([]byte, error) {
  req, err := http.NewRequestWithContext(ctx, "GET", url, nil)
  if err != nil {
    return nil, err
  }
  resp, err := http.DefaultClient.Do(req)
  // ...
}

// Database query
func GetUser(ctx context.Context, id string) (*User, error) {
  return db.QueryRowContext(ctx,
    "SELECT * FROM users WHERE id = $1", id).Scan(&user)
}

// gRPC call
func CallService(ctx context.Context, req *pb.Request) (*pb.Response, error) {
  return client.SomeMethod(ctx, req)  // Deadline propagated automatically
}

// Redis/cache
func GetCached(ctx context.Context, key string) (string, error) {
  return redisClient.Get(ctx, key).Result()
}
```

**Adding timeouts:**

```go
func ProcessWithTimeout(parentCtx context.Context, data []byte) error {
  // Create context with timeout
  ctx, cancel := context.WithTimeout(parentCtx, 30*time.Second)
  defer cancel()  // Always cancel to release resources

  return process(ctx, data)  // Will be cancelled after 30s
}

// With deadline (specific time)
func ProcessWithDeadline(ctx context.Context, deadline time.Time) error {
  ctx, cancel := context.WithDeadline(ctx, deadline)
  defer cancel()

  return process(ctx)
}
```

**BOMvault example:**

```go
// In vulnerability-enricher, enriching SBOM with vulnerability data
func (e *Enricher) EnrichSBOM(ctx context.Context, sbom *SBOM) error {
  // Create child context with timeout for entire enrichment
  ctx, cancel := context.WithTimeout(ctx, 5*time.Minute)
  defer cancel()

  // Fetch vulnerability database
  vulnDB, err := e.fetchVulnDB(ctx)
  if err != nil {
    return fmt.Errorf("fetching vuln db: %w", err)
  }

  // Enrich each component
  g, ctx := errgroup.WithContext(ctx)
  g.SetLimit(20)

  for _, comp := range sbom.Components {
    comp := comp
    g.Go(func() error {
      // Each lookup respects parent context
      vulns, err := e.lookupVulns(ctx, vulnDB, comp.PURL)
      if err != nil {
        if ctx.Err() != nil {
          return ctx.Err()  // Parent cancelled
        }
        log.Printf("warning: lookup failed for %s: %v", comp.PURL, err)
        return nil
      }
      comp.Vulnerabilities = vulns
      return nil
    })
  }

  return g.Wait()
}

// Processing 5000 components with client timeout:
// Without ctx: continues for minutes after client disconnect
// With ctx: stops immediately on disconnect, frees resources
```

**Request-scoped values:**

```go
// Keys should be unexported types to avoid collisions
type ctxKey string

const (
  requestIDKey ctxKey = "requestID"
  userIDKey    ctxKey = "userID"
)

// Set values at request entry point
func middleware(next http.Handler) http.Handler {
  return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
    ctx := r.Context()
    ctx = context.WithValue(ctx, requestIDKey, uuid.New().String())
    ctx = context.WithValue(ctx, userIDKey, getUserID(r))
    next.ServeHTTP(w, r.WithContext(ctx))
  })
}

// Read values anywhere in call chain
func logError(ctx context.Context, err error) {
  reqID, _ := ctx.Value(requestIDKey).(string)
  log.Printf("[%s] error: %v", reqID, err)
}
```

**When NOT to propagate context:**

```go
// 1. Background jobs that must complete
func backgroundCleanup() {
  ctx := context.Background()  // No parent to cancel us
  // This must finish regardless of any request
  cleanup(ctx)
}

// 2. Server shutdown cleanup
func (s *Server) Shutdown(ctx context.Context) error {
  // ctx here is shutdown context, not request context
  // May want longer timeout for graceful shutdown
  cleanupCtx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
  defer cancel()
  return s.cleanup(cleanupCtx)
}

// 3. Fire-and-forget operations (use carefully!)
go func() {
  // Detached context for async logging/metrics
  ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
  defer cancel()
  metrics.Record(ctx, data)
}()
```

**Common mistakes:**

```go
// WRONG: context.TODO() in production
func Handle(ctx context.Context) {
  doSomething(context.TODO())  // Ignores cancellation!
}
// context.TODO() is for "I'll add proper context later"
// Should never appear in production code paths

// WRONG: Storing context in struct
type Service struct {
  ctx context.Context  // DON'T DO THIS
}
// Context should flow through function parameters

// WRONG: Using context after Done
func process(ctx context.Context) {
  data := fetch(ctx)
  // ctx may be cancelled here
  store(ctx, data)  // May fail unexpectedly
}
// Check ctx.Err() after long operations

// RIGHT: Check after potentially slow operations
func process(ctx context.Context) error {
  data, err := fetch(ctx)
  if err != nil {
    return err
  }
  if ctx.Err() != nil {
    return ctx.Err()  // Don't store if cancelled
  }
  return store(ctx, data)
}
```

**Profiling context usage:**

```bash
# Trace shows context flow and cancellations
go test -trace=trace.out
go tool trace trace.out
# Look for "Goroutine analysis" and blocked time

# Check for goroutines blocked on context.Done
go tool pprof http://localhost:8080/debug/pprof/goroutine
(pprof) web
# Look for context-related stacks
```

**References:**

- [context package](https://pkg.go.dev/context)
- [Go Concurrency Patterns: Context](https://go.dev/blog/context)
- [Context is for cancelation](https://dave.cheney.net/2017/01/26/context-is-for-cancelation)
