---
title: Enable isolatedDeclarations
impact: CRITICAL
impactDescription: Enables parallel .d.ts emit; up to 3x faster builds in large projects
tags: dts, typescript, performance, isolatedDeclarations, parallel, emit
---

## Enable isolatedDeclarations

TypeScript 5.5 introduced `isolatedDeclarations`, which requires explicit type annotations on all exports. This enables tools like esbuild, swc, and oxc to generate `.d.ts` files without running the full TypeScript type-checker, allowing parallel and distributed builds.

**Impact:**

- Without isolatedDeclarations: TypeScript must type-check entire program to emit `.d.ts`
- With isolatedDeclarations: Each file's `.d.ts` can be emitted independently
- Real benchmark: Up to **3x faster** builds; wall time drops from ~13s to ~6.5s in tested scenarios

**Why isolatedDeclarations is transformative:**

1. **Parallel emit**: Each file can be processed independently
2. **Faster tools**: esbuild/swc can emit `.d.ts` without full type-check
3. **Monorepo scaling**: Downstream projects can start building sooner
4. **Distributed builds**: Files can be processed across multiple machines

**The key insight:**

Declaration generation becomes a simple syntax-stripping operation (milliseconds) instead of requiring full type inference (seconds/minutes).

**Incorrect (implicit exports - requires full type-check):**

```typescript
// TypeScript must infer return type from implementation
export function makeUser() {
  return { id: 1, name: "Alice", createdAt: new Date() };
}

// TypeScript must infer type from function call
export const config = loadConfig();

// TypeScript must infer type from complex expression
export const routes = createRoutes().withMiddleware(auth);
```

**Correct (annotated exports - can emit without type-check):**

```typescript
// Explicit return type - no inference needed
export function makeUser(): User {
  return { id: 1, name: "Alice", createdAt: new Date() };
}

// Explicit type annotation
export const config: Config = loadConfig();

// Explicit type
export const routes: Routes = createRoutes().withMiddleware(auth);
```

**Enable in tsconfig.json:**

```json
{
  "compilerOptions": {
    "isolatedDeclarations": true,
    "declaration": true
  }
}
```

**When NOT to apply:**

- Codebases with extensive type inference that would require massive annotation effort
- Internal projects where build time isn't critical
- When using only `tsc` (benefit comes from alternative emitters)
- Early-stage prototyping where type annotations slow you down

**What requires annotation with isolatedDeclarations:**

```typescript
// Functions: Need return type
export function add(a: number, b: number): number {
  return a + b;
}

// Variables: Need type annotation
export const PI: number = 3.14159;

// Classes: Method return types needed
export class User {
  getName(): string {
    return this.name;
  }
}

// Arrow functions: Need return type
export const double = (n: number): number => n * 2;

// Object literals: Need type annotation
export const defaults: DefaultOptions = {
  timeout: 5000,
};
```

**What doesn't require annotation:**

```typescript
// Primitive literals are inferred
export const VERSION = "1.0.0"; // Fine: string literal

// Enum members are self-typed
export enum Status {
  Active,
  Inactive,
}

// Type aliases (obviously)
export type ID = string;

// Interfaces (obviously)
export interface User {
  id: string;
}
```

**Common mistakes:**

- **Forgetting async function return types**:

  ```typescript
  // BAD: Return type inferred
  export async function fetchUser(id: string) {
    return await api.get(`/users/${id}`);
  }

  // GOOD: Explicit Promise type
  export async function fetchUser(id: string): Promise<User> {
    return await api.get(`/users/${id}`);
  }
  ```

- **Complex default parameters**:

  ```typescript
  // BAD: Default value requires inference
  export function query(options = getDefaultOptions()) {}

  // GOOD: Type annotation
  export function query(options: QueryOptions = getDefaultOptions()) {}
  ```

- **Inferred object types**:

  ```typescript
  // BAD: Object structure inferred
  export const theme = {
    colors: { primary: "#007bff" },
    spacing: { sm: 4, md: 8 },
  };

  // GOOD: Named type
  export const theme: Theme = {
    colors: { primary: "#007bff" },
    spacing: { sm: 4, md: 8 },
  };
  ```

**Build pipeline with isolatedDeclarations:**

```bash
# Parallel: Type check and emit simultaneously
tsc --noEmit &                           # Type checking
esbuild src --outdir=dist &              # JS emit
swc emit-dts src --outdir=dist/types &   # .d.ts emit (with swc plugin)
wait

# Or with TypeScript 5.6+ noCheck
tsc --declaration --emitDeclarationOnly --noCheck  # Fast .d.ts without type-check
tsc --noEmit  # Separate type-checking pass
```

**ESLint enforcement:**

```javascript
// .eslintrc.js
module.exports = {
  rules: {
    "@typescript-eslint/explicit-function-return-type": "error",
    "@typescript-eslint/explicit-module-boundary-types": "error",
  },
};
```

These rules help enforce the patterns needed for isolatedDeclarations.

**How to diagnose isolatedDeclarations readiness:**

```bash
# Turn on and see what errors appear
tsc --isolatedDeclarations --noEmit 2>&1 | head -50

# Count violations
tsc --isolatedDeclarations --noEmit 2>&1 | grep "error TS" | wc -l

# Common error:
# error TS9007: Function must have an explicit return type annotation
# with --isolatedDeclarations
```

**Migration strategy:**

1. Add `"isolatedDeclarations": true` to tsconfig
2. Run `tsc --noEmit` to see all violations
3. Fix errors file by file (or use codemod)
4. Enable parallel emit pipeline

**References:**

- [TypeScript isolatedDeclarations Option](https://www.typescriptlang.org/tsconfig/isolatedDeclarations.html)
- [TypeScript 5.5 Release Notes](https://www.typescriptlang.org/docs/handbook/release-notes/typescript-5-5.html)
- [Faster TypeScript builds with isolatedDeclarations](https://gitnation.com/contents/faster-typescript-builds-with-isolateddeclarations)
- [Speeding up TypeScript Library Development](https://www.arshadyaseen.com/writing/isolated-declarations)
