---
title: Limit Global @types Packages
impact: MEDIUM-HIGH
impactDescription: Each @types package adds parse/check work; 50+ packages = seconds of overhead
tags: types, typescript, performance, types-array, global-types, DefinitelyTyped
---

## Limit Global @types Packages

By default, TypeScript auto-includes every `@types/*` package in node_modules as ambient type declarations. In large projects with dozens of dependencies, this adds significant parse and type-checking overhead. Use the `types` option to explicitly list only the packages you need globally.

**Impact:**

- Default (all @types): Every package in node_modules/@types is loaded and parsed
- Explicit types array: Only specified packages loaded; rest available via imports
- Reduction: Projects with 50+ @types packages can save seconds of startup time

**Why limiting types matters:**

1. **Global scope pollution**: All @types packages add to global scope by default
2. **Parse overhead**: Each .d.ts file must be parsed and processed
3. **Ambient conflicts**: Multiple packages may declare conflicting globals
4. **Memory usage**: More types = more memory for the type checker

**Incorrect (implicit @types loading):**

```json
{
  "compilerOptions": {}
}
```

With no `types` array, TypeScript loads ALL of these (if installed):

- `@types/node`
- `@types/jest`
- `@types/react`
- `@types/lodash`
- `@types/express`
- ... every other @types package in node_modules

**Correct (explicit types list):**

```json
{
  "compilerOptions": {
    "types": ["node", "jest"]
  }
}
```

Now only `@types/node` and `@types/jest` are loaded globally. Other types are still available via explicit imports:

```typescript
// This still works! Types are available when imported
import type { Express } from "express"; // Uses @types/express via import
```

**When NOT to apply:**

- Small projects with few @types packages
- Projects that heavily rely on ambient type augmentation
- When troubleshooting missing types (temporarily remove the `types` option)
- Legacy codebases depending on global type availability

**What the types array controls:**

```typescript
// With types: ["node", "jest"]

// These work (globally available):
process.env.NODE_ENV; // @types/node globals
describe("test", () => {}); // @types/jest globals

// These require imports:
import { Request, Response } from "express"; // Must import
import _ from "lodash"; // Must import

// Without types array - ALL of these would be global
```

**Common mistakes:**

- **Forgetting to add test framework types**:

  ```json
  // BAD: Jest globals like describe/it won't be available
  { "types": ["node"] }

  // GOOD: Include test framework
  { "types": ["node", "jest"] }
  // Or for Vitest
  { "types": ["node", "vitest/globals"] }
  ```

- **Confusing types with typeRoots**:

  ```json
  // types: Which packages to include
  { "types": ["node", "jest"] }

  // typeRoots: Where to look for packages
  { "typeRoots": ["./types", "./node_modules/@types"] }
  ```

- **Breaking global augmentations**:

  Some packages augment globals (like `@types/node` adding `global`). If you exclude them from `types` but still use the augmentations, you'll get errors:

  ```typescript
  // With types: [] (empty)
  global.someProperty; // Error: 'global' not found

  // Fix: Add @types/node to types array
  ```

**Recommended types for common setups:**

```json
// Node.js backend
{
  "types": ["node"]
}

// React frontend with Jest
{
  "types": ["jest", "vite/client"]
}

// Node.js with Vitest
{
  "types": ["node", "vitest/globals"]
}

// Full-stack with testing
{
  "types": ["node", "jest"]
}
```

**Separate configs for different contexts:**

```json
// tsconfig.json (production code)
{
  "compilerOptions": {
    "types": ["node"]
  }
}

// tsconfig.test.json
{
  "extends": "./tsconfig.json",
  "compilerOptions": {
    "types": ["node", "jest", "@testing-library/jest-dom"]
  }
}
```

**How to diagnose @types overhead:**

```bash
# List all @types packages
ls node_modules/@types | wc -l

# See which files are being included
tsc --listFiles | grep "@types" | wc -l

# Check parse time (includes all .d.ts)
tsc --extendedDiagnostics 2>&1 | grep "Parse time"

# See exact types being loaded
tsc --traceResolution 2>&1 | grep "@types"
```

**Identifying unnecessary @types packages:**

```bash
# Find @types that might not be needed
npm ls | grep "@types" | head -20

# Check if package ships its own types
cat node_modules/PACKAGE/package.json | grep "types"

# Many modern packages include types - you don't need @types
# Examples: zod, prisma, trpc - all ship their own types
```

**Migration strategy:**

1. Run `ls node_modules/@types` to see all packages
2. Start with `"types": []` (empty array)
3. Add packages back as errors appear
4. Usually end up with 2-5 packages (node, test framework, vite/client)

**References:**

- [TypeScript types Option](https://www.typescriptlang.org/tsconfig/types.html)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
