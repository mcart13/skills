---
title: Avoid Broad Glob Patterns
impact: HIGH
impactDescription: Each wildcard adds filesystem traversal cost; can cause seconds of startup delay
tags: scope, typescript, performance, glob, include, filesystem
---

## Avoid Broad Glob Patterns

Glob patterns with many wildcards (`**`) force TypeScript to traverse directory trees exhaustively. Each wildcard level multiplies the directories that must be scanned. In large repos, poorly designed patterns can add seconds to startup time before TypeScript even begins type-checking.

**Impact:**

- Targeted globs (`src/**/*.ts`): Scans one directory tree
- Broad globs (`**/*`, `**/src/**/*`): **Can scan thousands of directories**, adds 2-10s startup

**Why wildcards are expensive:**

```
# Pattern: **/*
# Must check every directory at every level

project/
├── .git/           # Scanned (thousands of objects)
├── .next/          # Scanned (build cache)
├── node_modules/   # Scanned (even if excluded later)
│   ├── react/
│   ├── typescript/
│   └── ... 500 more
├── coverage/       # Scanned
├── dist/           # Scanned
└── src/            # Finally, the actual source
```

The scanner visits ALL directories, even if exclude removes files later.

**Known TypeScript issue:**

There's a documented performance degradation when using many wildcard patterns in `include` or `exclude`. The compiler's glob matching can take several seconds even when no files match.

**Incorrect (broad glob - scans everything):**

```json
{
  "include": ["**/*.ts"]
}
```

```json
{
  "include": ["**/src/**/*.ts"]
}
```

```json
{
  // Multiple broad patterns compound the problem
  "include": ["**/*.ts", "**/*.tsx", "**/*.d.ts"]
}
```

**Correct (targeted glob):**

```json
{
  "include": ["src/**/*.ts"]
}
```

```json
{
  // Even better - let TypeScript expand file types automatically
  "include": ["src"]
}
```

```json
{
  // Multiple specific directories
  "include": ["src", "lib", "packages/shared/src"]
}
```

**When NOT to apply narrowly:**

- Monorepo configs that need to match patterns across many packages (use project references)
- Build tools that intentionally scan entire directories
- Migration tooling examining all TypeScript files

**How to diagnose glob performance:**

```bash
# Time just the program creation (before type-checking)
time tsc --listFiles > /dev/null
# If this takes >2-3 seconds, glob patterns are likely the cause

# Compare startup with different patterns
time tsc -p tsconfig-broad.json --listFiles > /dev/null   # **/*
time tsc -p tsconfig-narrow.json --listFiles > /dev/null  # src

# Count files being matched
tsc --listFiles | wc -l
# vs
find src -name "*.ts" | wc -l
# If tsc finds many more, your pattern is too broad
```

**Common mistakes:**

- **Leading `**` when you know the base directory\*\*:

  ```json
  // BAD: Searches from root
  { "include": ["**/components/**/*.tsx"] }

  // GOOD: Start from known location
  { "include": ["src/components/**/*.tsx"] }
  ```

- **Using globs when simple directories work**:

  ```json
  // UNNECESSARY: Explicit glob
  { "include": ["src/**/*"] }

  // SIMPLER: TypeScript expands this automatically
  { "include": ["src"] }
  ```

- **Complex exclude patterns**:

  ```json
  // SLOW: Complex exclusion with wildcards
  {
    "include": ["**/*"],
    "exclude": [
      "**/node_modules/**",
      "**/dist/**",
      "**/*.test.ts",
      "**/__tests__/**"
    ]
  }

  // FAST: Narrow include, simple exclude
  {
    "include": ["src"],
    "exclude": ["node_modules"]
  }
  ```

- **Wildcards in exclude (also expensive)**:

  ```json
  // Each pattern is evaluated against every file
  {
    "exclude": [
      "**/*.test.ts",      // Evaluated for every .ts file
      "**/*.spec.ts",      // Evaluated for every .ts file
      "**/__tests__/**"    // Evaluated for every directory
    ]
  }

  // Better: Put tests in one directory, exclude that
  {
    "exclude": ["tests", "__tests__"]
  }
  ```

**Pattern complexity guide:**

| Pattern          | Complexity | Directories Scanned          |
| ---------------- | ---------- | ---------------------------- |
| `src`            | Low        | 1 tree                       |
| `src/**/*.ts`    | Low        | 1 tree                       |
| `**/*.ts`        | High       | All directories              |
| `**/src/**/*.ts` | Very High  | All directories, recursively |
| `packages/*/src` | Medium     | Only packages/\* dirs        |

**Monorepo best practices:**

```json
// Instead of:
{
  "include": ["packages/**/src/**/*.ts"]  // Scans everything under packages
}

// Use explicit package paths:
{
  "include": [
    "packages/core/src",
    "packages/api/src",
    "packages/web/src"
  ]
}

// Or better yet, use project references:
{
  "files": [],
  "references": [
    { "path": "packages/core" },
    { "path": "packages/api" },
    { "path": "packages/web" }
  ]
}
```

**The `--jitless` trick:**

If you must use complex patterns and notice slowdowns, Node's JIT compilation can sometimes make glob matching slower:

```bash
# In some cases, disabling JIT helps
node --jitless ./node_modules/typescript/bin/tsc --listFiles
```

This is a known quirk, not a solution. Fix your patterns instead.

**References:**

- [TypeScript Issue #61103: Performance degrades with wildcards](https://github.com/microsoft/TypeScript/issues/61103)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
