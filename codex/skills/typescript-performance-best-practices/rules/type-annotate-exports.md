---
title: Annotate Exported APIs
impact: CRITICAL
impactDescription: 10-100x smaller .d.ts files; prevents cascading re-checks across packages
tags: type, typescript, performance, declaration, exports, inference
---

## Annotate Exported APIs

Exported functions and values should have explicit type annotations. Without them, TypeScript infers types that can be massive, anonymous, and different on every build. This inflates `.d.ts` files, slows declaration emit, and creates unstable cross-package type boundaries.

**Impact:**

- Anonymous exported types: `.d.ts` files **10-100x larger**, slow emit, unstable types
- Named exported types: Compact declarations, faster builds, predictable cross-package types

**Real-world example:**

One developer reported shrinking a `.d.ts` file from **700KB to 7KB** by changing one line - adding an explicit return type to a function that was inferring a complex anonymous type.

**Why inference is expensive for exports:**

1. TypeScript must compute the full inferred type
2. Anonymous types can't be cached or referenced by name
3. The inferred type may include internal implementation details
4. Every dependent package must process the full expanded type
5. Changes to implementation can change the inferred type, causing cascading rebuilds

**Incorrect (anonymous exported type):**

```typescript
// config.ts
export const config = {
  retries: 3,
  timeout: 5000,
  headers: { accept: "application/json" },
  endpoints: {
    users: "/api/users",
    posts: "/api/posts",
    comments: "/api/comments",
  },
};
```

Generated `.d.ts` expands everything:

```typescript
// config.d.ts - HUGE anonymous type
export declare const config: {
  retries: number;
  timeout: number;
  headers: {
    accept: string;
  };
  endpoints: {
    users: string;
    posts: string;
    comments: string;
  };
};
```

**Correct (named exported type):**

```typescript
// config.ts
export interface Config {
  retries: number;
  timeout: number;
  headers: { accept: string };
  endpoints: Record<string, string>;
}

export const config: Config = {
  retries: 3,
  timeout: 5000,
  headers: { accept: "application/json" },
  endpoints: {
    users: "/api/users",
    posts: "/api/posts",
    comments: "/api/comments",
  },
};
```

Generated `.d.ts` is compact:

```typescript
// config.d.ts - references the named type
export interface Config {
  retries: number;
  timeout: number;
  headers: { accept: string };
  endpoints: Record<string, string>;
}
export declare const config: Config;
```

**When NOT to apply:**

- Internal module code that isn't exported
- Small leaf packages with no downstream consumers
- Rapid prototyping (add types before merging)
- Types that are genuinely meant to be inferred (generic utilities)

**How to diagnose type inflation:**

```bash
# Check .d.ts file sizes
find dist -name "*.d.ts" -exec wc -c {} + | sort -n

# Look for suspiciously large declaration files
# A 50-line source file producing a 500-line .d.ts is a red flag

# Use tsc --generateTrace to find expensive types
tsc --generateTrace trace/
npx @typescript/analyze-trace trace/
# Look for "checkExpression" entries taking >100ms
```

**Common mistakes:**

- **Annotating only functions, not constants**:

  ```typescript
  // Functions get attention, but objects are often worse
  export function getUser(): User { ... }  // Good: annotated
  export const DEFAULT_CONFIG = { ... }    // Bad: anonymous object type
  ```

- **Using `as const` without a named type**:

  ```typescript
  // BAD: as const creates huge literal types
  export const ROUTES = {
    home: "/",
    about: "/about",
    // ...100 more routes
  } as const;
  // Type is: { readonly home: "/"; readonly about: "/about"; ... }

  // GOOD: Use a named type with as const for the value
  export type Routes = Record<string, string>;
  export const ROUTES: Routes = {
    home: "/",
    about: "/about",
  } as const;
  ```

- **Re-exporting with type inference**:

  ```typescript
  // BAD: Type gets expanded
  export { someFunction } from "./internal";

  // GOOD: Add explicit type at the re-export point
  import { someFunction as _someFunction } from "./internal";
  export const someFunction: SomeFunctionType = _someFunction;
  ```

**ESLint enforcement:**

Use `@typescript-eslint/explicit-module-boundary-types` to require annotations on exports:

```javascript
// .eslintrc.js
module.exports = {
  rules: {
    "@typescript-eslint/explicit-module-boundary-types": "error",
  },
};
```

This catches unannotated exports at lint time, before they inflate your `.d.ts` files.

**Interaction with isolatedDeclarations:**

TypeScript 5.5's `isolatedDeclarations` flag enforces this rule at the compiler level. With it enabled, TypeScript errors if an export requires cross-file inference:

```typescript
// With isolatedDeclarations: true
export function getValue() {
  // Error: must have explicit return type
  return someInternalFunction();
}
```

This enables parallel declaration emit and faster builds.

**References:**

- [TypeScript Performance Wiki - Preferring Base Types](https://github.com/microsoft/TypeScript/wiki/Performance#preferring-base-types-over-unions)
- [TypeScript Performance Wiki - Naming Complex Types](https://github.com/microsoft/TypeScript/wiki/Performance#naming-complex-types)
- [isolatedDeclarations](https://www.typescriptlang.org/tsconfig/isolatedDeclarations.html)
