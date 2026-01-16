---
title: Assume Direct-Dependency Changes
impact: HIGH
impactDescription: 30-50% faster watch builds in very large repos; trade-off with correctness
tags: build, typescript, performance, watch, incremental, assumeChangesOnlyAffectDirectDependencies
---

## Assume Direct-Dependency Changes

The `assumeChangesOnlyAffectDirectDependencies` flag is an aggressive optimization for very large codebases. It tells TypeScript to only re-check files that directly import a changed file, rather than all transitive dependents. This can dramatically speed up watch mode but may miss some errors.

**Impact:**

- Very large monorepos (50+ packages): **30-50% faster** watch rebuilds
- Medium projects: Marginal benefit, not worth the trade-off
- Small projects: No benefit

**The trade-off:**

When file A changes:

- **Default behavior**: Re-check A, all files importing A, all files importing those files, etc. (transitive closure)
- **With this flag**: Re-check A and only files that directly import A (immediate dependents only)

**Why the default is slow:**

In large codebases, a change to a core utility might trigger re-checking hundreds of files through the transitive dependency chain. Most of these re-checks find no errors, but TypeScript does them for correctness.

**Incorrect (full transitive rebuilds):**

```json
{
  "compilerOptions": {
    "incremental": true
    // A change in shared/utils.ts triggers re-checking
    // every file in the entire dependency chain
  }
}
```

```
shared/utils.ts changes →
  api/service.ts (imports utils) →
    api/routes.ts (imports service) →
      api/handlers/*.ts (import routes) →
        ...hundreds more files re-checked
```

**Correct (direct dependencies only):**

```json
{
  "compilerOptions": {
    "incremental": true,
    "assumeChangesOnlyAffectDirectDependencies": true
  }
}
```

```
shared/utils.ts changes →
  api/service.ts (imports utils) ← Only this gets re-checked
  web/components.ts (imports utils) ← And this
  // Files importing service.ts are NOT re-checked
```

**When NOT to apply:**

- **Most projects**: The default transitive checking catches real errors
- **CI builds**: You want full correctness checking
- **Before releases**: Run a full build without this flag
- **When you keep seeing missed type errors**: This flag might be hiding them

**When it IS appropriate:**

- Extremely large monorepos where watch mode is painfully slow
- Local development where you'll catch transitive errors in CI anyway
- Projects with deep dependency chains but localized changes

**How to diagnose if you need this:**

```bash
# Time how long watch mode takes to re-check after a small change
# If it's >10 seconds for a one-line change, this flag might help

# Check how many files get re-checked
tsc -b --extendedDiagnostics 2>&1 | grep "Files:"
# If this number is huge even for small changes, consider this flag

# Compare watch build times with and without
time tsc -b  # baseline
# Make a small change
time tsc -b  # with default
time tsc -b --assumeChangesOnlyAffectDirectDependencies  # with flag
```

**Common mistakes:**

- **Using it everywhere**: It's an escape hatch, not a best practice
- **Not having CI catch missed errors**: Always run full type-checking in CI
- **Using it with `--noEmit`**: The flag is mainly for watch/incremental builds

**Better alternatives to consider first:**

1. **Project references**: Split code into smaller, cached projects
2. **Stricter module boundaries**: Reduce dependency chain depth
3. **TypeScript 7 native compiler**: 10x faster, making this flag unnecessary

**Development vs CI configuration:**

```json
// tsconfig.json - base config
{
  "compilerOptions": {
    "incremental": true
  }
}

// tsconfig.dev.json - extends base, for local development
{
  "extends": "./tsconfig.json",
  "compilerOptions": {
    "assumeChangesOnlyAffectDirectDependencies": true
  }
}
```

```json
// package.json
{
  "scripts": {
    "dev": "tsc -b -w -p tsconfig.dev.json", // Fast, may miss errors
    "typecheck": "tsc -b", // Full check for CI
    "typecheck:ci": "tsc -b --force" // Guaranteed full check
  }
}
```

**Interaction with project references:**

This flag works with project references but doesn't change the project-level dependency graph. Projects still build in dependency order; the flag only affects file-level checking within a project.

```json
// Root tsconfig with references
{
  "references": [
    { "path": "packages/core" },
    { "path": "packages/api" }
  ]
}

// packages/api/tsconfig.json
{
  "compilerOptions": {
    "composite": true,
    "assumeChangesOnlyAffectDirectDependencies": true
  },
  "references": [
    { "path": "../core" }
  ]
}
```

If `packages/core` changes, `packages/api` will still be rebuilt entirely (project-level). But within `packages/api`, only direct importers of the changed core files are re-checked.

**References:**

- [TypeScript assumeChangesOnlyAffectDirectDependencies Option](https://www.typescriptlang.org/tsconfig/assumeChangesOnlyAffectDirectDependencies.html)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
