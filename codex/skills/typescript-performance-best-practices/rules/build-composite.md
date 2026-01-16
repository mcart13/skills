---
title: Mark Referenced Projects as Composite
impact: CRITICAL
impactDescription: Required for project references to work; enables .d.ts caching
tags: build, typescript, performance, composite, project-references
---

## Mark Referenced Projects as Composite

The `composite` flag is mandatory for any project that will be referenced by another. It tells TypeScript to generate outputs in a predictable location that other projects can depend on, enabling the entire incremental build system.

**Impact:**

- Without `composite`: Project references don't work at all
- With `composite`: Enables `.d.ts` caching, incremental builds, and proper dependency tracking
- Build time difference: From rebuilding everything (minutes) to rebuilding only changed packages (seconds)

**What `composite: true` actually does:**

1. Forces `declaration: true` (generates `.d.ts` files for consumers)
2. Forces `declarationMap: true` if `sourceMap` is enabled (for "Go to Definition")
3. Requires `rootDir` to have a sensible default (usually the directory containing tsconfig)
4. Requires that all source files are matched by `include` or `files` (no implicit file discovery)
5. Stores build state in `.tsbuildinfo` for incremental rebuilds

**Incorrect (composite disabled - references won't work):**

```json
// packages/shared/tsconfig.json
{
  "compilerOptions": {
    "outDir": "dist",
    "composite": false // or omitted entirely
  }
}
```

This makes it impossible for dependent projects to properly track changes. TypeScript must re-check everything.

**Correct (composite enabled):**

```json
// packages/shared/tsconfig.json
{
  "compilerOptions": {
    "composite": true,
    "outDir": "dist",
    "rootDir": "src",
    "declaration": true,
    "declarationMap": true
  },
  "include": ["src"]
}
```

**When NOT to apply:**

- Root solution-style tsconfig files (the one with only `references`, no source files)
- Test configurations that aren't referenced by production code
- Build tool entry points that bundle everything anyway
- Projects you never want other packages to depend on

**How to diagnose issues:**

```bash
# Error you'll see without composite:
# error TS6306: Referenced project 'packages/shared' must have setting "composite": true.

# Verify composite is working
tsc -b --verbose 2>&1 | grep "Project"
# Should show: "Project 'packages/shared' is out of date..."
# or: "Project 'packages/shared' is up to date..."

# Check that .d.ts files are generated
ls packages/shared/dist/*.d.ts
```

**Common mistakes:**

- **Forgetting to add `include` or `files`**: Composite requires explicit file specification

  ```json
  // Error: "'include' or 'files' must be specified"
  {
    "compilerOptions": { "composite": true }
  }
  ```

- **Mismatched `rootDir` and output structure**: Can cause confusing import paths

  ```json
  // BAD: rootDir doesn't match include
  {
    "compilerOptions": {
      "composite": true,
      "rootDir": ".",      // Includes too much
      "outDir": "dist"
    },
    "include": ["src"]     // Only src, but rootDir is .
  }

  // GOOD: rootDir matches actual source location
  {
    "compilerOptions": {
      "composite": true,
      "rootDir": "src",
      "outDir": "dist"
    },
    "include": ["src"]
  }
  ```

- **Missing `declaration: true`**: Often inferred, but explicit is clearer

- **Circular dependencies**: If A needs B and B needs A, neither can be composite properly. Extract shared code.

**Interaction with other tools:**

- **Bundlers (esbuild, Vite, etc.)**: Still useful! They use `.d.ts` for type checking even if they emit their own JS
- **Jest/Vitest**: Test configs typically don't need composite unless tests are in a separate referenced project
- **ESLint**: Works fine with composite projects; use the project reference-aware parser config

**Real-world example:**

```json
// packages/shared/tsconfig.json - leaf package
{
  "compilerOptions": {
    "composite": true,
    "declaration": true,
    "declarationMap": true,
    "outDir": "dist",
    "rootDir": "src"
  },
  "include": ["src/**/*"]
}

// packages/api/tsconfig.json - depends on shared
{
  "compilerOptions": {
    "composite": true,
    "declaration": true,
    "outDir": "dist",
    "rootDir": "src"
  },
  "references": [
    { "path": "../shared" }
  ],
  "include": ["src/**/*"]
}

// tsconfig.json - root solution file (NOT composite)
{
  "files": [],
  "references": [
    { "path": "packages/shared" },
    { "path": "packages/api" }
  ]
}
```

**References:**

- [TypeScript Composite Projects](https://www.typescriptlang.org/docs/handbook/project-references.html#composite)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
