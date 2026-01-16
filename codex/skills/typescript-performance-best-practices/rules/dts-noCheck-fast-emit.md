---
title: Use --noCheck with isolatedDeclarations
impact: HIGH
impactDescription: Skips type-checking during emit; enables true parallel build phases
tags: dts, typescript, performance, noCheck, isolatedDeclarations, emit
---

## Use --noCheck with isolatedDeclarations

TypeScript 5.6 exposed the `--noCheck` flag, which skips type-checking while still emitting output. Combined with `isolatedDeclarations`, this enables extremely fast `.d.ts` generation during development iteration, with type-checking as a separate (parallelizable) step.

**Impact:**

- Normal emit: Type-check + emit (sequential)
- With --noCheck: Emit only (very fast), type-check separately (can be parallel)
- Speed: Declaration emit drops to milliseconds; type-check runs in parallel

**Why --noCheck + isolatedDeclarations matters:**

1. **Decoupled phases**: Emit doesn't wait for type-checking
2. **Faster iteration**: See declaration output immediately
3. **Parallel CI**: Run `tsc --noCheck` and `tsc --noEmit` simultaneously
4. **Monorepo benefit**: Downstream projects can start building before upstream finishes type-checking

**Incorrect (full typecheck for emit):**

```bash
# Sequential: type-check then emit
tsc --declaration --emitDeclarationOnly
# Takes: type-check time + emit time
```

**Correct (noCheck emit):**

```bash
# Fast emit without type-checking
tsc --declaration --emitDeclarationOnly --noCheck

# Type-check separately (can run in parallel)
tsc --noEmit
```

**Requirements for --noCheck:**

1. `isolatedDeclarations: true` must be enabled
2. All exports must have explicit type annotations
3. TypeScript 5.6 or later

**Incorrect (noCheck without isolatedDeclarations):**

```json
// BAD: noCheck without isolatedDeclarations may emit incorrect .d.ts
{
  "compilerOptions": {
    "declaration": true
  }
}
```

```bash
tsc --noCheck  # May generate wrong declarations!
```

**Correct (noCheck with isolatedDeclarations):**

```json
{
  "compilerOptions": {
    "declaration": true,
    "isolatedDeclarations": true
  }
}
```

```bash
tsc --declaration --emitDeclarationOnly --noCheck  # Safe!
```

**When NOT to apply:**

- Without isolatedDeclarations enabled
- When you need type errors to block emit
- In environments where type safety gates deployment
- During initial development when rapid type feedback is needed

**Build pipeline patterns:**

```bash
# Pattern 1: Parallel emit and check
tsc --declaration --emitDeclarationOnly --noCheck &
tsc --noEmit &
wait
# Both finish faster than sequential

# Pattern 2: Fast dev build, thorough CI
# dev script
tsc --declaration --emitDeclarationOnly --noCheck

# ci script
tsc --declaration --emitDeclarationOnly --noCheck
tsc --noEmit  # Fail build if type errors

# Pattern 3: Monorepo parallel
# Each package emits declarations immediately
pnpm -r exec tsc --declaration --emitDeclarationOnly --noCheck
# Then type-check all
pnpm -r exec tsc --noEmit
```

**Common mistakes:**

- **Using noCheck in production CI without separate type-check**:

  ```yaml
  # BAD: No type-checking at all
  - run: tsc --noCheck --outDir dist

  # GOOD: Emit fast, then verify types
  - run: tsc --emitDeclarationOnly --noCheck
  - run: tsc --noEmit # Fail on type errors
  ```

- **Forgetting noCheck requires isolatedDeclarations**:

  ```typescript
  // Without isolatedDeclarations:
  export function process() {
    return complexInference(); // Type unknown to noCheck emit!
  }

  // Generated .d.ts might be wrong:
  // export declare function process(): any;  // Lost type info!
  ```

- **Not parallelizing in CI**:

  ```yaml
  # BAD: Sequential
  - run: tsc --noCheck --emitDeclarationOnly
  - run: tsc --noEmit

  # GOOD: Parallel
  - run: |
      tsc --noCheck --emitDeclarationOnly &
      tsc --noEmit &
      wait
  ```

**How noCheck changes build time:**

| Phase       | Without noCheck | With noCheck     |
| ----------- | --------------- | ---------------- |
| Type-check  | Part of emit    | Separate         |
| Emit        | After check     | Immediate        |
| Total (seq) | Check + Emit    | Check + Emit     |
| Total (par) | Check + Emit    | max(Check, Emit) |

The win comes from parallelization.

**TypeScript 5.6+ API:**

```typescript
import { transpileDeclaration } from "typescript";

// Generate single file's .d.ts without type-checking
const result = transpileDeclaration(sourceCode, {
  fileName: "module.ts",
  compilerOptions: {
    isolatedDeclarations: true,
  },
});
```

This API powers parallel declaration emit in build tools.

**How to verify noCheck is working:**

```bash
# Time comparison
time tsc --declaration --emitDeclarationOnly
time tsc --declaration --emitDeclarationOnly --noCheck

# noCheck should be significantly faster
# (the difference is the type-checking time)
```

**Package.json scripts:**

```json
{
  "scripts": {
    "build:types": "tsc --declaration --emitDeclarationOnly --noCheck",
    "build:js": "esbuild src/index.ts --outdir=dist",
    "typecheck": "tsc --noEmit",
    "build": "npm-run-all --parallel build:types build:js",
    "ci": "npm-run-all --parallel build:types build:js typecheck"
  }
}
```

**References:**

- [TypeScript 5.6 Release Notes](https://devblogs.microsoft.com/typescript/announcing-typescript-5-6/)
- [TypeScript isolatedDeclarations Option](https://www.typescriptlang.org/tsconfig/isolatedDeclarations.html)
- [transpileDeclaration API](https://github.com/microsoft/TypeScript/issues/47947)
