---
title: Disable Solution Searching
impact: MEDIUM-HIGH
impactDescription: Prevents upward tsconfig search; eliminates unexpected project loading in nested workspaces
tags: tsserver, typescript, performance, disableSolutionSearching, editor, composite
---

## Disable Solution Searching

By default, when you open a TypeScript file, the editor searches upward for solution-style tsconfig files to understand the full project context. The `disableSolutionSearching` option disables this behavior, improving responsiveness in deeply nested or complex monorepo structures.

**Impact:**

- Without flag: Editor searches up directory tree for solution configs
- With flag: Editor uses only the immediate project's tsconfig
- Responsiveness: Faster file open and navigation in nested structures
- Predictability: Each project loads independently

**Why disableSolutionSearching matters:**

1. **Faster file opening**: No upward search for solution files
2. **Predictable loading**: Only specified project loads
3. **Nested monorepo friendly**: Avoids loading parent solutions accidentally
4. **Isolation**: Projects don't inherit unexpected behavior

**Incorrect (solution searching on):**

```
monorepo/
├── tsconfig.json (solution config with all references)
├── packages/
│   ├── core/
│   │   └── tsconfig.json
│   └── ui/
│       ├── tsconfig.json
│       └── src/
│           └── components/
│               └── Button.tsx  <- Opening this triggers search
```

Opening `Button.tsx` searches up and may load the entire monorepo solution.

**Correct (solution searching off):**

```json
// packages/ui/tsconfig.json
{
  "compilerOptions": {
    "disableSolutionSearching": true,
    "composite": true
  }
}
```

Opening `Button.tsx` loads only the `ui` package.

**When NOT to apply:**

- Single-project repositories (no benefit)
- When you want automatic solution detection
- If your workflow depends on parent config inheritance
- Small monorepos where full loading is acceptable

**Understanding solution searching:**

```
Directory search order when opening packages/ui/src/Button.tsx:

1. packages/ui/src/tsconfig.json
2. packages/ui/tsconfig.json       <- Found, but continues searching
3. packages/tsconfig.json          <- If exists, may trigger solution load
4. tsconfig.json (root)            <- Solution config loads all references
```

With `disableSolutionSearching: true`, the search stops at step 2.

**Common mistakes:**

- **Applying to non-composite projects**:

  ```json
  // Has no effect without composite/references
  {
    "compilerOptions": {
      "disableSolutionSearching": true
      // Missing composite: true
    }
  }
  ```

- **Forgetting in nested packages**:

  ```json
  // packages/ui/tsconfig.json - Has flag
  { "compilerOptions": { "disableSolutionSearching": true } }

  // packages/ui/components/tsconfig.json - Missing flag!
  { "compilerOptions": {} }
  // ^^ Opening files here still triggers upward search
  ```

- **Using without understanding the tradeoff**:

  ```typescript
  // With disableSolutionSearching, cross-package features
  // require explicit project loading
  // "Go to Definition" may not work for dependencies until built
  ```

**Best practice configuration:**

```json
// packages/core/tsconfig.json
{
  "compilerOptions": {
    "composite": true,
    "disableSolutionSearching": true,
    "declaration": true,
    "declarationMap": true
  },
  "include": ["src"]
}

// packages/ui/tsconfig.json
{
  "compilerOptions": {
    "composite": true,
    "disableSolutionSearching": true,
    "declaration": true,
    "declarationMap": true
  },
  "references": [{ "path": "../core" }],
  "include": ["src"]
}
```

**How solution searching works:**

```
Without disableSolutionSearching:

User opens: packages/app/src/index.ts
  ↓
Editor finds: packages/app/tsconfig.json
  ↓
Editor searches up for solution files
  ↓
Finds: tsconfig.json (root) with references
  ↓
Loads: ALL referenced projects (core, ui, shared, ...)
  ↓
Result: High memory, slow startup

With disableSolutionSearching:

User opens: packages/app/src/index.ts
  ↓
Editor finds: packages/app/tsconfig.json
  ↓
Search stops (disableSolutionSearching: true)
  ↓
Loads: Only packages/app project
  ↓
Result: Low memory, fast startup
```

**How to diagnose solution searching issues:**

```bash
# Check which configs are being loaded
# In VS Code: "TypeScript: Open TS Server Log"
# Look for "Loading config from" entries

# Alternative: Use trace to see config loading
tsc --traceResolution 2>&1 | grep "Loading"

# Check if solution config exists that might be found
find . -name "tsconfig.json" -path "*/node_modules" -prune -o -print
```

**Combining with other flags:**

```json
{
  "compilerOptions": {
    "composite": true,
    "disableSolutionSearching": true,
    "disableReferencedProjectLoad": true,
    "disableSourceOfProjectReferenceRedirect": true
  }
}
```

All three flags together provide maximum isolation and performance.

**Monorepo structure recommendations:**

```
monorepo/
├── tsconfig.json              # Solution config (references all packages)
├── tsconfig.base.json         # Shared settings (extended by packages)
├── packages/
│   ├── core/
│   │   └── tsconfig.json      # Has disableSolutionSearching
│   ├── ui/
│   │   └── tsconfig.json      # Has disableSolutionSearching
│   └── app/
│       └── tsconfig.json      # Has disableSolutionSearching
```

**References:**

- [TypeScript disableSolutionSearching Option](https://www.typescriptlang.org/tsconfig/disableSolutionSearching.html)
- [Project References Documentation](https://www.typescriptlang.org/docs/handbook/project-references.html)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
