---
title: List Program Files
impact: DIAGNOSTIC
impactDescription: Shows all files in compilation; essential for auditing program scope
tags: diag, typescript, performance, listFiles, debugging, scope
---

## List Program Files

The `--listFiles` flag prints every file included in the TypeScript compilation. This is essential for auditing program scope and finding unexpected files that inflate build times.

**Purpose:**

- Audit which files are compiled
- Find unexpected inclusions
- Verify exclude patterns work
- Count files for metrics

**When to use listFiles:**

1. **Build includes unexpected files**: Verify what's actually compiled
2. **After changing include/exclude**: Confirm expected behavior
3. **Comparing configurations**: See file count differences
4. **CI metrics**: Track file count over time

**How to run:**

```bash
# Via CLI flag
tsc --listFiles

# Count files
tsc --listFiles | wc -l

# Filter for source files (not node_modules)
tsc --listFiles | grep -v node_modules | wc -l

# Save to file
tsc --listFiles > compiled-files.txt
```

**Sample output:**

```
/project/node_modules/typescript/lib/lib.es2022.d.ts
/project/node_modules/@types/node/index.d.ts
/project/node_modules/@types/react/index.d.ts
/project/src/index.ts
/project/src/components/Button.tsx
/project/src/components/Card.tsx
/project/src/utils/helpers.ts
```

**How to analyze:**

```bash
# Count by directory
tsc --listFiles | sed 's|/[^/]*$||' | sort | uniq -c | sort -rn | head -20

# Sample output:
#   234 /project/node_modules/@types/react
#   156 /project/node_modules/@types/node
#    89 /project/src/components
#    45 /project/src/utils
#    23 /project/src/hooks

# Find unexpected patterns
tsc --listFiles | grep -v -E "(node_modules|^/project/src/)"

# Should be empty if only src is expected
```

**Common analysis commands:**

```bash
# Count source vs types
echo "Source files:" && tsc --listFiles | grep "^/project/src" | wc -l
echo "Type definitions:" && tsc --listFiles | grep "\.d\.ts$" | wc -l

# Find test files that shouldn't be compiled
tsc --listFiles | grep -E "\.(test|spec)\.(ts|tsx)$"

# Find build output that's being recompiled
tsc --listFiles | grep -E "(dist|build|out)/"

# List @types packages
tsc --listFiles | grep "node_modules/@types" | \
  sed 's|.*/node_modules/@types/\([^/]*\)/.*|\1|' | sort -u
```

**Diagnostic workflow:**

```bash
# Step 1: Get baseline count
echo "Total files:" && tsc --listFiles | wc -l
echo "Source files:" && tsc --listFiles | grep "/src/" | wc -l
echo "@types files:" && tsc --listFiles | grep "@types" | wc -l

# Step 2: Check for problems
# Too many source files? Check include patterns
# Too many @types? Check types array
# Unexpected directories? Check exclude

# Step 3: Compare to expectations
# A 100-file src should have ~100 source files
# Not 5000 (indicates include is too broad)
```

**Finding problems:**

**Problem: Build output being recompiled**

```bash
tsc --listFiles | grep "/dist/"
# /project/dist/index.js
# /project/dist/utils.js
```

**Fix:** Add dist to exclude

```json
{
  "exclude": ["dist", "build", "node_modules"]
}
```

---

**Problem: Test files in production build**

```bash
tsc --listFiles | grep "\.test\.ts"
# /project/src/utils.test.ts
# /project/src/helpers.test.ts
```

**Fix:** Exclude test files or use separate tsconfig

```json
{
  "exclude": ["**/*.test.ts", "**/*.spec.ts"]
}
```

---

**Problem: node_modules source being compiled**

```bash
tsc --listFiles | grep "node_modules" | grep -v "\.d\.ts$"
# /project/node_modules/some-pkg/src/index.ts
```

**Fix:** Ensure node_modules is excluded (should be by default)

```json
{
  "exclude": ["node_modules"]
}
```

**Comparing configurations:**

```bash
# Compare two tsconfig files
tsc -p tsconfig.json --listFiles | sort > files-main.txt
tsc -p tsconfig.build.json --listFiles | sort > files-build.txt
diff files-main.txt files-build.txt

# Find files in one but not other
comm -23 files-main.txt files-build.txt  # In main only
comm -13 files-main.txt files-build.txt  # In build only
```

**CI integration:**

```bash
#!/bin/bash
# Track file count over time

file_count=$(tsc --listFiles | wc -l)
source_count=$(tsc --listFiles | grep "/src/" | wc -l)
types_count=$(tsc --listFiles | grep "\.d\.ts$" | wc -l)

echo "Total: $file_count, Source: $source_count, Types: $types_count"

# Alert if file count increases dramatically
if [ "$file_count" -gt 10000 ]; then
  echo "WARNING: File count exceeds 10000"
  exit 1
fi
```

**listFiles vs explainFiles:**

| Flag             | Shows                | Use For                    |
| ---------------- | -------------------- | -------------------------- |
| `--listFiles`    | Just the file paths  | Counts, audits, diffs      |
| `--explainFiles` | Paths + why included | Debugging unexpected files |

Use `--listFiles` for quick counts, `--explainFiles` to understand why.

**When NOT to use:**

- When you need to know WHY files are included (use --explainFiles)
- In tsconfig.json permanently (just use as CLI flag)
- For timing information (use --diagnostics)

**References:**

- [TypeScript listFiles Option](https://www.typescriptlang.org/tsconfig/listFiles.html)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
