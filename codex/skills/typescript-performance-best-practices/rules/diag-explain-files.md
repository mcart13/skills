---
title: Use explainFiles
impact: DIAGNOSTIC
impactDescription: Shows WHY each file is included; essential for finding unexpected dependencies
tags: diag, typescript, performance, explainFiles, debugging, includes
---

## Use explainFiles

The `--explainFiles` flag shows why each file is part of the compilation, tracing the chain of imports and configuration that pulled it in. This is essential for finding unexpected files that slow down builds.

**Purpose:**

- Understand why a file is included
- Find unexpected dependencies
- Trace import chains
- Debug "why is node_modules/X being compiled?"

**When to use explainFiles:**

1. **Unexpected file count**: Build includes more files than expected
2. **node_modules being compiled**: Files outside src are included
3. **After adding dependencies**: Verify only expected files added
4. **Type error in unexpected file**: Find what's pulling it in

**How to run:**

```bash
# Via CLI flag (recommended)
tsc --explainFiles

# Pipe to file (output can be very long)
tsc --explainFiles > explained-files.txt

# Search for specific file
tsc --explainFiles 2>&1 | grep -A5 "problematic-file.ts"

# Via tsconfig (not recommended - very verbose)
{
  "compilerOptions": {
    "explainFiles": true
  }
}
```

**Sample output:**

```
node_modules/typescript/lib/lib.es2022.d.ts
  Library referenced via 'es2022' from compilerOptions

node_modules/@types/node/index.d.ts
  Entry point of type library 'node' specified in compilerOptions

src/index.ts
  Matched by include pattern 'src/**/*' in 'tsconfig.json'

src/utils/helpers.ts
  Imported via './utils/helpers' from file 'src/index.ts'

node_modules/lodash-es/lodash.d.ts
  Imported via 'lodash-es' from file 'src/utils/helpers.ts'

node_modules/some-package/dist/internal.d.ts
  Imported via './internal' from file 'node_modules/some-package/dist/index.d.ts'
```

**How to interpret:**

| Reason Pattern                 | Meaning                          |
| ------------------------------ | -------------------------------- |
| `Matched by include pattern`   | Directly included by tsconfig    |
| `Imported via '...' from file` | Pulled in by an import statement |
| `Library referenced via`       | lib compiler option              |
| `Entry point of type library`  | @types package or types array    |
| `Part of 'files' list`         | Explicitly listed in files array |
| `Referenced via triple-slash`  | /// <reference> directive        |

**Finding unexpected files:**

```bash
# Find why node_modules files are included (excluding @types)
tsc --explainFiles 2>&1 | grep -B1 "node_modules" | grep -v "@types"

# Find what's importing a specific package
tsc --explainFiles 2>&1 | grep -B5 "problematic-package"

# Count files by source
tsc --explainFiles 2>&1 | grep -E "^(src/|node_modules/)" | \
  sed 's|/[^/]*$||' | sort | uniq -c | sort -rn | head -20
```

**Common problems and solutions:**

**Problem: Entire dependency tree compiled**

```bash
# Output shows:
node_modules/heavy-lib/src/internal/deep/file.ts
  Imported via './deep/file' from file 'node_modules/heavy-lib/src/internal/index.ts'
```

**Solution: Package ships TypeScript source, not just declarations**

```json
// Add to exclude
{
  "exclude": ["node_modules"]
}
// Or switch to a package that ships .d.ts files
```

**Problem: Test files in production build**

```bash
# Output shows:
src/components/Button.test.tsx
  Matched by include pattern 'src/**/*' in 'tsconfig.json'
```

**Solution: Narrow include or add exclude**

```json
{
  "include": ["src/**/*"],
  "exclude": ["src/**/*.test.ts", "src/**/*.test.tsx"]
}
```

**Problem: Unrelated package pulled in**

```bash
# Output shows unexpected chain:
node_modules/unrelated-pkg/index.d.ts
  Imported via 'unrelated-pkg' from file 'node_modules/some-lib/types.d.ts'
```

**Solution: Check if you need that dependency or find alternative**

```bash
# Find what uses unrelated-pkg
tsc --explainFiles 2>&1 | grep -B10 "unrelated-pkg"
```

**Diagnostic workflow:**

```bash
# Step 1: Count files by directory
tsc --explainFiles 2>&1 | grep -E "^[a-z]" | \
  cut -d'/' -f1-2 | sort | uniq -c | sort -rn

# Expected output:
#   1523 src/components
#    847 src/utils
#    234 node_modules/@types
#     45 node_modules/lodash-es
# Unexpected: large counts in node_modules (not @types)

# Step 2: Investigate unexpected entries
tsc --explainFiles 2>&1 | grep -B5 "node_modules/unexpected-pkg"

# Step 3: Fix the include/exclude or dependency
```

**Combining with listFiles:**

```bash
# explainFiles shows WHY, listFiles is just the list
# Use together for full picture

# Get just the file list
tsc --listFiles > files.txt

# Get explanations for specific files
for file in $(grep "node_modules" files.txt | head -10); do
  echo "=== $file ==="
  tsc --explainFiles 2>&1 | grep -A1 "^$file$"
done
```

**When NOT to use:**

- In tsconfig.json permanently (too verbose)
- In CI (use --listFiles for counts)
- When you just need timing (use --diagnostics)

**References:**

- [TypeScript explainFiles Option](https://www.typescriptlang.org/tsconfig/explainFiles.html)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
