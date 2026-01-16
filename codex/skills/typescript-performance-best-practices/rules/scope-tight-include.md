---
title: Keep include Narrow
impact: HIGH
impactDescription: 20-50% faster startup; prevents loading hundreds of unintended files
tags: scope, typescript, performance, include, glob, filesystem
---

## Keep include Narrow

The `include` array determines which files TypeScript loads into the program. Broad patterns like `**/*` scan your entire project directory, pulling in test files, build outputs, config files, and node_modules if not explicitly excluded. This inflates the program size and slows down every operation.

**Impact by scope difference:**

- Broad include (`**/*`): Loads 2-10x more files than needed
- Narrow include (`src`): **20-50% faster** startup, reduced memory, faster type-checking

**Why broad includes are slow:**

1. **Filesystem scanning**: TypeScript walks every directory matching the pattern
2. **File loading**: Every matched `.ts`/`.tsx` file gets parsed
3. **Type checking**: More files = more work, even if they're not imported
4. **Editor lag**: tsserver must load and watch all matched files

**Incorrect (broad include - loads everything):**

```json
{
  "include": ["**/*"]
}
```

This matches:

- `src/**/*.ts` (intended)
- `tests/**/*.ts` (probably not wanted in production build)
- `scripts/**/*.ts` (build scripts, not source)
- `dist/**/*.d.ts` (if not excluded, causes duplicate errors)
- `.next/**/*.ts` (framework cache files)
- Random config files with `.ts` extension

**Correct (narrow include):**

```json
{
  "include": ["src"]
}
```

TypeScript expands this to `src/**/*.ts`, `src/**/*.tsx`, etc. by default.

**More specific patterns when needed:**

```json
{
  // Only TypeScript files in src
  "include": ["src/**/*.ts", "src/**/*.tsx"],

  // Multiple source directories
  "include": ["src", "lib", "shared"],

  // App + specific config file
  "include": ["src", "next.config.ts"]
}
```

**When NOT to apply narrowly:**

- Monorepo root config that intentionally includes all packages (use project references instead)
- Tooling configs that need to see test files (separate tsconfig.test.json)
- Library packages where all `.ts` files in root are source

**How to diagnose scope bloat:**

```bash
# See exactly what files TypeScript loads
tsc --listFiles | wc -l
# If this number is >> your actual source files, scope is too broad

# See files and why they're included
tsc --explainFiles 2>&1 | head -100

# Check extended diagnostics for file count
tsc --extendedDiagnostics 2>&1 | grep "Files:"
# Compare to: find src -name "*.ts" | wc -l
```

**Common mistakes:**

- **Using `**/\*` without understanding the impact\*\*:

  ```json
  // BAD: Includes everything
  { "include": ["**/*"] }

  // GOOD: Explicit source directory
  { "include": ["src"] }
  ```

- **Forgetting that include is recursive by default**:

  ```json
  // These are equivalent:
  { "include": ["src"] }
  { "include": ["src/**/*"] }

  // This is NOT recursive:
  { "include": ["src/*"] }  // Only one level deep
  ```

- **Including test files in production config**:

  ```json
  // BAD: Tests in production build
  { "include": ["src", "tests"] }

  // GOOD: Separate configs
  // tsconfig.json
  { "include": ["src"] }
  // tsconfig.test.json
  { "extends": "./tsconfig.json", "include": ["src", "tests"] }
  ```

**Interaction with exclude:**

`exclude` removes files from the `include` set, but it's better to narrow `include` than rely on exclude:

```json
// OKAY but wasteful: Scan everything, then exclude
{
  "include": ["**/*"],
  "exclude": ["node_modules", "dist", "tests", ".next", "coverage", "scripts"]
}

// BETTER: Only scan what you need
{
  "include": ["src"]
}
```

The first still scans all directories to check against exclude patterns. The second never looks outside `src`.

**Real-world example (BOMvault):**

```json
// apps/web/tsconfig.json
{
  "compilerOptions": { /* ... */ },
  "include": ["src", "app", "components"],
  "exclude": ["node_modules"]
}

// packages/shared/tsconfig.json - very narrow for a library
{
  "compilerOptions": { "composite": true },
  "include": ["src"]
}
```

**Performance comparison:**

| Pattern           | Files Scanned | Files Loaded | Build Time |
| ----------------- | ------------- | ------------ | ---------- |
| `**/*`            | 10,000+       | 3,000        | 45s        |
| `src`             | 500           | 500          | 18s        |
| `["src/**/*.ts"]` | 500           | 500          | 18s        |

**References:**

- [TypeScript include Option](https://www.typescriptlang.org/tsconfig#include)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
