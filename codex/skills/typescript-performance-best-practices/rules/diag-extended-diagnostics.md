---
title: Use extendedDiagnostics
impact: DIAGNOSTIC
impactDescription: Surfaces detailed timing breakdown; essential first step for identifying slow compilation phases
tags: diag, typescript, performance, extendedDiagnostics, debugging, profiling
---

## Use extendedDiagnostics

The `--extendedDiagnostics` flag provides a detailed breakdown of time spent in each compilation phase: parsing, binding, type-checking, and emit. This is the essential first step for diagnosing slow TypeScript builds.

**Purpose:**

- Identifies which compilation phase is slow
- Shows memory usage and file counts
- Reveals I/O time (reading files from disk)
- First-line diagnostic for any performance issue

**When to use extendedDiagnostics:**

1. **Build feels slow**: First diagnostic to run
2. **Comparing configurations**: Measure impact of tsconfig changes
3. **After dependency updates**: Detect regressions
4. **CI optimization**: Find opportunities for caching

**How to run:**

```bash
# Via CLI flag (recommended for diagnostics)
tsc --extendedDiagnostics

# Or in tsconfig.json (for persistent measurement)
{
  "compilerOptions": {
    "extendedDiagnostics": true
  }
}

# Combine with noEmit for pure type-check timing
tsc --extendedDiagnostics --noEmit
```

**Sample output:**

```
Files:                         1523
Lines of Library:             42518
Lines of Definitions:        156247
Lines of TypeScript:         234891
Lines of JavaScript:              0
Lines of JSON:                  847
Lines of Other:                   0
Identifiers:                 487234
Symbols:                     892341
Types:                       234567
Instantiations:              987654
Memory used:               1245678K
Assignability cache size:    123456
Identity cache size:          12345
Subtype cache size:           23456
Strict subtype cache size:    34567
I/O Read time:                0.42s
Parse time:                   1.23s
ResolveModule time:           0.31s
ResolveTypeReference time:    0.05s
Program time:                 2.01s
Bind time:                    0.45s
Check time:                  12.34s   <-- Usually the bottleneck
Emit time:                    0.87s
Total time:                  15.67s
```

**How to interpret results:**

| Metric               | What It Tells You               | If High, Check...                   |
| -------------------- | ------------------------------- | ----------------------------------- |
| Files                | Total files in program          | `include`/`exclude` patterns        |
| Lines of Definitions | .d.ts file size                 | `skipLibCheck`, `types` array       |
| Types                | Number of type constructs       | Complex generics, large unions      |
| Instantiations       | Generic instantiation count     | Overused generics, type recursion   |
| Memory used          | Peak memory consumption         | Program scope, file count           |
| I/O Read time        | Disk read overhead              | SSD, exclude node_modules           |
| Parse time           | Tokenizing/AST creation         | File count, file sizes              |
| ResolveModule time   | Module resolution overhead      | `paths` complexity, resolution mode |
| Check time           | Type-checking (usually largest) | Type complexity, union sizes        |
| Emit time            | Output generation               | Declaration emit, source maps       |

**Diagnostic workflow:**

```bash
# Step 1: Get baseline
tsc --extendedDiagnostics --noEmit > baseline.txt

# Step 2: Make change (e.g., enable skipLibCheck)
# Edit tsconfig.json

# Step 3: Measure again
tsc --extendedDiagnostics --noEmit > after.txt

# Step 4: Compare
diff baseline.txt after.txt
```

**Common patterns and fixes:**

| Pattern                     | Likely Cause             | Fix                               |
| --------------------------- | ------------------------ | --------------------------------- |
| High "Files" count          | Broad `include` patterns | Narrow `include`, split projects  |
| High "Lines of Definitions" | Many @types packages     | `skipLibCheck: true`              |
| High "Instantiations"       | Complex generics         | Simplify generic constraints      |
| High "Check time" vs others | Type complexity          | Annotate exports, simplify unions |
| High "I/O Read time"        | Slow disk or many files  | Use SSD, incremental builds       |
| High "ResolveModule time"   | Complex `paths` patterns | Simplify paths, use exports       |

**Quick health check script:**

```bash
#!/bin/bash
# save as check-tsc-health.sh

echo "Running TypeScript diagnostics..."
output=$(tsc --extendedDiagnostics --noEmit 2>&1)

files=$(echo "$output" | grep "^Files:" | awk '{print $2}')
check_time=$(echo "$output" | grep "Check time:" | awk '{print $3}')
total_time=$(echo "$output" | grep "Total time:" | awk '{print $3}')
memory=$(echo "$output" | grep "Memory used:" | awk '{print $3}')

echo "Files: $files"
echo "Check time: $check_time"
echo "Total time: $total_time"
echo "Memory: $memory"

# Warnings
if [ "$files" -gt 5000 ]; then
  echo "WARNING: High file count. Consider project references."
fi
```

**Comparing incremental vs full build:**

```bash
# Full build
rm -rf node_modules/.cache/tsc
tsc --extendedDiagnostics --noEmit
# Note total time

# Incremental build (no changes)
tsc --extendedDiagnostics --noEmit
# Should be much faster

# If incremental isn't faster, check:
# - incremental: true in tsconfig
# - .tsbuildinfo file exists
```

**When NOT to use in tsconfig.json:**

- Production builds (adds overhead)
- CI pipelines (unless measuring)
- When you're not actively debugging

Use as a CLI flag instead: `tsc --extendedDiagnostics`

**Combining with other diagnostics:**

```bash
# Full diagnostic suite
tsc --extendedDiagnostics --listFiles --explainFiles > full-diag.txt 2>&1

# For module resolution issues
tsc --extendedDiagnostics --traceResolution 2>&1 | head -500

# For deep performance analysis
tsc --extendedDiagnostics --generateTrace ./trace
```

**References:**

- [TypeScript extendedDiagnostics Option](https://www.typescriptlang.org/tsconfig/extendedDiagnostics.html)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
