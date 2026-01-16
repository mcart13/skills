---
title: Generate a Compiler Trace
impact: DIAGNOSTIC
impactDescription: Produces Chrome DevTools-compatible trace; reveals exactly where type-checking time is spent
tags: diag, typescript, performance, generateTrace, profiling, chrome-devtools
---

## Generate a Compiler Trace

The `--generateTrace` flag produces detailed trace files that can be viewed in Chrome DevTools Performance tab or other trace viewers. This reveals exactly which types, files, and operations consume compilation time.

**Purpose:**

- Pinpoint exact source of slow compilation
- Identify expensive type instantiations
- Find problematic type definitions
- Visualize compilation timeline

**When to use generateTrace:**

1. **extendedDiagnostics shows high Check time**: Drill into what's slow
2. **Specific file suspected**: Verify if it's the bottleneck
3. **Type complexity issues**: Find expensive generic instantiations
4. **Before/after comparison**: Measure optimization impact

**How to run:**

```bash
# Generate trace to directory
tsc --generateTrace ./trace

# This creates:
# ./trace/trace.json     - Main trace file
# ./trace/types.json     - Type information

# Combine with other flags
tsc --generateTrace ./trace --noEmit
```

**How to view the trace:**

```bash
# Method 1: Chrome DevTools
# 1. Open Chrome
# 2. Navigate to chrome://tracing
# 3. Click "Load" and select trace/trace.json
# 4. Use WASD keys to navigate

# Method 2: Perfetto (recommended for large traces)
# 1. Open https://ui.perfetto.dev/
# 2. Drop trace.json file
# 3. Better handling of large files

# Method 3: VS Code extension
# Install "Trace Viewer" extension
# Open trace.json directly
```

**Understanding the trace:**

The trace shows a timeline of compiler operations:

```
|-- Program
|   |-- createSourceFile (index.ts)
|   |-- createSourceFile (utils.ts)
|   |-- ...
|-- Bind
|   |-- bindSourceFile (index.ts)
|   |-- ...
|-- Check
|   |-- checkSourceFile (index.ts)
|   |   |-- checkExpression
|   |   |   |-- instantiateType (GenericType<...>)  <-- Often the bottleneck
|   |   |-- checkCallExpression
|   |-- checkSourceFile (utils.ts)
|-- Emit
```

**What to look for:**

| Pattern                              | Indicates                    | Fix                               |
| ------------------------------------ | ---------------------------- | --------------------------------- |
| Long `checkSourceFile`               | Expensive file to type-check | Simplify types in that file       |
| Many `instantiateType`               | Complex generics             | Add explicit type annotations     |
| Long `getResolvedSignature`          | Overload resolution          | Reduce overloads, simplify        |
| Long `isTypeAssignableTo`            | Complex assignability checks | Simplify union/intersection types |
| Many small `structuredTypeRelatedTo` | Large union comparisons      | Reduce union size                 |

**Finding the bottleneck:**

```bash
# After viewing trace, you'll see something like:
# checkSourceFile(src/components/DataGrid.tsx) - 4.2s
#
# This tells you DataGrid.tsx is the problem file

# Investigate that file:
# 1. Look for complex generic types
# 2. Check for large unions
# 3. Find deeply nested type operations
```

**Analyzing types.json:**

```bash
# types.json contains type information
# Use jq to analyze

# Find largest types by display string length (rough complexity proxy)
cat trace/types.json | jq -r '.types[] | "\(.display | length) \(.display)"' | \
  sort -rn | head -20

# Find most instantiated types
cat trace/types.json | jq -r '.types[] | select(.instantiatedType) | .display' | \
  sort | uniq -c | sort -rn | head -20
```

**Diagnostic workflow:**

```bash
# Step 1: Generate trace
rm -rf trace && tsc --generateTrace trace --noEmit

# Step 2: Check trace file size (larger = more work)
ls -lh trace/trace.json

# Step 3: Open in Chrome DevTools
# chrome://tracing -> Load -> trace/trace.json

# Step 4: Find longest operations
# In DevTools, sort by "Self Time" or "Total Time"

# Step 5: Identify problematic code
# Note the file names and type names from slow operations

# Step 6: Fix and re-measure
# Make changes, regenerate trace, compare
```

**Common patterns in traces:**

**Large union type checking:**

```
instantiateType (takes 500ms)
  → structuredTypeRelatedTo (repeated 1000x)
```

Fix: Reduce union size or use discriminated unions

**Recursive type evaluation:**

```
checkTypeAssignableTo
  → getIndexedAccessType
    → getIndexedAccessType (recursive)
      → ... (deep nesting)
```

Fix: Add explicit type annotations to break recursion

**Expensive generic instantiation:**

```
instantiateType (UtilityType<ComplexArg>)
  → takes 800ms
```

Fix: Simplify the utility type or cache the result via type alias

**Comparing traces:**

```bash
# Before optimization
tsc --generateTrace trace-before --noEmit

# After optimization
tsc --generateTrace trace-after --noEmit

# Compare file sizes (rough comparison)
ls -lh trace-before/trace.json trace-after/trace.json

# For detailed comparison, use trace viewer
# Open both in separate Chrome tabs
```

**When NOT to use:**

- Quick diagnostics (use --extendedDiagnostics)
- Regular builds (significant overhead)
- When file count is the issue (use --listFiles)

**Trace size considerations:**

```bash
# Large projects produce huge traces
# Consider focusing on specific packages:
cd packages/problematic-package
tsc --generateTrace ./trace --noEmit

# Or use incremental to trace only changed files
tsc --incremental --generateTrace ./trace
```

**References:**

- [TypeScript generateTrace Option](https://www.typescriptlang.org/tsconfig/generateTrace.html)
- [Chrome Tracing](https://www.chromium.org/developers/how-tos/trace-event-profiling-tool/)
- [Perfetto Trace Viewer](https://ui.perfetto.dev/)
