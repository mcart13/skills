---
title: Disable Referenced Project Load
impact: MEDIUM-HIGH
impactDescription: Prevents eager loading of all referenced projects; reduces memory by 500MB-2GB in large monorepos
tags: tsserver, typescript, performance, disableReferencedProjectLoad, editor, memory
---

## Disable Referenced Project Load

In multi-project TypeScript programs, the editor loads all referenced projects into memory by default to provide accurate cross-project features like "Find All References." The `disableReferencedProjectLoad` option enables on-demand loading instead, dramatically reducing initial memory usage in large monorepos.

**Impact:**

- Without flag: All referenced projects loaded at startup (can exceed 3GB)
- With flag: Projects loaded only when needed
- Memory savings: 500MB-2GB in monorepos with 10+ packages
- Editor startup: Faster by seconds in large workspaces

**Why disableReferencedProjectLoad matters:**

1. **Memory efficiency**: Editor doesn't hold entire codebase in memory
2. **Faster startup**: Only current project loads initially
3. **Better for CI/constrained environments**: Lower memory ceiling
4. **Scales with monorepo size**: Impact grows with project count

**Incorrect (eager loading):**

```json
// tsconfig.json - All referenced projects load immediately
{
  "compilerOptions": {},
  "references": [
    { "path": "./packages/core" },
    { "path": "./packages/ui" },
    { "path": "./packages/api" },
    { "path": "./packages/shared" }
  ]
}
```

All 4 referenced projects load into memory when you open any file.

**Correct (on-demand loading):**

```json
// tsconfig.json
{
  "compilerOptions": {
    "disableReferencedProjectLoad": true
  },
  "references": [
    { "path": "./packages/core" },
    { "path": "./packages/ui" },
    { "path": "./packages/api" },
    { "path": "./packages/shared" }
  ]
}
```

Only the current project and immediately-needed references load.

**When NOT to apply:**

- Small monorepos (under 5 packages) where memory isn't an issue
- When you frequently use "Find All References" across all packages
- If you have ample memory and prefer complete cross-project navigation
- During code review where you need full workspace visibility

**What changes with this flag:**

| Feature                 | Without Flag      | With Flag        |
| ----------------------- | ----------------- | ---------------- |
| Find All References     | Complete, instant | May need to wait |
| Go to Definition        | Works             | Works            |
| Rename across projects  | Complete          | May miss some    |
| Auto-import suggestions | All packages      | Currently open   |
| Initial memory          | High              | Low              |
| Startup time            | Slower            | Faster           |

**Common mistakes:**

- **Expecting complete "Find All References"**:

  ```typescript
  // In packages/shared/types.ts
  export interface User {}

  // With disableReferencedProjectLoad, "Find All References" on User
  // may not show usages in packages/ui until that package is loaded
  ```

- **Forgetting it affects rename**:

  ```typescript
  // Rename of shared types may miss references in unloaded projects
  // Run full build after renames: tsc --build --force
  ```

- **Using with small projects**:

  ```json
  // Overkill for 2-3 packages
  // The memory savings don't justify the navigation tradeoffs
  ```

**When to use each pattern:**

```json
// Large monorepo (10+ packages): Enable
{
  "compilerOptions": {
    "disableReferencedProjectLoad": true
  }
}

// Small monorepo (under 5 packages): Leave default
{
  "compilerOptions": {
    // No need for disableReferencedProjectLoad
  }
}

// CI environment with memory limits: Enable
{
  "compilerOptions": {
    "disableReferencedProjectLoad": true
  }
}
```

**How to diagnose memory usage:**

```bash
# Check VS Code's TypeScript server memory
# Open VS Code, run command: "TypeScript: Open TS Server Log"
# Look for memory statistics

# Alternative: Check Node process memory
ps aux | grep tsserver | awk '{print $4 "% " $11}'

# Monitor memory over time
watch -n 5 'ps aux | grep tsserver | awk "{print \$6/1024 \" MB\"}"'

# VS Code setting to limit memory
# settings.json: "typescript.tsserver.maxTsServerMemory": 4096
```

**Combining with other tsserver optimizations:**

```json
{
  "compilerOptions": {
    "disableReferencedProjectLoad": true,
    "disableSolutionSearching": true,
    "disableSourceOfProjectReferenceRedirect": true
  }
}
```

This combination provides maximum memory efficiency for large monorepos.

**Project size guidelines:**

| Monorepo Size | Packages | Recommendation                      |
| ------------- | -------- | ----------------------------------- |
| Small         | 1-5      | Default (don't set)                 |
| Medium        | 6-15     | Consider if memory constrained      |
| Large         | 16-50    | Recommended                         |
| Very Large    | 50+      | Required for reasonable performance |

**References:**

- [TypeScript disableReferencedProjectLoad Option](https://www.typescriptlang.org/tsconfig/disableReferencedProjectLoad.html)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
- [VS Code TypeScript Memory Settings](https://code.visualstudio.com/docs/typescript/typescript-compiling#_using-newer-typescript-versions)
