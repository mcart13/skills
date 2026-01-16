---
title: Use bundler Resolution for Bundlers
impact: HIGH
impactDescription: Matches bundler behavior exactly; avoids extension errors and resolution mismatches
tags: resolve, typescript, performance, bundler, vite, webpack, esbuild
---

## Use bundler Resolution for Bundlers

When using Vite, Webpack, esbuild, Parcel, or other bundlers, use `moduleResolution: "bundler"`. This mode matches how bundlers actually resolve modules—supporting package.json exports without requiring file extensions.

**Impact:**

- Wrong mode: Resolution mismatches between TypeScript and bundler cause confusing errors
- Bundler mode: TypeScript resolution matches what the bundler does at build time
- Reduced friction: No need for `.js` extensions that bundlers don't require

**Why use bundler mode:**

1. **No extension requirement**: Unlike `nodenext`, you don't need `.js` extensions on relative imports
2. **package.json exports**: Respects the `exports` field for proper subpath resolution
3. **Bundler semantics**: Matches how Vite/Webpack/esbuild actually resolve imports
4. **Better DX**: Works with how most developers write bundled code

**Incorrect (node resolution for bundled app):**

```json
{
  "compilerOptions": {
    "moduleResolution": "node16"
  }
}
```

Problems:

- Requires `.js` extensions that bundlers don't need
- Resolution behavior differs from what bundler does
- Error messages about missing extensions

**Incorrect (legacy node resolution):**

```json
{
  "compilerOptions": {
    "moduleResolution": "node"
  }
}
```

Problems:

- Doesn't respect package.json `exports`
- May resolve to wrong entry point
- Missing modern package features

**Correct (bundler resolution):**

```json
{
  "compilerOptions": {
    "module": "esnext",
    "moduleResolution": "bundler"
  }
}
```

**When NOT to apply:**

- **Publishing a library to npm**: Use `nodenext` so your types work for all consumers
- **Running directly in Node.js**: Use `nodenext` to match Node's actual behavior
- **Building a CLI tool**: Use `nodenext` if it runs without bundling

**What bundler mode enables:**

```typescript
// Works with bundler mode (no extension needed)
import { utils } from "./utils";
import { Component } from "./Component";

// Package.json exports are respected
import { debounce } from "lodash-es"; // Uses exports field

// Subpath exports work
import { Button } from "@ui/components/button"; // If exports defines this path
```

**Common mistakes:**

- **Using bundler mode for Node.js code**:

  ```json
  // BAD: This code runs in Node.js, not a bundler
  // package.json
  {
    "type": "module",
    "scripts": {
      "start": "node dist/index.js"
    }
  }

  // tsconfig.json - WRONG
  {
    "moduleResolution": "bundler"
  }

  // CORRECT
  {
    "moduleResolution": "nodenext"
  }
  ```

- **Publishing library types with bundler mode**:

  ```json
  // BAD: Consumers using Node.js or different bundlers may have issues
  {
    "moduleResolution": "bundler"
  }

  // GOOD: Library types should use nodenext
  {
    "moduleResolution": "nodenext"
  }
  ```

- **Mixing with incompatible module setting**:

  ```json
  // BAD: module: "commonjs" with bundler resolution
  {
    "module": "commonjs",
    "moduleResolution": "bundler"
  }

  // GOOD: ESNext module with bundler
  {
    "module": "esnext",
    "moduleResolution": "bundler"
  }
  ```

**Framework recommendations:**

| Framework | moduleResolution | module   | Reason                    |
| --------- | ---------------- | -------- | ------------------------- |
| Vite      | bundler          | esnext   | Vite handles resolution   |
| Next.js   | bundler          | esnext   | Webpack/Turbopack handles |
| Remix     | bundler          | esnext   | esbuild handles           |
| Astro     | bundler          | esnext   | Vite-based                |
| Webpack   | bundler          | esnext   | Webpack resolves          |
| esbuild   | bundler          | esnext   | esbuild resolves          |
| Node CLI  | nodenext         | nodenext | Node.js resolves          |
| Library   | nodenext         | nodenext | Must work everywhere      |

**How bundler mode differs from nodenext:**

```typescript
// File: src/components/Button.ts

// With bundler mode:
import { styles } from "./Button.module.css"; // Works if bundler supports
import { Icon } from "./Icon"; // No extension needed

// With nodenext mode:
import { Icon } from "./Icon.js"; // Extension required
// CSS imports need special handling
```

**How to diagnose resolution issues:**

```bash
# See how TypeScript resolves modules
tsc --traceResolution > resolution.txt 2>&1

# Check if bundler semantics are being used
grep "bundler" resolution.txt

# Look for resolution failures
grep -i "failed\|not found" resolution.txt

# Verify package.json exports are respected
grep "exports" resolution.txt | head -10
```

**Verifying bundler and TypeScript agree:**

```bash
# Build with TypeScript
tsc --noEmit

# Build with bundler
vite build  # or: webpack, esbuild

# If TypeScript passes but bundler fails (or vice versa),
# there's a resolution mismatch
```

**References:**

- [TypeScript moduleResolution: bundler](https://www.typescriptlang.org/tsconfig/moduleResolution.html)
- [TypeScript 5.0 bundler mode announcement](https://devblogs.microsoft.com/typescript/announcing-typescript-5-0/#moduleresolution-bundler)
- [Module Resolution Reference](https://www.typescriptlang.org/docs/handbook/modules/reference.html)
