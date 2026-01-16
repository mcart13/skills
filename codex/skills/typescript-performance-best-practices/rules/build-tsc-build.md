---
title: Use Build Mode (tsc -b)
impact: CRITICAL
impactDescription: Respects project references; only rebuilds changed projects
tags: build, typescript, performance, tsc, build-mode, project-references
---

## Use Build Mode (tsc -b)

Build mode (`tsc -b` or `tsc --build`) is how TypeScript understands your project reference graph. Without it, TypeScript ignores references entirely and treats each tsconfig as independent, losing all incremental and dependency-tracking benefits.

**Impact:**

- Without `-b`: TypeScript compiles one project, ignoring references
- With `-b`: **Only rebuilds out-of-date projects**, respects dependency order, 2-10x faster in monorepos

**What `tsc -b` does differently:**

1. Reads the `references` array in tsconfig.json
2. Builds projects in dependency order (dependencies first)
3. Skips up-to-date projects entirely (checks `.tsbuildinfo`)
4. Fails fast if a dependency has errors

**Incorrect (ignores project references):**

```bash
# Plain tsc ignores the references array completely
tsc -p tsconfig.json

# This compiles ONLY the files in this tsconfig
# Dependencies are not rebuilt, even if out of date
```

```json
// Even with references defined, plain tsc ignores them
{
  "references": [
    { "path": "packages/core" }, // Ignored by tsc -p
    { "path": "packages/shared" } // Ignored by tsc -p
  ]
}
```

**Correct (build mode):**

```bash
# Build all projects in dependency order
tsc -b

# Build specific project and its dependencies
tsc -b packages/api

# Force rebuild everything (ignore .tsbuildinfo)
tsc -b -f

# Clean all outputs
tsc -b --clean

# Watch mode for project references
tsc -b --watch

# Verbose output showing what's being built
tsc -b -v
```

**Build mode options:**

| Flag            | Purpose                   |
| --------------- | ------------------------- |
| `-b, --build`   | Enable build mode         |
| `-f, --force`   | Rebuild all, ignore cache |
| `-v, --verbose` | Show what's being built   |
| `-d, --dry`     | Show what would be built  |
| `--clean`       | Delete all outputs        |
| `-w, --watch`   | Watch mode for references |

**When NOT to apply:**

- Single-project repos without `references` (no benefit)
- When using a bundler that handles its own compilation (esbuild, swc)
- Test configs that don't participate in the build graph

**How to diagnose issues:**

```bash
# See what tsc -b would do without doing it
tsc -b -d -v

# Output shows dependency order:
# Project 'packages/shared' is out of date...
# Project 'packages/core' is out of date...
# Project 'packages/api' is up to date

# Check if incremental is working
tsc -b -v
# Should show "Project 'X' is up to date" for unchanged projects

# If everything rebuilds every time, check:
# 1. composite: true is set in all referenced projects
# 2. .tsbuildinfo files exist and aren't being deleted
# 3. No files outside include/files are changing
```

**Common mistakes:**

- **Using `tsc -p` with project references**: This compiles only that one project

  ```bash
  # WRONG: Ignores references
  tsc -p packages/api/tsconfig.json

  # RIGHT: Builds api and its dependencies
  tsc -b packages/api
  ```

- **Forgetting -b in npm scripts**:

  ```json
  // package.json
  {
    "scripts": {
      "build": "tsc", // WRONG: ignores references
      "build": "tsc -b" // RIGHT: respects references
    }
  }
  ```

- **Not using --clean before major changes**: Stale `.tsbuildinfo` can cause issues

  ```bash
  # When things are weird, clean and rebuild
  tsc -b --clean && tsc -b
  ```

- **Missing dependency in references**: If A imports from B but doesn't list B in references, builds may fail or use stale types

**Interaction with bundlers:**

Most modern bundlers (esbuild, Vite, Parcel) don't use `tsc` for compilation. Use `tsc -b` for type-checking only:

```json
// package.json
{
  "scripts": {
    "typecheck": "tsc -b --noEmit", // Type check with references
    "build": "vite build" // Bundler handles JS emit
  }
}
```

Note: `--noEmit` with `-b` requires TypeScript 5.0+.

**Parallelization:**

TypeScript itself doesn't parallelize project compilation, but build orchestrators can:

```bash
# Using Nx
nx run-many -t build --parallel

# Using Turborepo
turbo run build

# Using Rush
rush build

# Using Lage
lage build
```

These tools run independent projects in parallel while respecting the dependency graph.

**Real-world package.json:**

```json
{
  "scripts": {
    "build": "tsc -b",
    "build:force": "tsc -b -f",
    "build:watch": "tsc -b -w",
    "build:clean": "tsc -b --clean",
    "typecheck": "tsc -b --noEmit"
  }
}
```

**References:**

- [TypeScript Build Mode](https://www.typescriptlang.org/docs/handbook/project-references.html#build-mode-for-typescript)
- [TypeScript Project References](https://www.typescriptlang.org/docs/handbook/project-references.html)
