---
title: Add Explicit Return Types
impact: CRITICAL
impactDescription: Reduces inference cost by 50-90%; prevents cascading type changes
tags: type, typescript, performance, return-types, inference, functions
---

## Add Explicit Return Types

Explicit return type annotations on functions prevent TypeScript from inferring potentially expensive types from function bodies. This reduces type-checking time, stabilizes `.d.ts` output, and prevents cascading type changes when implementation details change.

**Impact:**

- Inferred return types: TypeScript analyzes entire function body, can be **50-90% slower** for complex functions
- Explicit return types: Type-checker validates implementation matches annotation, much faster

**Why inference is expensive:**

1. TypeScript must analyze every code path in the function
2. Complex logic (conditionals, loops, async) creates union types
3. Chained method calls accumulate type complexity
4. The inferred type may be wider or narrower than intended
5. Implementation changes can change the return type, breaking consumers

**Real-world benchmark:**

In large codebases with many functions, adding return types can provide **20-40% improvement** in type-checking time for affected files. The TypeScript Performance Wiki specifically calls this out as a key optimization.

**Incorrect (inferred return type):**

```typescript
export function makeUser(id: string) {
  return {
    id,
    createdAt: new Date(),
    metadata: {
      version: 1,
      flags: ["active"],
    },
  };
}
// Inferred: { id: string; createdAt: Date; metadata: { version: number; flags: string[] } }
```

```typescript
// Even worse - conditional logic creates unions
export function getResult(success: boolean) {
  if (success) {
    return { ok: true, data: fetchData() };
  } else {
    return { ok: false, error: "Failed" };
  }
}
// Inferred: { ok: true; data: ...; } | { ok: false; error: string; }
// TypeScript must analyze both branches fully
```

**Correct (explicit return type):**

```typescript
export interface User {
  id: string;
  createdAt: Date;
  metadata: {
    version: number;
    flags: string[];
  };
}

export function makeUser(id: string): User {
  return {
    id,
    createdAt: new Date(),
    metadata: {
      version: 1,
      flags: ["active"],
    },
  };
}
```

```typescript
// Discriminated union - explicit is much clearer
export type Result<T> = { ok: true; data: T } | { ok: false; error: string };

export function getResult(success: boolean): Result<Data> {
  if (success) {
    return { ok: true, data: fetchData() };
  } else {
    return { ok: false, error: "Failed" };
  }
}
```

**When NOT to apply:**

- Simple one-liner arrow functions where the type is obvious
- Internal utility functions that aren't exported
- Generic functions where inference provides better ergonomics
- Test code where type safety is less critical

```typescript
// These are fine without explicit returns
const double = (n: number) => n * 2; // Obviously number
const users = data.map((d) => d.user); // Inference helps with generics
```

**How to diagnose inference costs:**

```bash
# Generate a trace and look for expensive type computations
tsc --generateTrace trace/
npx @typescript/analyze-trace trace/

# Look for entries like:
# "checkExpression" on function bodies taking >50ms
# "getReturnTypeOfSignature" taking significant time

# Check instantiation count (correlates with inference work)
tsc --extendedDiagnostics 2>&1 | grep "Instantiations:"
# High numbers (>500k) often indicate excessive inference
```

**Common mistakes:**

- **Only annotating exported functions**: Private functions can still be expensive

  ```typescript
  // Even internal functions benefit in hot paths
  function processItem(item: Item): ProcessedItem {
    // complex logic
  }
  ```

- **Using `void` when `undefined` is returned**:

  ```typescript
  // BAD: Technically returns undefined, not void
  function doSomething(): void {
    if (condition) return;
    sideEffect();
  }

  // GOOD: Be precise (unless you truly don't care about the return)
  function doSomething(): undefined | void {
    if (condition) return;
    sideEffect();
  }
  ```

- **Forgetting async functions**:

  ```typescript
  // BAD: Inferred Promise<ComplexType>
  export async function fetchUser(id: string) {
    const response = await api.get(`/users/${id}`);
    return transformResponse(response);
  }

  // GOOD: Explicit Promise<User>
  export async function fetchUser(id: string): Promise<User> {
    const response = await api.get(`/users/${id}`);
    return transformResponse(response);
  }
  ```

- **Arrow functions in class properties**:

  ```typescript
  class Service {
    // BAD: No return type
    processData = (data: Input) => {
      return transform(data);
    };

    // GOOD: Explicit return type
    processData = (data: Input): Output => {
      return transform(data);
    };
  }
  ```

**ESLint enforcement:**

```javascript
// .eslintrc.js
module.exports = {
  rules: {
    "@typescript-eslint/explicit-function-return-type": [
      "error",
      {
        allowExpressions: true, // Allow inline arrow functions
        allowTypedFunctionExpressions: true,
        allowHigherOrderFunctions: true,
      },
    ],
  },
};
```

**Gradual adoption strategy:**

1. Start with exported functions (highest impact)
2. Add to complex functions with many code paths
3. Add to functions called frequently (hot paths)
4. Consider enforcing via ESLint for new code

```typescript
// eslint-disable-next-line @typescript-eslint/explicit-function-return-type
function legacyFunction() {
  // Will migrate later
}
```

**References:**

- [TypeScript Performance Wiki - Using Type Annotations](https://github.com/microsoft/TypeScript/wiki/Performance#using-type-annotations)
- [@typescript-eslint/explicit-function-return-type](https://typescript-eslint.io/rules/explicit-function-return-type/)
