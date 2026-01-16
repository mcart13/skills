---
title: Restrict typeRoots
impact: MEDIUM-HIGH
impactDescription: Prevents scanning unused directories; focuses type loading on known locations
tags: types, typescript, performance, typeRoots, declaration-files
---

## Restrict typeRoots

The `typeRoots` option controls where TypeScript looks for type declaration packages. By default, it searches all `node_modules/@types` directories up the folder tree. Restricting typeRoots reduces filesystem scanning and prevents accidentally loading types from parent directories.

**Impact:**

- Default behavior: Searches `node_modules/@types` in current and all parent directories
- Restricted typeRoots: Only searches specified directories
- Monorepo benefit: Prevents loading types from root node_modules when not needed

**Why restricting typeRoots matters:**

1. **Reduced I/O**: Fewer directories to scan for type packages
2. **Predictable types**: You know exactly where types come from
3. **Monorepo isolation**: Packages don't inherit root-level types
4. **Custom types support**: Easy to add local type definitions

**Incorrect (default typeRoots):**

```json
{
  "compilerOptions": {}
}
```

TypeScript will search:

- `./node_modules/@types`
- `../node_modules/@types`
- `../../node_modules/@types`
- ... all the way up to filesystem root

**Correct (restricted typeRoots):**

```json
{
  "compilerOptions": {
    "typeRoots": ["./types", "./node_modules/@types"]
  }
}
```

Now TypeScript only checks:

- `./types` (your custom type declarations)
- `./node_modules/@types` (DefinitelyTyped packages)

**When NOT to apply:**

- Single-package repositories with simple structure
- When you genuinely need types from parent node_modules
- Projects without custom type declarations
- When using pnpm/yarn workspaces with proper hoisting

**Common directory structure:**

```
project/
├── node_modules/
│   └── @types/          # DefinitelyTyped packages
├── types/
│   ├── global.d.ts      # Custom global declarations
│   ├── environment.d.ts # Environment variable types
│   └── custom-lib/      # Custom package types
│       └── index.d.ts
├── src/
└── tsconfig.json
```

**Custom types directory structure:**

```typescript
// types/global.d.ts
declare global {
  interface Window {
    config: AppConfig;
  }
}
export {}; // Make it a module

// types/environment.d.ts
declare namespace NodeJS {
  interface ProcessEnv {
    DATABASE_URL: string;
    API_KEY: string;
  }
}

// types/custom-lib/index.d.ts
declare module "untyped-lib" {
  export function doThing(): void;
}
```

**Common mistakes:**

- **Forgetting node_modules/@types**:

  ```json
  // BAD: No DefinitelyTyped packages will be found
  {
    "typeRoots": ["./types"]
  }

  // GOOD: Include both custom and DefinitelyTyped
  {
    "typeRoots": ["./types", "./node_modules/@types"]
  }
  ```

- **Using absolute paths**:

  ```json
  // BAD: Breaks on other machines
  {
    "typeRoots": ["/Users/dev/project/types"]
  }

  // GOOD: Relative paths
  {
    "typeRoots": ["./types", "./node_modules/@types"]
  }
  ```

- **Confusing typeRoots with types**:

  ```json
  // typeRoots: WHERE to look for type packages
  {
    "typeRoots": ["./node_modules/@types"]
  }

  // types: WHICH packages to include globally
  {
    "types": ["node", "jest"]
  }

  // They work together:
  {
    "typeRoots": ["./types", "./node_modules/@types"],
    "types": ["node", "jest"]
  }
  ```

**Monorepo configuration:**

```
monorepo/
├── node_modules/@types/    # Shared types (hoisted)
├── packages/
│   ├── web/
│   │   ├── node_modules/@types/  # Package-specific types
│   │   ├── types/                # Custom types
│   │   └── tsconfig.json
│   └── api/
│       ├── node_modules/@types/
│       ├── types/
│       └── tsconfig.json
└── tsconfig.base.json
```

```json
// packages/web/tsconfig.json
{
  "extends": "../../tsconfig.base.json",
  "compilerOptions": {
    "typeRoots": [
      "./types",
      "./node_modules/@types",
      "../../node_modules/@types"
    ]
  }
}
```

**Order matters:**

TypeScript searches typeRoots in order. Put custom types first for precedence:

```json
{
  "typeRoots": [
    "./types", // First: Your overrides
    "./node_modules/@types" // Second: DefinitelyTyped fallback
  ]
}
```

**How to diagnose typeRoots issues:**

```bash
# See where TypeScript looks for types
tsc --traceResolution 2>&1 | grep "typeRoots"

# List all type roots being searched
tsc --traceResolution 2>&1 | grep "Searching all" | head -10

# Check which .d.ts files are loaded
tsc --listFiles | grep "\.d\.ts" | head -20

# See total declaration files
tsc --listFiles | grep "\.d\.ts" | wc -l
```

**Performance debugging:**

```bash
# Check if types from unexpected locations are loading
tsc --listFiles | grep "@types" | grep -v "node_modules/@types"

# In monorepos, check if parent node_modules/@types is being scanned
tsc --traceResolution 2>&1 | grep "parent directory"
```

**Workspace-specific patterns:**

```json
// pnpm workspace - types are hoisted to root
{
  "typeRoots": ["./types", "../../node_modules/.pnpm/@types"]
}

// yarn workspaces - standard hoisting
{
  "typeRoots": ["./types", "./node_modules/@types", "../../node_modules/@types"]
}

// npm workspaces - similar to yarn
{
  "typeRoots": ["./types", "./node_modules/@types", "../../node_modules/@types"]
}
```

**References:**

- [TypeScript typeRoots Option](https://www.typescriptlang.org/tsconfig/typeRoots.html)
- [TypeScript types Option](https://www.typescriptlang.org/tsconfig/types.html)
