---
title: Export Named Types for Declarations
impact: CRITICAL
impactDescription: Prevents import() types in .d.ts; keeps declaration files small and fast
tags: type, typescript, performance, declaration, exports, import-type
---

## Export Named Types for Declarations

When TypeScript generates `.d.ts` files, it must express return types and parameter types using syntax valid in declaration files. If a function returns a type that isn't exported, TypeScript generates `import("./module").SomeType` references, which are verbose, slow to process, and can create circular reference issues.

**Impact:**

- Implicit types in exports: `.d.ts` filled with `import()` types, slower consumers, larger files
- Explicitly exported types: Clean `.d.ts`, fast loading, predictable type boundaries

**What `import()` types look like:**

```typescript
// Source: foo.ts
import { getResult } from "./internal";

export function makeRequest() {
  return getResult(); // Type is inferred from internal module
}
```

```typescript
// Generated foo.d.ts - verbose import() type
export declare function makeRequest(): import("./internal").ResultType;
```

If `internal.ts` has complex types, this cascades. Each consumer must resolve the import() reference.

**Why this matters:**

1. **Parse overhead**: Every `import()` is a mini type import that must be resolved
2. **Circular references**: `import()` can create resolution cycles that cause errors
3. **Readability**: `.d.ts` files become hard to understand
4. **Bundler confusion**: Some tools struggle with `import()` in declarations

**Incorrect (implicit import() types):**

```typescript
// internal.ts
export interface Result {
  data: string;
  status: number;
}

export function getResult(): Result {
  return { data: "test", status: 200 };
}

// api.ts - doesn't re-export the type
import { getResult } from "./internal";

export function makeRequest() {
  return getResult(); // Return type inferred as internal.Result
}
```

```typescript
// api.d.ts - has import() because Result isn't exported from api.ts
export declare function makeRequest(): import("./internal").Result;
```

**Correct (named export types):**

```typescript
// types.ts - shared types
export interface Result {
  data: string;
  status: number;
}

// internal.ts
import type { Result } from "./types";

export function getResult(): Result {
  return { data: "test", status: 200 };
}

// api.ts - re-exports the type AND uses it explicitly
import type { Result } from "./types";
import { getResult } from "./internal";

export type { Result }; // Re-export so consumers have access

export function makeRequest(): Result {
  return getResult();
}
```

```typescript
// api.d.ts - clean, references exported type
export interface Result {
  data: string;
  status: number;
}
export declare function makeRequest(): Result;
```

**When NOT to apply:**

- Internal modules that aren't public API
- Types that are genuinely implementation details
- Generated code where import() is unavoidable
- Small packages where the overhead is negligible

**How to diagnose import() proliferation:**

```bash
# Check for import() in declaration files
grep -r "import(" dist/*.d.ts | wc -l
# High numbers indicate missing type exports

# See which types are causing it
grep -r "import(" dist/*.d.ts | head -20

# Check declaration file sizes (import() inflates them)
find dist -name "*.d.ts" -exec wc -l {} + | sort -n
```

**Common mistakes:**

- **Forgetting `export type` for type-only exports**:

  ```typescript
  // BAD: Type exists but isn't accessible to consumers
  import { Result } from "./internal";
  export function makeRequest(): Result { ... }

  // GOOD: Re-export the type
  export type { Result } from "./internal";
  export function makeRequest(): Result { ... }
  ```

- **Not re-exporting from package entry point**:

  ```typescript
  // index.ts - the package entry
  export { makeRequest } from "./api";
  // Missing: export type { Result } from "./api";

  // Consumer gets:
  // import { makeRequest } from "package";
  // But Result type isn't accessible!
  ```

- **Circular re-exports causing issues**:

  ```typescript
  // a.ts
  import type { B } from "./b";
  export interface A {
    b: B;
  }

  // b.ts
  import type { A } from "./a";
  export interface B {
    a: A;
  }

  // index.ts - re-export both
  export type { A } from "./a";
  export type { B } from "./b";
  // This creates circular import() in .d.ts!

  // FIX: Put shared types in a separate file
  // types.ts
  export interface A {
    b: B;
  }
  export interface B {
    a: A;
  }
  ```

**Pattern: Barrel file for types:**

```typescript
// types/index.ts - centralize type exports
export type { User, UserCreate, UserUpdate } from "./user";
export type { Post, PostCreate } from "./post";
export type { Result, ApiError } from "./api";

// api.ts
import type { Result } from "./types";

export function makeRequest(): Result { ... }

// index.ts - package entry
export * from "./api";
export * from "./types";  // All types available to consumers
```

**Interaction with isolatedDeclarations:**

TypeScript 5.5's `isolatedDeclarations` mode errors when an export requires `import()` types:

```typescript
// With isolatedDeclarations: true
export function makeRequest() {
  // Error!
  return getResult();
  // Error: Function must have an explicit return type annotation
  // with --isolatedDeclarations
}
```

This forces you to either:

1. Add explicit return type: `makeRequest(): Result`
2. Re-export the type so it's available

**ESLint check:**

No built-in rule, but you can detect issues:

```bash
# Script to check for import() in declarations
find dist -name "*.d.ts" -exec grep -l "import(" {} \;
```

Add to CI to catch new import() types.

**References:**

- [TypeScript Performance Wiki - Naming Complex Types](https://github.com/microsoft/TypeScript/wiki/Performance#naming-complex-types)
- [isolatedDeclarations Option](https://www.typescriptlang.org/tsconfig/isolatedDeclarations.html)
