---
title: Use Project References
impact: CRITICAL
impactDescription: 50-80% faster rebuilds in monorepos, 10x with native compiler
tags: build, typescript, performance, monorepo, project-references
---

## Use Project References

Project references are TypeScript's most powerful tool for scaling large codebases. They create boundaries that allow incremental compilation, enabling TypeScript to skip unchanged subprojects entirely and reuse cached `.d.ts` outputs across the dependency graph.

**Impact by project size:**

- Small projects (<50 files): Negligible benefit, adds complexity
- Medium projects (50-500 files): 20-40% faster rebuilds
- Large monorepos (500+ files): **50-80% faster rebuilds**, 2-4x faster editor startup
- Very large codebases (1M+ LOC): **10x faster** with upcoming TypeScript 7 native compiler

**Why a single giant project is slow:**

Without project references, TypeScript must:

1. Parse and type-check ALL files on every build, even unchanged ones
2. Hold the entire program in memory (can exceed Node's 4GB heap limit)
3. Cannot parallelize work across packages
4. Editor becomes sluggish as it loads everything at once

**Incorrect (single giant project):**

```json
// tsconfig.json - loads EVERYTHING
{
  "compilerOptions": {
    "outDir": "dist"
  },
  "include": ["packages/**/src"]
}
```

This forces TypeScript to re-check 100% of code on every build, even if you only changed one file.

**Correct (referenced projects):**

```json
// tsconfig.json (root solution file)
{
  "files": [],
  "references": [
    { "path": "packages/core" },
    { "path": "packages/shared" },
    { "path": "packages/api" },
    { "path": "packages/web" }
  ]
}

// packages/core/tsconfig.json
{
  "compilerOptions": {
    "composite": true,
    "outDir": "dist",
    "declaration": true
  },
  "include": ["src"]
}

// packages/api/tsconfig.json
{
  "compilerOptions": {
    "composite": true,
    "outDir": "dist"
  },
  "references": [
    { "path": "../core" },
    { "path": "../shared" }
  ],
  "include": ["src"]
}
```

Now TypeScript only rebuilds packages that actually changed.

**When NOT to apply:**

- Single-package projects under 50 files (overhead not worth it)
- Rapid prototyping where structure is fluid
- Projects where all code changes together anyway (no independent packages)
- When you lack clear package boundaries in your architecture

**How to diagnose if you need this:**

```bash
# Check total file count and build time
tsc --extendedDiagnostics 2>&1 | grep -E "Files:|Check time"

# If you see:
#   Files: 2000+
#   Check time: 30s+
# Project references will help significantly

# Check memory usage
tsc --extendedDiagnostics 2>&1 | grep "Memory used"
# If approaching 3-4GB, you need to split
```

**Common mistakes:**

- **Circular references**: Package A references B which references A. Fix: Extract shared code to a third package
- **Missing `composite: true`**: Referenced projects MUST have composite enabled
- **Forgetting `declaration: true`**: Required for dependent projects to use `.d.ts` boundaries
- **Not using `tsc -b`**: Regular `tsc` ignores the reference graph

**Real-world example (BOMvault monorepo):**

```
packages/
  shared/          # 50 files - base types, utilities
  sdk/             # 100 files - depends on shared
  api-gateway/     # 200 files - depends on shared, sdk
  web/             # 300 files - depends on shared, sdk
```

Without references: Full build = 45s, editor startup = 12s
With references: Incremental build = 3-8s (only changed packages), editor startup = 4s

**Migration strategy:**

1. Start with leaf packages (no internal dependencies)
2. Add `composite: true` and `declaration: true` to each
3. Work up the dependency tree
4. Create root `tsconfig.json` with just `references`
5. Switch build scripts to `tsc -b`

**References:**

- [TypeScript Project References](https://www.typescriptlang.org/docs/handbook/project-references.html)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
- [Managing TypeScript Packages in Monorepos](https://nx.dev/blog/managing-ts-packages-in-monorepos)
