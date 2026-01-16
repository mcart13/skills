---
title: Name Complex Types
impact: CRITICAL
impactDescription: Enables type caching; prevents repeated expansion of large anonymous types
tags: type, typescript, performance, named-types, inference, caching
---

## Name Complex Types

Named types (interfaces and type aliases) allow TypeScript to cache type relationships and avoid recomputing large anonymous types. When the same complex type appears multiple times, a named type is computed once; an anonymous type is expanded every time.

**Impact:**

- Anonymous complex types: Recomputed on every use, **no caching**, slow equality checks
- Named types: Computed once, **cached by name**, fast relationship checks

**Why naming matters for performance:**

1. TypeScript caches relationships between named types (e.g., "does A extend B?")
2. Anonymous types can't be cached because they have no stable identity
3. Large anonymous types in `.d.ts` files slow down consumers
4. Error messages with anonymous types are harder to read
5. Generic instantiations with named types are more cacheable

**The caching difference:**

```typescript
// TypeScript can cache: "User extends Base? Yes, cached."
interface User extends Base { ... }

// TypeScript must recompute every time:
type User = Base & { id: string } & { name: string }
// Each intersection is evaluated from scratch
```

**Incorrect (inline complex type):**

```typescript
// Anonymous nested type - expanded every time
type Result = Promise<{
  data: {
    id: string;
    meta: {
      tags: string[];
      created: Date;
      nested: {
        deep: {
          value: number;
        };
      };
    };
  };
}>;

export function load(): Result {
  return fetchData();
}
```

Every consumer that uses `Result` must process the full expanded type. In `.d.ts`, this becomes a massive inline type.

**Correct (named complex type):**

```typescript
// Named types - cached and reusable
interface DeepValue {
  value: number;
}

interface NestedMeta {
  deep: DeepValue;
}

interface Meta {
  tags: string[];
  created: Date;
  nested: NestedMeta;
}

interface Data {
  id: string;
  meta: Meta;
}

export type Result = Promise<Data>;

export function load(): Result {
  return fetchData();
}
```

Each interface is computed once. Relationships are cached. `.d.ts` references types by name.

**When NOT to apply:**

- Simple types (`{ x: number }`) that are used once
- Utility type results that are inherently inline (`Partial<User>`)
- Generic type parameters that must remain flexible
- Internal types only used in one function

**How to diagnose unnamed type costs:**

```bash
# Check .d.ts for large inline types
grep -r "^export.*{" dist/*.d.ts | head -20
# Long lines with deeply nested {} are candidates for naming

# Generate trace to find expensive type computations
tsc --generateTrace trace/
npx @typescript/analyze-trace trace/

# Look for repeated "structuredTypeRelatedTo" entries
# These indicate type comparison work
```

**Common mistakes:**

- **Using type intersections instead of interface extends**:

  ```typescript
  // BAD: Intersection types aren't cached the same way
  type User = Base & { id: string } & { name: string } & { email: string };

  // GOOD: Interface extends is cached
  interface User extends Base {
    id: string;
    name: string;
    email: string;
  }
  ```

- **Inline types in function signatures**:

  ```typescript
  // BAD: Huge inline type
  function process(data: {
    users: Array<{ id: string; name: string; metadata: { flags: string[] } }>
    config: { timeout: number; retries: number }
  }): { success: boolean; results: Array<{ id: string; status: string }> } {
    // ...
  }

  // GOOD: Named parameter and return types
  interface ProcessInput { ... }
  interface ProcessOutput { ... }
  function process(data: ProcessInput): ProcessOutput { ... }
  ```

- **Generic types with complex defaults**:

  ```typescript
  // BAD: Complex default type inlined
  type ApiResponse<T = {
    data: unknown
    meta: { page: number; total: number }
    links: { self: string; next?: string }
  }> = { response: T }

  // GOOD: Name the default separately
  interface DefaultResponseData { ... }
  type ApiResponse<T = DefaultResponseData> = { response: T }
  ```

**Real-world pattern - layered type naming:**

```typescript
// Level 1: Primitives and enums
type UserId = string;
type Status = "active" | "inactive" | "pending";

// Level 2: Simple objects
interface UserMetadata {
  createdAt: Date;
  updatedAt: Date;
  version: number;
}

// Level 3: Composed types
interface User {
  id: UserId;
  status: Status;
  metadata: UserMetadata;
}

// Level 4: Collections and wrappers
interface UserList {
  items: User[];
  total: number;
}

type UserResponse = ApiResponse<UserList>;
```

Each level builds on named types from the previous level. All relationships are cacheable.

**Benchmark: Interfaces vs Intersections:**

One developer reported that switching from intersections to interfaces in a large project reduced type-check time from **1 minute to ~15 seconds** - a 4x improvement. The difference comes from TypeScript's ability to cache interface relationships.

```typescript
// 10k intersections: ~60 seconds
type A = B & C & D & ...

// 10k interface extends: ~15 seconds
interface A extends B, C, D { ... }
```

**Threshold for naming:**

| Type Complexity            | Recommendation     |
| -------------------------- | ------------------ |
| 1-3 properties, no nesting | Inline is fine     |
| 4+ properties              | Consider naming    |
| Any nesting                | Name it            |
| Used more than once        | Definitely name it |
| Exported                   | Always name it     |

**References:**

- [TypeScript Performance Wiki - Preferring Interfaces](https://github.com/microsoft/TypeScript/wiki/Performance#preferring-interfaces-over-intersections)
- [TypeScript Performance Wiki - Naming Complex Types](https://github.com/microsoft/TypeScript/wiki/Performance#naming-complex-types)
