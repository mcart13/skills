---
title: Skip Library Declaration Checking
impact: HIGH
impactDescription: 10-50% faster type-checking; skips re-validating stable .d.ts files
tags: types, typescript, performance, skipLibCheck, declaration-files
---

## Skip Library Declaration Checking

The `skipLibCheck` option tells TypeScript to skip type-checking `.d.ts` declaration files. Since these files come from published packages (already tested by their maintainers), checking them is usually redundant work. Enabling this option can provide 10-50% faster type-checking depending on your dependency count.

**Impact:**

- Without skipLibCheck: Every `.d.ts` file is fully type-checked
- With skipLibCheck: Only your source code is type-checked
- Real-world gains: 10% improvement standalone; 85% combined with incremental + upgrades

**Benchmark evidence:**

- One team cut build times from 14 seconds to 2 seconds by combining `skipLibCheck: true` with `incremental: true` and TypeScript 5.x
- Projects with heavy third-party usage see larger gains
- The benefit scales with the number and complexity of `.d.ts` files

**Why skipLibCheck is safe:**

1. **Published packages are tested**: Library authors already validated their types
2. **Your code is still checked**: All `.ts` files are fully type-checked
3. **Errors you care about surface**: Type mismatches between your code and libraries still error
4. **It's the default for many tools**: Create React App, Next.js, Vite all use `skipLibCheck: true`

**Incorrect (full lib checking):**

```json
{
  "compilerOptions": {
    "skipLibCheck": false
  }
}
```

TypeScript checks every `.d.ts` file, including:

- `node_modules/@types/**/index.d.ts`
- `node_modules/library/dist/*.d.ts`
- Your own `types/*.d.ts`

**Correct (skip lib checking):**

```json
{
  "compilerOptions": {
    "skipLibCheck": true
  }
}
```

**When NOT to apply:**

- **Publishing a library**: Your `.d.ts` files should be checked before publishing
- **Debugging type conflicts**: Temporarily disable to find issues in declaration files
- **Strict environments**: Some compliance requirements may need full checking
- **After adding new dependencies**: Check once, then re-enable

**What skipLibCheck actually skips:**

```typescript
// node_modules/some-lib/index.d.ts
export function doThing(x: string): number; // Not checked

// node_modules/@types/lodash/index.d.ts
declare function debounce<T extends (...args: any) => any>(
  func: T,
  wait?: number,
): DebouncedFunc<T>; // Not checked

// src/app.ts
import { doThing } from "some-lib";
doThing(123); // CHECKED! Type error: number not assignable to string
```

Your code is always checked. The library declarations are trusted.

**Common mistakes:**

- **Thinking skipLibCheck skips your .d.ts files**:

  ```typescript
  // src/types.d.ts - STILL CHECKED if in your project
  // node_modules/**/*.d.ts - SKIPPED
  ```

  Wait, that's not quite right. Let me clarify:

  ```typescript
  // skipLibCheck: true skips ALL .d.ts files, including:
  // - node_modules/**/*.d.ts
  // - Your own types/*.d.ts
  // - Any .d.ts anywhere

  // Your .ts files are ALWAYS checked
  ```

- **Relying on skipLibCheck to hide real problems**:

  ```typescript
  // If you have conflicting types between libraries,
  // skipLibCheck hides the conflict but it may surface at runtime

  // Better: fix the conflict, then use skipLibCheck
  ```

- **Forgetting to check before publishing**:

  ```json
  // package.json - library publishing
  {
    "scripts": {
      "build": "tsc",
      "prepublish": "tsc --skipLibCheck false"
    }
  }
  ```

**skipDefaultLibCheck alternative:**

```json
{
  "compilerOptions": {
    "skipDefaultLibCheck": true
  }
}
```

This only skips checking TypeScript's built-in `lib.*.d.ts` files (like `lib.dom.d.ts`), not third-party `.d.ts` files. Less aggressive than `skipLibCheck`.

**Recommended configuration:**

```json
{
  "compilerOptions": {
    "skipLibCheck": true,
    "strict": true
  }
}
```

Strict mode for your code, skip checking library code.

**How to diagnose .d.ts checking overhead:**

```bash
# See how many .d.ts files are being processed
tsc --listFiles | grep "\.d\.ts" | wc -l

# Compare check time with and without skipLibCheck
time tsc --skipLibCheck false --noEmit
time tsc --skipLibCheck true --noEmit

# See which .d.ts files are largest (most checking work)
find node_modules -name "*.d.ts" -exec wc -l {} + | sort -n | tail -20
```

**When declaration file errors matter:**

```bash
# Turn off skipLibCheck to find issues
tsc --skipLibCheck false 2>&1 | head -50

# Common issues you might find:
# - Duplicate identifier errors between @types packages
# - Version mismatches between related packages
# - Conflicting global augmentations
```

**Framework defaults:**

| Framework        | skipLibCheck Default | Why                       |
| ---------------- | -------------------- | ------------------------- |
| Next.js          | `true`               | Performance, library-safe |
| Create React App | `true`               | Performance               |
| Vite             | `true`               | Fast dev experience       |
| Remix            | `true`               | Performance               |
| Angular          | `true`               | Performance               |
| NestJS           | `true`               | Performance               |

**References:**

- [TypeScript skipLibCheck Option](https://www.typescriptlang.org/tsconfig/skipLibCheck.html)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
- [Total TypeScript - skipLibCheck explained](https://www.totaltypescript.com/workshops/typescript-pro-essentials/types-you-don't-control/tsconfig-options-and-declaration-files/solution)
