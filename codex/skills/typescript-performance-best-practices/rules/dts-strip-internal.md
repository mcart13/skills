---
title: Strip Internal Types
impact: MEDIUM
impactDescription: Reduces .d.ts size by excluding @internal exports; smaller files = faster consumers
tags: dts, typescript, performance, stripInternal, declaration, internal
---

## Strip Internal Types

The `stripInternal` option removes exports marked with `/** @internal */` JSDoc comments from generated `.d.ts` files. This reduces declaration file size, hides implementation details, and speeds up consumers who parse your type definitions.

**Impact:**

- Without stripInternal: All exported types appear in `.d.ts`, even internal APIs
- With stripInternal: `@internal` exports are removed from `.d.ts`
- Benefit: Smaller `.d.ts` files, clearer public API, faster consumer type-checking

**Why strip internal types:**

1. **Smaller declarations**: Less code for consumers to parse
2. **Cleaner API surface**: Only public API is visible
3. **Refactoring freedom**: Change internal APIs without breaking consumers
4. **Faster consumers**: Smaller `.d.ts` = faster type resolution

**Incorrect (internal APIs exposed):**

```typescript
// src/index.ts
/** @internal */
export const INTERNAL_CONFIG = {
  timeout: 5000,
  retries: 3,
};

/** @internal */
export function internalHelper(): void {
  // Implementation detail
}

export function publicApi(): void {
  internalHelper();
}
```

Generated `.d.ts` includes everything:

```typescript
// dist/index.d.ts (without stripInternal)
export declare const INTERNAL_CONFIG: { timeout: number; retries: number };
export declare function internalHelper(): void;
export declare function publicApi(): void;
```

**Correct (internal APIs stripped):**

```json
// tsconfig.json
{
  "compilerOptions": {
    "declaration": true,
    "stripInternal": true
  }
}
```

Generated `.d.ts` is clean:

```typescript
// dist/index.d.ts (with stripInternal)
export declare function publicApi(): void;
```

**When NOT to apply:**

- Monorepo where internal packages consume each other
- During development when you need full type info
- When @internal APIs are intentionally exposed (with warning)
- Small libraries where `.d.ts` size doesn't matter

**How to mark code as internal:**

```typescript
// Method 1: Block comment (preferred)
/**
 * @internal
 */
export function internalFn(): void {}

// Method 2: Inline with description
/** @internal This is for internal use only */
export const config = {};

// Method 3: On types
/** @internal */
export interface InternalState {
  pending: boolean;
}

// Method 4: On type members
export interface Config {
  publicOption: string;
  /** @internal */
  debugMode: boolean;
}
```

**Common mistakes:**

- **Using @internal on non-exported items**:

  ```typescript
  // This has no effect - not exported anyway
  /** @internal */
  function localHelper() {}

  // This is stripped from .d.ts
  /** @internal */
  export function exposedButInternal() {}
  ```

- **Forgetting @internal on related types**:

  ```typescript
  /** @internal */
  export interface InternalOptions {}

  // If this uses InternalOptions, consumers will see an error
  export function api(options: InternalOptions): void {}

  // Fix: Either make InternalOptions public or change the API signature
  ```

- **Not documenting the internal contract**:

  ```typescript
  // BAD: Consumer confusion
  /** @internal */
  export function helper(): void {}

  // GOOD: Clear warning
  /**
   * @internal
   * This function is for internal use only and may change without notice.
   * Do not depend on this in consuming packages.
   */
  export function helper(): void {}
  ```

**Pattern: Internal barrel export:**

```typescript
// src/internal.ts - Grouped internal exports
/** @internal */
export { helperA } from "./helpers/a";
/** @internal */
export { helperB } from "./helpers/b";
/** @internal */
export { configInternal } from "./config";

// src/index.ts - Public API only
export { publicA } from "./public/a";
export { publicB } from "./public/b";
```

**Verifying stripInternal works:**

```bash
# Build declarations
tsc --declaration --stripInternal

# Check what's in the output
grep -r "@internal" dist/*.d.ts  # Should find nothing

# Compare file sizes
tsc --declaration
wc -l dist/index.d.ts  # Without stripInternal

tsc --declaration --stripInternal
wc -l dist/index.d.ts  # With stripInternal (should be smaller)
```

**Alternative: Private npm scope:**

For true internal-only packages in monorepos:

```json
{
  "name": "@internal/helpers",
  "private": true
}
```

This prevents accidental npm publish entirely.

**API Extractor alternative:**

For more control over public API surface, consider API Extractor:

```bash
npx @microsoft/api-extractor run
```

It provides:

- Rollup of `.d.ts` files
- API reports for tracking changes
- `@public`, `@beta`, `@internal` visibility

**References:**

- [TypeScript stripInternal Option](https://www.typescriptlang.org/tsconfig/stripInternal.html)
- [TSDoc @internal tag](https://tsdoc.org/pages/tags/internal/)
- [API Extractor](https://api-extractor.com/)
