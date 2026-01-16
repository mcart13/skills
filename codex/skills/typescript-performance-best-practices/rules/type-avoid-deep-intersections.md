---
title: Avoid Deep Intersection Chains
impact: CRITICAL
impactDescription: Interfaces are 4x faster than intersections; each intersection is recomputed
tags: type, typescript, performance, intersection, interface, extends
---

## Avoid Deep Intersection Chains

Interfaces with `extends` are significantly more performant than type alias intersections. TypeScript caches interface relationships but must recompute intersection types on every use. In large codebases, this difference can be dramatic - up to **4x faster** type-checking.

**Impact:**

- Intersection chains (`A & B & C`): Recomputed every time, no caching, grows exponentially
- Interface extends (`interface X extends A, B, C`): Computed once, cached, fast lookups

**Why interfaces are faster:**

1. **Caching**: TypeScript caches "does interface A extend interface B?" answers
2. **Flattening**: Interface relationships are resolved once and stored flat
3. **Identity**: Interfaces have a stable name for cache keys
4. **Error messages**: Interface names appear in errors; intersections expand fully

**Benchmark evidence:**

- 10,000 intersection types: **~60 seconds** to compile
- 10,000 interface extends: **~15 seconds** to compile
- That's a **4x difference** at scale

**Incorrect (intersection chain):**

```typescript
// Each & creates a new type that must be computed
type User = Base & { id: string } & { name: string };

// Worse: nested intersections
type AdminUser = User & Permissions & { adminLevel: number };

// Even worse: intersection in generic
type WithTimestamps<T> = T & { createdAt: Date; updatedAt: Date };
type TimestampedUser = WithTimestamps<User>; // Full expansion every time
```

**Correct (flattened interface):**

```typescript
// Base interface
interface Base {
  version: number;
}

// Extends is cached
interface User extends Base {
  id: string;
  name: string;
}

// Multiple extends also cached
interface AdminUser extends User, Permissions {
  adminLevel: number;
}

// Generic with interface output
interface WithTimestamps {
  createdAt: Date;
  updatedAt: Date;
}
interface TimestampedUser extends User, WithTimestamps {}
```

**When intersections ARE appropriate:**

- Utility types that combine generics (`Pick<A, K> & Pick<B, L>`)
- One-off combinations in function signatures
- Type narrowing (`T & { discriminator: "specific" }`)
- When you genuinely need the intersection semantics (property overlap handling)

```typescript
// Intersection semantics differ from extends for conflicting properties
type A = { x: string | number };
type B = { x: number };
type AB = A & B; // x: number (intersection of the types)

interface A {
  x: string | number;
}
interface B extends A {
  x: number;
} // x: number (override is allowed)
```

**How to diagnose intersection costs:**

```bash
# Generate a trace
tsc --generateTrace trace/
npx @typescript/analyze-trace trace/

# Look for expensive entries like:
# - "structuredTypeRelatedTo" (comparing types)
# - "getIntersectionType" (computing intersections)
# - High "instantiations" count

# Check instantiation count
tsc --extendedDiagnostics 2>&1 | grep "Instantiations:"
# Very high numbers (>1M) suggest excessive type computation
```

**Common mistakes:**

- **Using `&` for simple object composition**:

  ```typescript
  // BAD: Intersection for object extension
  type Props = BaseProps & { onClick: () => void };

  // GOOD: Interface extends
  interface Props extends BaseProps {
    onClick: () => void;
  }
  ```

- **Intersection chains in mapped types**:

  ```typescript
  // BAD: Each mapped type result gets intersected
  type Extended<T> = T & { extra: string };
  type All = Extended<A> & Extended<B> & Extended<C>;

  // GOOD: Define the combination as an interface
  interface All extends A, B, C {
    extra: string;
  }
  ```

- **Forgetting that `type =` can use interfaces**:

  ```typescript
  // Type alias can reference interfaces!
  interface UserBase {
    id: string;
  }
  interface UserProfile {
    name: string;
  }

  // This is fine - just a reference, not recomputation
  type User = UserBase & UserProfile; // Still involves intersection

  // Better - just use interface
  interface User extends UserBase, UserProfile {}
  ```

**Migration pattern:**

```typescript
// Before: Chain of intersections
type Component = Base & Styled & Interactive & Accessible;

// After: Interface extends (if all are interfaces)
interface Component extends Base, Styled, Interactive, Accessible {}

// If mixing types and interfaces, create intermediate interfaces
interface StyledInteractive extends Styled, Interactive {}
interface Component extends Base, StyledInteractive, Accessible {}
```

**Special case - conditional intersections:**

Sometimes you need conditional type intersections. Try to name the results:

```typescript
// BAD: Anonymous conditional intersection
type MaybeAdmin<T> = T extends { isAdmin: true }
  ? T & AdminPermissions & AuditLog
  : T;

// BETTER: Named intermediate types
interface AdminExtensions extends AdminPermissions, AuditLog {}
type MaybeAdmin<T> = T extends { isAdmin: true } ? T & AdminExtensions : T;
```

**TypeScript team's recommendation:**

From Daniel Rosenwasser (TypeScript PM): "Honestly, my take is that it should really just be interfaces for anything that they can model. There is no benefit to type aliases when there are so many issues around display/perf."

**Decision tree:**

```
Need object composition?
├── Can it be modeled with interface extends?
│   └── YES → Use interface extends ✓
│   └── NO (conflicting properties, conditional, etc.)
│       ├── Is it used more than once?
│       │   └── YES → Name it as a type alias, minimize intersections
│       │   └── NO → Inline intersection is acceptable
```

**References:**

- [TypeScript Performance Wiki - Preferring Interfaces](https://github.com/microsoft/TypeScript/wiki/Performance#preferring-interfaces-over-intersections)
- [Types vs Interfaces - Performance](https://ncjamieson.com/prefer-interfaces/)
