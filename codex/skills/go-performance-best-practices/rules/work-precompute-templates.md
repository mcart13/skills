---
title: Precompute Templates
impact: MEDIUM
impactDescription: 10-100x faster rendering - template parsing is expensive text processing
tags: work, go, performance, template, parse, cache, html
---

## Precompute Templates

Template parsing involves lexical analysis, syntax tree construction, and validation - expensive text processing. Parsing the same template on every request is wasteful. Parse templates once at initialization (or first use), then Execute() is just tree walking and interpolation - much faster.

**Impact**: Order of magnitude improvement for template-heavy apps

- Template parsing: ~10-100 microseconds
- Template execution: ~1-10 microseconds
- Parsing per request: 10-100x overhead
- Parse once, execute many: optimal
- Critical for HTML rendering, email generation, report generation

**Benchmark comparison:**

```go
var templateSrc = `Hello, {{.Name}}! You have {{.Count}} messages.`

func BenchmarkParseEveryTime(b *testing.B) {
  data := map[string]interface{}{"Name": "User", "Count": 5}
  for i := 0; i < b.N; i++ {
    tmpl := template.Must(template.New("t").Parse(templateSrc))
    var buf bytes.Buffer
    tmpl.Execute(&buf, data)
  }
}
// 25000 ns/op, 15 allocs/op

func BenchmarkCachedTemplate(b *testing.B) {
  tmpl := template.Must(template.New("t").Parse(templateSrc))
  data := map[string]interface{}{"Name": "User", "Count": 5}
  b.ResetTimer()
  for i := 0; i < b.N; i++ {
    var buf bytes.Buffer
    tmpl.Execute(&buf, data)
  }
}
// 800 ns/op, 2 allocs/op (30x faster)
```

**Incorrect (parse per request):**

```go
func renderPage(w http.ResponseWriter, data *PageData) error {
  // Parses template every request!
  tmpl, err := template.ParseFiles("templates/page.html")
  if err != nil {
    return err
  }
  return tmpl.Execute(w, data)
}
// 1000 req/s = 1000 parses/s = slow
```

**Correct (parse once):**

```go
var pageTemplate = template.Must(template.ParseFiles("templates/page.html"))

func renderPage(w http.ResponseWriter, data *PageData) error {
  return pageTemplate.Execute(w, data)
}
// 1000 req/s = 0 parses/s = fast
```

**BOMvault example:**

```go
// In alert-writer, generating compliance reports
var (
  // Parse all templates at startup
  reportTemplates = template.Must(template.New("reports").Funcs(template.FuncMap{
    "severity":   formatSeverity,
    "date":       formatDate,
    "escapeCVE":  escapeCVEID,
  }).ParseGlob("templates/reports/*.html"))
)

type ReportGenerator struct {
  templates *template.Template
}

func NewReportGenerator() *ReportGenerator {
  return &ReportGenerator{
    templates: reportTemplates,
  }
}

func (g *ReportGenerator) GenerateFDAReport(w io.Writer, data *FDAReportData) error {
  // Execute pre-parsed template
  return g.templates.ExecuteTemplate(w, "fda_510k.html", data)
}

func (g *ReportGenerator) GenerateSOC2Report(w io.Writer, data *SOC2ReportData) error {
  return g.templates.ExecuteTemplate(w, "soc2_audit.html", data)
}

// Generating 1000 reports:
// Parse per request: 15 seconds
// Cached templates: 0.5 seconds
```

**Multiple templates:**

```go
// Load all templates into a single *Template
var templates = template.Must(template.ParseGlob("templates/*.html"))

func renderTemplate(w http.ResponseWriter, name string, data interface{}) error {
  return templates.ExecuteTemplate(w, name, data)
}

// Or organize by directory
var (
  pageTemplates  = template.Must(template.ParseGlob("templates/pages/*.html"))
  emailTemplates = template.Must(template.ParseGlob("templates/emails/*.html"))
  reportTemplates = template.Must(template.ParseGlob("templates/reports/*.html"))
)
```

**Template with custom functions:**

```go
// Define functions before parsing
var funcs = template.FuncMap{
  "upper": strings.ToUpper,
  "lower": strings.ToLower,
  "json":  func(v interface{}) string {
    b, _ := json.Marshal(v)
    return string(b)
  },
  "date": func(t time.Time) string {
    return t.Format("2006-01-02")
  },
}

// Parse with functions
var templates = template.Must(
  template.New("").Funcs(funcs).ParseGlob("templates/*.html"),
)
```

**Lazy initialization pattern:**

