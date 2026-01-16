---
title: Minimize baseUrl Usage
impact: HIGH
impactDescription: baseUrl prepends to bare specifiers first, adding resolution overhead before node_modules
tags: resolve, typescript, performance, baseUrl, resolution, paths
---

## Minimize baseUrl Usage

The `baseUrl` option changes how TypeScript resolves bare module specifiers. It prepends to imports before checking node_modules, adding resolution overhead. Modern alternatives (paths with scoped prefixes, package.json imports) are more explicit and performant.

**Impact:**

- Broad baseUrl (`"."`): Every import checks baseUrl location first, then node_modules
- Scoped baseUrl (`"./src"`): Slightly better, but still changes resolution semantics
- No baseUrl with scoped paths: Clear distinction between local and external imports

**Why baseUrl adds overhead:**

1. **Priority over node_modules**: `import "foo"` first checks `<baseUrl>/foo` before node_modules
2. **Designed for AMD**: Originally for RequireJS-style resolution, not modern bundlers
3. **Implicit resolution**: No visual cue that an import is local vs external
4. **Build tool mismatch**: Must configure every tool to match baseUrl behavior

**Incorrect (broad baseUrl):**

```json
{
  "compilerOptions": {
    "baseUrl": "."
  }
}
```

With this config:

```typescript
import { utils } from "utils"; // Is this local src/utils or npm package?
// TypeScript checks ./utils first, then node_modules/utils
```

**Incorrect (using baseUrl for simple paths):**

```json
{
  "compilerOptions": {
    "baseUrl": ".",
    "paths": {
      "components/*": ["src/components/*"]
    }
  }
}
```

**Correct (scoped paths without baseUrl):**

```json
{
  "compilerOptions": {
    "paths": {
      "@/*": ["./src/*"]
    }
  }
}
```

Note: As of TypeScript 4.1, `baseUrl` is **no longer required** to use `paths`.

**Correct (package.json imports - no tsconfig needed):**

```json
// package.json
{
  "imports": {
    "#src/*": "./src/*",
    "#components/*": "./src/components/*"
  }
}
```

```typescript
// Clear, standard, works with any tool
import { Button } from "#components/Button";
```

**When NOT to apply:**

- Legacy codebase with thousands of baseUrl-relative imports
- AMD/RequireJS projects (rare today)
- When tooling specifically requires baseUrl
- Gradual migration in progress

**BaseUrl resolution behavior:**

```typescript
// With baseUrl: "."
import { foo } from "utils/foo";
// Resolution order:
// 1. ./utils/foo.ts (baseUrl prepended)
// 2. ./utils/foo/index.ts
// 3. node_modules/utils/foo
// 4. ... parent node_modules

// Without baseUrl, with paths: { "@/*": ["./src/*"] }
import { foo } from "@/utils/foo";
// Resolution:
// 1. ./src/utils/foo.ts (paths matched)
// Clear: @ prefix = local, no prefix = node_modules
```

**Common mistakes:**

- **Forgetting baseUrl affects all bare imports**:

  ```json
  {
    "baseUrl": ".",
    "paths": {
      "@app/*": ["src/*"]
    }
  }
  ```

  ```typescript
  import React from "react"; // First checks ./react, then node_modules
  import { Button } from "@app/Button"; // Correctly uses paths
  ```

- **Build tool configuration mismatch**:

  ```json
  // tsconfig.json
  { "baseUrl": "." }

  // vite.config.ts - MUST configure resolve.alias to match
  // jest.config.js - MUST configure moduleDirectories
  // etc.
  ```

- **Using baseUrl just to enable paths**:

  ```json
  // OLD (pre-TS 4.1): baseUrl required for paths
  {
    "baseUrl": ".",
    "paths": { "@/*": ["src/*"] }
  }

  // NEW (TS 4.1+): baseUrl not needed
  {
    "paths": { "@/*": ["./src/*"] }
  }
  ```

**Migration from baseUrl to scoped paths:**

```typescript
// Before: baseUrl: "."
import { auth } from "utils/auth";
import { Button } from "components/Button";
import lodash from "lodash"; // Ambiguous - local or npm?

// After: paths: { "@/*": ["./src/*"] }
import { auth } from "@/utils/auth"; // Clearly local
import { Button } from "@/components/Button"; // Clearly local
import lodash from "lodash"; // Clearly npm package
```

**How to diagnose baseUrl issues:**

```bash
# Trace resolution to see baseUrl being checked
tsc --traceResolution > resolution.txt 2>&1

# Look for baseUrl-relative resolution
grep "baseUrl" resolution.txt

# See imports that resolve via baseUrl (not node_modules)
grep "Module name .*, matched pattern" resolution.txt | head -20

# Check resolution time
tsc --extendedDiagnostics 2>&1 | grep "I/O Read"
```

**Recommended path configurations:**

```json
// Simple project
{
  "compilerOptions": {
    "paths": {
      "@/*": ["./src/*"]
    }
  }
}

// Monorepo
{
  "compilerOptions": {
    "paths": {
      "@app/*": ["./apps/web/src/*"],
      "@shared/*": ["./packages/shared/src/*"]
    }
  }
}

// Using package.json imports (best)
// No tsconfig paths needed - works everywhere
```

**Alternative: Subpath imports in package.json:**

```json
// package.json
{
  "imports": {
    "#*": "./src/*"
  }
}
```

```typescript
import { auth } from "#utils/auth";
import { Button } from "#components/Button";
// Works with Node.js, bundlers, and TypeScript (with modern resolution)
```

This is the modern, standards-based alternative to baseUrl.

**References:**

- [TypeScript baseUrl Option](https://www.typescriptlang.org/tsconfig/baseUrl.html)
- [TypeScript paths Option](https://www.typescriptlang.org/tsconfig/paths.html)
- [Node.js Subpath Imports](https://nodejs.org/api/packages.html#subpath-imports)
