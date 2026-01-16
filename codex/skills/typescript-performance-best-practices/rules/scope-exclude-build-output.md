---
title: Exclude Build Output
impact: HIGH
impactDescription: Prevents duplicate declarations, confusing errors, and 2x file loading
tags: scope, typescript, performance, exclude, dist, build, node_modules
---

## Exclude Build Output

TypeScript must not see its own output (`dist/`, `build/`) or dependencies (`node_modules/`) as source files. Including them causes duplicate identifier errors, loads the same code twice, and can create confusing type conflicts between source and compiled versions.

**Impact:**

- Without exclusions: **2x or more files loaded**, duplicate declaration errors, type conflicts
- With proper exclusions: Clean compilation, faster builds, predictable behavior

**What happens when you include build output:**

1. TypeScript sees both `src/utils.ts` and `dist/utils.d.ts`
2. Both define the same exports, causing "Duplicate identifier" errors
3. Memory usage doubles (loading the same types twice)
4. Build times increase from processing redundant files

**Incorrect (output included in scope):**

```json
{
  "compilerOptions": {
    "outDir": "dist"
  },
  "include": ["**/*"]
  // No exclude - dist/ gets included!
}
```

```bash
# Error you'll see:
# error TS2300: Duplicate identifier 'MyClass'.
# error TS2339: Property 'x' does not exist on type 'MyClass'.
#   (conflicts between src and dist versions)
```

**Also incorrect (explicitly including dist):**

```json
{
  "include": ["src", "dist"] // Never do this
}
```

**Correct (proper exclusions):**

```json
{
  "compilerOptions": {
    "outDir": "dist"
  },
  "include": ["src"],
  "exclude": ["dist", "build", "node_modules", "coverage", ".next", ".turbo"]
}
```

**Why narrow `include` is better than broad `exclude`:**

```json
// OKAY: Exclude list approach
{
  "include": ["**/*"],
  "exclude": ["dist", "build", "node_modules", "coverage", ".next", ".turbo", "out", ".cache"]
}

// BETTER: Narrow include makes exclude mostly unnecessary
{
  "include": ["src"],
  "exclude": ["node_modules"]  // Still needed as a safety
}
```

The first approach requires you to remember every possible output directory. The second never looks outside `src`.

**When NOT to apply (edge cases):**

- Intentionally loading external `.d.ts` files (use `types` or `typeRoots` instead)
- Build tools that need to process both source and output
- Migration scripts that compare source and output

**How to diagnose inclusion issues:**

```bash
# Check if output files are being loaded
tsc --listFiles | grep -E "(dist|build|node_modules)" | head -20

# If you see dist files listed, they're in your program!
# Example bad output:
# /project/dist/utils.d.ts
# /project/dist/index.d.ts

# Check for duplicate identifier errors
tsc 2>&1 | grep "Duplicate identifier"

# See why files are included
tsc --explainFiles 2>&1 | grep -A2 "dist/"
```

**Common mistakes:**

- **Forgetting `node_modules`**: TypeScript defaults to excluding it, but explicit is safer

  ```json
  // ALWAYS include this
  { "exclude": ["node_modules"] }
  ```

- **Framework-specific output directories**: Each framework has its own

  ```json
  {
    "exclude": [
      "node_modules",
      "dist", // Generic
      "build", // Create React App
      ".next", // Next.js
      ".nuxt", // Nuxt
      ".turbo", // Turborepo
      ".vercel", // Vercel
      "coverage", // Test coverage
      ".cache" // Various tools
    ]
  }
  ```

- **Relative path confusion**: Paths are relative to tsconfig location

  ```json
  // If tsconfig is in /project/packages/api/
  {
    "exclude": [
      "dist", // /project/packages/api/dist
      "../../dist" // /project/dist (probably not needed)
    ]
  }
  ```

- **Forgetting generated files**: Some tools generate `.ts` files

  ```json
  {
    "exclude": [
      "generated", // Code generators
      "*.generated.ts",
      "__generated__" // GraphQL codegen
    ]
  }
  ```

**Monorepo considerations:**

In monorepos, each package has its own `dist/` but might accidentally include sibling outputs:

```json
// packages/api/tsconfig.json
{
  "include": ["src"],
  "exclude": [
    "node_modules",
    "dist",
    "../*/dist" // Exclude sibling package outputs
  ]
}
```

Better: Use project references so TypeScript uses `.d.ts` boundaries properly.

**The nuclear option - explicit file list:**

For small packages where you want absolute control:

```json
{
  "files": ["src/index.ts", "src/utils.ts", "src/types.ts"]
}
```

No `include`/`exclude` needed - only these files are in the program.

**References:**

- [TypeScript exclude Option](https://www.typescriptlang.org/tsconfig#exclude)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
