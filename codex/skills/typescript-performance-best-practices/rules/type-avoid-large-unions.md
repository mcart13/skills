---
title: Avoid Huge Unions in Public APIs
impact: CRITICAL
impactDescription: Union comparison is O(n*m); 10k unions = 19+ seconds to compile
tags: type, typescript, performance, union, large-unions, discriminated-unions
---

## Avoid Huge Unions in Public APIs

Large union types (especially string literal unions) have quadratic performance characteristics. TypeScript must compare each member against each other member in type relationship checks. At scale, this becomes a serious bottleneck.

**Impact:**

- Small unions (<50 members): Negligible overhead
- Medium unions (50-500 members): Noticeable slowdown
- Large unions (1,000+ members): **Seconds to tens of seconds** per type check

**Real benchmarks:**

- Two 10,000-member unions compared: **19 seconds**
- 15,000 x 10,000 union comparison: **27 seconds**
- This is multilinear/quadratic scaling: O(n\*m)

**Why large unions are slow:**

1. TypeScript checks if each member of union A is assignable to union B
2. For non-matching members, it must iterate through all of B (slow path)
3. No efficient data structure for arbitrary union member lookup
4. The cost compounds when unions appear in generics or conditional types

**Incorrect (large union API):**

```typescript
// 100+ string literal union - slow
type HttpStatus =
  | "100" | "101" | "102" | "103"
  | "200" | "201" | "202" | "203" | "204" | "205" | "206"
  | "300" | "301" | "302" | "303" | "304" | "305" | "307" | "308"
  // ...dozens more
  | "500" | "501" | "502" | "503" | "504" | "505"

export function setStatus(status: HttpStatus) { ... }

// Every call site must check against entire union
setStatus("200")  // TypeScript checks: is "200" in HttpStatus? (iterates all)
```

```typescript
// Auto-generated unions from schemas - common culprit
type IconName =
  | "arrow-left"
  | "arrow-right"
  | "arrow-up"
  // ...500 more icon names
  | "zoom-out";

// This will slow down every component using icons
```

**Correct (base type with runtime narrowing):**

```typescript
// Use base type in API surface
export function setStatus(status: number) {
  if (status < 100 || status > 599) {
    throw new Error("Invalid HTTP status");
  }
  // ...
}

// Or use branded type for type safety without union overhead
type HttpStatus = number & { readonly __brand: "HttpStatus" }

export function createStatus(code: number): HttpStatus {
  if (code < 100 || code > 599) throw new Error("Invalid");
  return code as HttpStatus;
}

export function setStatus(status: HttpStatus) { ... }
```

```typescript
// For string unions, consider string with validation
type IconName = string & { readonly __brand: "IconName" };

const validIcons = new Set(["arrow-left", "arrow-right" /* ... */]);

export function createIconName(name: string): IconName {
  if (!validIcons.has(name)) throw new Error(`Invalid icon: ${name}`);
  return name as IconName;
}
```

**When unions ARE appropriate:**

- Small discriminated unions (<20 members) for exhaustiveness checking
- Enum-like unions where the set is truly fixed and small
- Internal types not exposed to many consumers
- Type narrowing in conditionals

```typescript
// Fine: Small discriminated union
type Action =
  | { type: "CREATE"; payload: CreatePayload }
  | { type: "UPDATE"; payload: UpdatePayload }
  | { type: "DELETE"; id: string };

// Exhaustiveness checking works well with small unions
function handle(action: Action) {
  switch (action.type) {
    case "CREATE":
      return create(action.payload);
    case "UPDATE":
      return update(action.payload);
    case "DELETE":
      return remove(action.id);
    default:
      assertNever(action); // Type error if cases are missed
  }
}
```

**How to diagnose union costs:**

```bash
# Generate trace
tsc --generateTrace trace/
npx @typescript/analyze-trace trace/

# Look for:
# - "getUnionType" taking significant time
# - "checkTypeRelatedTo" with union types
# - High "Types" count in extendedDiagnostics

# Check total types created
tsc --extendedDiagnostics 2>&1 | grep "Types:"
# Very high numbers can indicate union explosion
```

**Common mistakes:**

- **Template literal type explosion**:

  ```typescript
  // BAD: Creates N*M*K union members
  type Route = `/${Prefix}/${Resource}/${Action}`;
  // If each has 10 options, that's 1,000 members!

  // GOOD: Use base string type
  type Route = `/${string}/${string}/${string}`;
  ```

- **Mapped types over large unions**:

  ```typescript
  // BAD: Creates a huge mapped type
  type IconProps = {
    [K in IconName]: { name: K; onClick: () => void };
  };

  // GOOD: Generic instead
  interface IconProps<N extends string = string> {
    name: N;
    onClick: () => void;
  }
  ```

- **Conditional types distributing over unions**:

  ```typescript
  // BAD: Distributes over every union member
  type ProcessIcon<T> = T extends IconName ? { processed: T } : never;
  type AllProcessed = ProcessIcon<IconName>; // Creates 500 new types!

  // GOOD: Prevent distribution if not needed
  type ProcessIcon<T> = [T] extends [IconName] ? { processed: T } : never;
  ```

**Alternative patterns:**

1. **Enums** (slightly better for iteration, same union problem for values):

   ```typescript
   enum Status {
     OK = 200,
     CREATED = 201,
     // ...limited to what you need
   }
   ```

2. **Const objects with keyof** (better IDE support):

   ```typescript
   const ICONS = {
     arrowLeft: "arrow-left",
     arrowRight: "arrow-right",
   } as const;

   type IconName = (typeof ICONS)[keyof typeof ICONS];
   // Union of just the values you've defined
   ```

3. **Branded types** (type safety without union overhead):

   ```typescript
   type IconName = string & { __iconName: true };
   ```

**Threshold guidance:**

| Union Size      | Recommendation                                        |
| --------------- | ----------------------------------------------------- |
| <20 members     | Use freely                                            |
| 20-100 members  | Consider alternatives for hot paths                   |
| 100-500 members | Use base type in APIs, union internally if needed     |
| 500+ members    | Avoid in public APIs; use branded types or validation |

**References:**

- [TypeScript Issue #47481 - Poor conditional type performance with large unions](https://github.com/microsoft/TypeScript/issues/47481)
- [TypeScript Issue #53191 - Relating large unions performs poorly](https://github.com/microsoft/TypeScript/issues/53191)
- [TypeScript Performance Wiki - Preferring Base Types](https://github.com/microsoft/TypeScript/wiki/Performance#preferring-base-types-over-unions)