```go
import "sync"

var (
  templatesOnce sync.Once
  templates     *template.Template
)

func getTemplates() *template.Template {
  templatesOnce.Do(func() {
    templates = template.Must(template.ParseGlob("templates/*.html"))
  })
  return templates
}

func renderPage(w http.ResponseWriter, name string, data interface{}) error {
  return getTemplates().ExecuteTemplate(w, name, data)
}
```

**Development mode with hot reload:**

```go
// In development, you may want to reload templates
// Use build tags to switch behavior

// +build !dev

var templates = template.Must(template.ParseGlob("templates/*.html"))

func getTemplates() *template.Template {
  return templates
}

// +build dev

func getTemplates() *template.Template {
  // Parse every time in dev mode for hot reload
  return template.Must(template.ParseGlob("templates/*.html"))
}
```

**text/template vs html/template:**

```go
import (
  "html/template"  // For HTML - auto-escapes
  "text/template"  // For plain text - no escaping
)

// HTML templates (web pages, emails)
var htmlTmpl = template.Must(template.New("page").Parse(`
  <h1>{{.Title}}</h1>
  <p>{{.Content}}</p>
`))
// Auto-escapes .Title and .Content to prevent XSS

// Text templates (config files, plain text)
var textTmpl = text.Must(text.New("config").Parse(`
  name = {{.Name}}
  value = {{.Value}}
`))
// No escaping - use for non-HTML output
```

**Template execution to buffer:**

```go
// Execute to buffer first (for error handling, Content-Length)
func renderPage(w http.ResponseWriter, data interface{}) error {
  var buf bytes.Buffer
  if err := templates.ExecuteTemplate(&buf, "page.html", data); err != nil {
    return err  // Don't write partial response on error
  }

  w.Header().Set("Content-Type", "text/html; charset=utf-8")
  w.Header().Set("Content-Length", strconv.Itoa(buf.Len()))
  _, err := buf.WriteTo(w)
  return err
}
```

**When NOT to cache templates:**

```go
// 1. User-provided templates (security risk!)
// Never parse untrusted template content
userTemplate := getUserInput()
tmpl := template.Must(template.New("").Parse(userTemplate))  // DANGEROUS!

// 2. Development hot reload
// Parse every time for faster iteration

// 3. Templates loaded from database that change
// May need invalidation strategy

// 4. Very large number of rarely-used templates
// Lazy loading may be better
```

**Gotchas:**

```go
// WRONG: template.Must in handler (panics in production!)
func handler(w http.ResponseWriter, r *http.Request) {
  tmpl := template.Must(template.ParseFiles("page.html"))  // May panic!
  tmpl.Execute(w, data)
}

// RIGHT: Parse at init, handle errors gracefully
var tmpl *template.Template
var tmplErr error

func init() {
  tmpl, tmplErr = template.ParseFiles("page.html")
}

func handler(w http.ResponseWriter, r *http.Request) {
  if tmplErr != nil {
    http.Error(w, "Template error", 500)
    return
  }
  tmpl.Execute(w, data)
}

// WRONG: Concurrent template modification
var tmpl = template.Must(template.New("").Parse("..."))

func handler(w http.ResponseWriter, r *http.Request) {
  tmpl.Funcs(customFuncs)  // RACE CONDITION!
  tmpl.Execute(w, data)
}

// RIGHT: Configure before use, then read-only
var tmpl = template.Must(template.New("").Funcs(funcs).Parse("..."))

// WRONG: Ignoring execution errors
templates.Execute(w, data)  // Error ignored!

// RIGHT: Handle execution errors
if err := templates.Execute(w, data); err != nil {
  log.Printf("Template error: %v", err)
  http.Error(w, "Internal error", 500)
}
```

**Template pool for execution buffers:**

```go
var bufPool = sync.Pool{
  New: func() interface{} {
    return new(bytes.Buffer)
  },
}

func renderTemplate(w http.ResponseWriter, name string, data interface{}) error {
  buf := bufPool.Get().(*bytes.Buffer)
  buf.Reset()
  defer bufPool.Put(buf)

  if err := templates.ExecuteTemplate(buf, name, data); err != nil {
    return err
  }

  w.Header().Set("Content-Type", "text/html")
  _, err := buf.WriteTo(w)
  return err
}
```

**Profiling template performance:**

```bash
# CPU profile - template parsing shows in lexer/parser
go tool pprof -http=:8080 cpu.prof
# Look for: text/template.(*Template).Parse, html/template.*

# Allocation profile
go tool pprof -alloc_objects heap.prof
# High allocations in template.* = parsing per request

# Benchmark templates
go test -bench=BenchmarkTemplate -benchmem

# Compare cached vs uncached
```

**References:**

- [text/template](https://pkg.go.dev/text/template)
- [html/template](https://pkg.go.dev/html/template)
- [Template Security](https://pkg.go.dev/html/template#hdr-Security_Model)
