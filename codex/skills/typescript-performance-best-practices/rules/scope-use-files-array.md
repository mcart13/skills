---
title: Use files for Small Libraries
impact: MEDIUM
impactDescription: Eliminates directory scanning; most predictable and fastest for <20 files
tags: scope, typescript, performance, files, include, small-packages
---

## Use files for Small Libraries

For small leaf packages with few source files, the `files` array provides the most predictable and fastest compilation. TypeScript loads exactly what you list - no glob expansion, no directory scanning, no surprises.

**Impact:**

- `include`: Scans directories, expands globs, checks against exclude
- `files`: **Zero directory scanning**, loads exactly what's listed, fastest startup

**When `files` shines:**

- Libraries with <20 source files
- Packages with a clear, stable structure
- Entry points that rarely add new files
- Maximum build reproducibility requirements

**Incorrect (directory scanning for small package):**

```json
// packages/shared-types/tsconfig.json
{
  "compilerOptions": { "composite": true },
  "include": ["src"]
  // TypeScript scans src/, expands *.ts, checks exclude...
  // For 3 files, this is overkill
}
```

**Correct (explicit file list):**

```json
// packages/shared-types/tsconfig.json
{
  "compilerOptions": { "composite": true },
  "files": ["src/index.ts", "src/types.ts", "src/utils.ts"]
}
```

**Practical threshold:**

| Package Size | Recommendation                                          |
| ------------ | ------------------------------------------------------- |
| 1-10 files   | Use `files`                                             |
| 10-30 files  | Either works; `files` if structure is stable            |
| 30+ files    | Use `include` - maintaining the list becomes burdensome |

**When NOT to apply:**

- Packages where files are frequently added/removed
- Generated code that varies
- Large packages where maintaining the list is tedious
- Teams that forget to update the list when adding files

**How to diagnose if `files` would help:**

```bash
# Count files in a package
find packages/shared-types/src -name "*.ts" | wc -l

# If <15 and stable, consider files array

# Check current startup cost
time tsc -p packages/shared-types --listFiles > /dev/null
# Compare with a files-based config
```

**Common mistakes:**

- **Forgetting to add new files**: The most common issue with `files`

  ```bash
  # New file added but not in tsconfig.json
  # Error: Module '"./newFile"' cannot be found.

  # Solution: Add it to files array
  # Better solution: Use include for frequently-changing packages
  ```

- **Listing .d.ts files that are generated**:

  ```json
  // BAD: These are outputs, not sources
  {
    "files": [
      "src/index.ts",
      "dist/index.d.ts"  // Don't include generated files!
    ]
  }

  // GOOD: Only source files
  {
    "files": ["src/index.ts"]
  }
  ```

- **Mixing `files` and `include`**:

  ```json
  // Both can coexist, but it's confusing
  {
    "files": ["src/entry.ts"],
    "include": ["src/lib"]
  }
  // TypeScript loads files from both
  // Usually better to pick one approach
  ```

- **Forgetting that `files` doesn't expand**:

  ```json
  // BAD: This doesn't work
  {
    "files": ["src/*.ts"]  // Not a glob pattern!
  }

  // GOOD: Explicit paths
  {
    "files": ["src/index.ts", "src/types.ts"]
  }
  ```

**Real-world example (small utility package):**

```json
// packages/result-type/tsconfig.json
{
  "compilerOptions": {
    "composite": true,
    "declaration": true,
    "outDir": "dist",
    "rootDir": "src"
  },
  "files": ["src/index.ts", "src/result.ts", "src/option.ts"]
}
```

Benefits:

- Zero startup overhead
- Guaranteed reproducible builds
- Clear documentation of package contents

**Automation for file lists:**

If you want `files` determinism but don't want manual maintenance:

```bash
# Generate files array from directory
find src -name "*.ts" -type f | jq -R -s 'split("\n") | map(select(length > 0))'
```

```javascript
// Script to update tsconfig.json
const fs = require("fs");
const glob = require("fast-glob");

const files = glob.sync("src/**/*.ts");
const tsconfig = require("./tsconfig.json");
tsconfig.files = files;
fs.writeFileSync("./tsconfig.json", JSON.stringify(tsconfig, null, 2));
```

**Hybrid approach - entry point optimization:**

For larger packages, explicitly listing entry points ensures they're always included:

```json
{
  "files": [
    "src/index.ts" // Main entry guaranteed
  ],
  "include": [
    "src/lib" // Internal modules via include
  ]
}
```

**Interaction with project references:**

`files` works well with composite projects. The explicit list makes the package boundary clear:

```json
// packages/core/tsconfig.json
{
  "compilerOptions": {
    "composite": true
  },
  "files": [
    "src/index.ts",
    "src/types.ts"
  ]
}

// packages/api/tsconfig.json
{
  "compilerOptions": {
    "composite": true
  },
  "references": [
    { "path": "../core" }  // Depends on core
  ],
  "include": ["src"]       // api has many files, use include
}
```

**References:**

- [TypeScript files Option](https://www.typescriptlang.org/tsconfig#files)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
