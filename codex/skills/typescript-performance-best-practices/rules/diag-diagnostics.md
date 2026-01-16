---
title: Use diagnostics for Quick Stats
impact: DIAGNOSTIC
impactDescription: Lightweight timing overview; faster than extendedDiagnostics for quick checks
tags: diag, typescript, performance, diagnostics, debugging, quick-check
---

## Use diagnostics for Quick Stats

The `--diagnostics` flag provides a lighter-weight view of compiler timings compared to `--extendedDiagnostics`. Use it for quick checks when you need basic timing information without the full diagnostic overhead.

**Purpose:**

- Quick build time overview
- Less verbose than extendedDiagnostics
- Good for CI build summaries
- Fast sanity checks

**When to use diagnostics vs extendedDiagnostics:**

| Flag                    | Use Case                       | Detail Level |
| ----------------------- | ------------------------------ | ------------ |
| `--diagnostics`         | Quick timing check             | Basic        |
| `--extendedDiagnostics` | Deep performance investigation | Full         |

**How to run:**

```bash
# Via CLI flag
tsc --diagnostics

# Or in tsconfig.json
{
  "compilerOptions": {
    "diagnostics": true
  }
}

# Combined with noEmit
tsc --diagnostics --noEmit
```

**Sample output:**

```
Files:            1523
Lines:          434503
Nodes:         1847234
Identifiers:    487234
Symbols:        892341
Types:          234567
Memory used:  1245678K
I/O read:        0.42s
I/O write:       0.12s
Parse time:      1.23s
Bind time:       0.45s
Check time:     12.34s
Emit time:       0.87s
Total time:     14.89s
```

**How to interpret:**

| Metric     | What It Tells You                     |
| ---------- | ------------------------------------- |
| Files      | Total files in compilation            |
| Lines      | Total lines of code processed         |
| Nodes      | AST node count (complexity indicator) |
| Types      | Number of type constructs created     |
| Memory     | Peak memory usage                     |
| Parse time | Time parsing source files             |
| Bind time  | Time creating symbol tables           |
| Check time | Time type-checking (usually largest)  |
| Emit time  | Time writing output files             |

**Quick CI integration:**

```yaml
# GitHub Actions example
- name: TypeScript Build
  run: |
    tsc --diagnostics --noEmit | tee tsc-output.txt
    echo "## TypeScript Build Stats" >> $GITHUB_STEP_SUMMARY
    grep -E "^(Files|Total time|Memory used):" tsc-output.txt >> $GITHUB_STEP_SUMMARY
```

**Shell one-liner for timing:**

```bash
# Just get total time
tsc --diagnostics --noEmit 2>&1 | grep "Total time"

# Compare before/after
echo "Before:" && tsc --diagnostics --noEmit 2>&1 | grep "Total time"
# Make change
echo "After:" && tsc --diagnostics --noEmit 2>&1 | grep "Total time"
```

**When to use diagnostics:**

- Quick "how long does this take?" checks
- CI summaries where you want basic stats
- Before deciding if deeper investigation is needed
- Regular health checks

**When to use extendedDiagnostics instead:**

- Investigating specific slow phases
- Need instantiation counts
- Need cache size information
- Detailed performance optimization

**Package.json script pattern:**

```json
{
  "scripts": {
    "typecheck": "tsc --noEmit",
    "typecheck:stats": "tsc --diagnostics --noEmit",
    "typecheck:full-stats": "tsc --extendedDiagnostics --noEmit"
  }
}
```

**Tracking performance over time:**

```bash
#!/bin/bash
# save as track-tsc-perf.sh

date=$(date +%Y-%m-%d)
stats=$(tsc --diagnostics --noEmit 2>&1)

total_time=$(echo "$stats" | grep "Total time:" | awk '{print $3}')
files=$(echo "$stats" | grep "^Files:" | awk '{print $2}')
memory=$(echo "$stats" | grep "Memory used:" | awk '{print $3}')

echo "$date,$files,$total_time,$memory" >> tsc-perf-history.csv
```

**References:**

- [TypeScript diagnostics Option](https://www.typescriptlang.org/tsconfig/diagnostics.html)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
