---
title: Use traceResolution
impact: DIAGNOSTIC
impactDescription: Shows module resolution steps; essential for debugging "module not found" and slow resolution
tags: diag, typescript, performance, traceResolution, debugging, module-resolution
---

## Use traceResolution

The `--traceResolution` flag prints every step TypeScript takes when resolving module imports. This is essential for debugging "cannot find module" errors and understanding why resolution is slow.

**Purpose:**

- Debug "cannot find module" errors
- Understand resolution algorithm behavior
- Find why wrong version of a module is used
- Diagnose slow module resolution

**When to use traceResolution:**

1. **Module not found errors**: See where TypeScript looked
2. **Wrong module resolved**: Find why incorrect path was chosen
3. **Slow resolution**: See excessive path checks
4. **After changing moduleResolution**: Verify expected behavior
5. **paths/baseUrl issues**: Debug path mapping

**How to run:**

```bash
# Via CLI flag (recommended - output is very verbose)
tsc --traceResolution 2>&1 | head -200

# Filter for specific module
tsc --traceResolution 2>&1 | grep -A20 "lodash"

# Save to file for analysis
tsc --traceResolution > resolution-trace.txt 2>&1

# Combine with noEmit for faster runs
tsc --traceResolution --noEmit 2>&1 | head -500
```

**Sample output:**

```
======== Resolving module 'lodash' from '/project/src/utils.ts'. ========
Explicitly specified module resolution kind: 'NodeNext'.
Resolving in CJS mode with conditions 'require', 'types', 'node'.
File '/project/src/lodash.ts' does not exist.
File '/project/src/lodash.tsx' does not exist.
File '/project/src/lodash.d.ts' does not exist.
File '/project/src/lodash/package.json' does not exist.
File '/project/src/lodash/index.ts' does not exist.
File '/project/src/lodash/index.tsx' does not exist.
File '/project/src/lodash/index.d.ts' does not exist.
Loading module 'lodash' from 'node_modules' folder, target file types: TypeScript, Declaration.
Searching all ancestor node_modules directories for preferred extensions: TypeScript, Declaration.
Directory '/project/src/node_modules' does not exist, skipping all lookups in it.
File '/project/node_modules/lodash/package.json' exists according to earlier cached lookups.
'package.json' has 'types' field 'index.d.ts' that references '/project/node_modules/lodash/index.d.ts'.
File '/project/node_modules/lodash/index.d.ts' exists - use it as a name resolution result.
======== Module name 'lodash' was successfully resolved to '/project/node_modules/lodash/index.d.ts'. ========
```

**How to interpret:**

| Log Pattern                          | Meaning                             |
| ------------------------------------ | ----------------------------------- |
| `does not exist`                     | TypeScript checked this path        |
| `exists according to cached lookups` | Path was cached from previous check |
| `successfully resolved`              | Final resolved path                 |
| `Module resolution kind`             | Which algorithm is being used       |
| `CJS mode` / `ESM mode`              | CommonJS vs ES Module resolution    |
| `Searching all ancestor`             | Walking up directory tree           |

**Debugging "cannot find module":**

```bash
# Find exactly where TypeScript looked
tsc --traceResolution 2>&1 | grep -A50 "Resolving module 'missing-module'"

# Common causes:
# 1. Missing @types package
# 2. Wrong moduleResolution setting
# 3. Missing export in package.json exports
# 4. Typo in import path
```

**Debugging slow resolution:**

```bash
# Count resolution attempts per module
tsc --traceResolution 2>&1 | grep "Resolving module" | \
  sed "s/.*module '\([^']*\)'.*/\1/" | sort | uniq -c | sort -rn | head -20

# Find modules with many "does not exist" checks
tsc --traceResolution 2>&1 | grep -B5 "does not exist" | \
  grep "Resolving module" | sort | uniq -c | sort -rn
```

**Common resolution problems:**

**Problem: Many "does not exist" before finding module**

```
File '/project/src/utils/node_modules/@org/lib' does not exist.
File '/project/src/node_modules/@org/lib' does not exist.
File '/project/node_modules/@org/lib/package.json' exists...
```

**Indicates:** Deep nesting or wrong resolution mode

**Fix:** Use `moduleResolution: "bundler"` or ensure dependencies are hoisted

---

**Problem: Wrong version resolved**

```
Module name '@org/lib' was successfully resolved to
  '/project/node_modules/other-pkg/node_modules/@org/lib/index.d.ts'
```

**Indicates:** Nested dependency taking precedence

**Fix:** Dedupe dependencies or add explicit dependency

---

**Problem: paths mapping not working**

```
'paths' option is specified, looking for a pattern to match module name '@org/lib'.
Module name '@org/lib', matched pattern '@org/*'.
Trying substitution '../../packages/*/src/index.ts', candidate module location: '../../packages/lib/src/index.ts'.
File '../../packages/lib/src/index.ts' does not exist.
```

**Indicates:** Path mapping points to non-existent file

**Fix:** Verify path exists and pattern is correct

**Diagnostic commands:**

```bash
# Check resolution for specific import
echo "import '@org/lib'" | tsc --traceResolution --noEmit --stdin 2>&1

# Compare resolution modes
tsc --traceResolution --moduleResolution node16 --noEmit 2>&1 | grep -A30 "lodash" > node16.txt
tsc --traceResolution --moduleResolution bundler --noEmit 2>&1 | grep -A30 "lodash" > bundler.txt
diff node16.txt bundler.txt

# Find all unresolved modules
tsc --traceResolution 2>&1 | grep "was not resolved"
```

**Resolution mode comparison:**

| Setting               | Behavior                              |
| --------------------- | ------------------------------------- |
| `node` (legacy)       | Classic Node.js, ignores exports      |
| `node16` / `nodenext` | Node.js with exports support          |
| `bundler`             | Like node16 but allows extension-less |

**When NOT to use:**

- In tsconfig.json (way too verbose)
- Regular builds (significant overhead)
- When you don't have resolution issues

**Combining with other diagnostics:**

```bash
# Full resolution debugging session
tsc --traceResolution --explainFiles --noEmit 2>&1 | \
  grep -E "(Resolving module|was.*resolved|Matched by)" > full-trace.txt
```

**References:**

- [TypeScript traceResolution Option](https://www.typescriptlang.org/tsconfig/traceResolution.html)
- [TypeScript Module Resolution](https://www.typescriptlang.org/docs/handbook/module-resolution.html)
