---
title: Respect package.json exports/imports
impact: HIGH
impactDescription: Direct path resolution via exports; eliminates index file probing and guesswork
tags: resolve, typescript, performance, exports, imports, package.json, resolution
---

## Respect package.json exports/imports

TypeScript 4.7+ can use package.json `exports` and `imports` fields for module resolution. These fields provide explicit, precise mappings that eliminate the guesswork and fallback searches of traditional resolution.

**Impact:**

- Without exports: TypeScript probes multiple paths (index.js, main, types, etc.)
- With exports: Direct mapping, single lookup, no probing
- Conditional exports: Correct resolution for ESM vs CJS, development vs production

**Why exports/imports are faster:**

1. **Explicit mapping**: No searching for index files or guessing entry points
2. **Single source of truth**: One place defines what paths are valid
3. **Conditional exports**: Right file for the right context without runtime checks
4. **Subpath exports**: Precise control over importable paths

**Incorrect (exports/imports disabled):**

```json
{
  "compilerOptions": {
    "resolvePackageJsonExports": false,
    "resolvePackageJsonImports": false
  }
}
```

Problems:

- Falls back to legacy main/types field resolution
- Doesn't benefit from conditional exports
- May resolve to wrong entry point (CJS instead of ESM)

**Correct (exports/imports enabled):**

```json
{
  "compilerOptions": {
    "moduleResolution": "bundler",
    "resolvePackageJsonExports": true,
    "resolvePackageJsonImports": true
  }
}
```

Note: These options are **enabled by default** with `moduleResolution: "nodenext"` or `"bundler"`.

**When NOT to apply:**

- Legacy packages that don't have exports fields
- Tooling that doesn't support exports (rare in 2024+)
- Specific compatibility requirements with older Node.js versions
- When debugging resolution issues (temporarily disable to test)

**How exports work in dependencies:**

```json
// node_modules/lodash-es/package.json
{
  "exports": {
    ".": {
      "import": "./lodash.js",
      "types": "./lodash.d.ts"
    },
    "./debounce": {
      "import": "./debounce.js",
      "types": "./debounce.d.ts"
    }
  }
}
```

```typescript
// TypeScript resolves via exports
import { debounce } from "lodash-es/debounce"; // Uses exports["./debounce"]
import _ from "lodash-es"; // Uses exports["."]
```

**How imports work in your code:**

```json
// Your package.json
{
  "imports": {
    "#utils/*": "./src/utils/*",
    "#components/*": "./src/components/*",
    "#config": {
      "development": "./config/dev.js",
      "production": "./config/prod.js"
    }
  }
}
```

```typescript
// TypeScript resolves via imports
import { formatDate } from "#utils/date";
import { Button } from "#components/Button";
import config from "#config"; // Resolves based on condition
```

**Common mistakes:**

- **Importing non-exported subpaths**:

  ```typescript
  // Package exports: { ".": "./index.js" }
  import { internal } from "package/internal"; // Error! Path not exported

  // Must use what's exported
  import { public } from "package"; // Works
  ```

- **Ignoring conditional exports**:

  ```json
  // Package with conditional exports
  {
    "exports": {
      ".": {
        "import": "./esm/index.js",
        "require": "./cjs/index.js",
        "types": "./types/index.d.ts"
      }
    }
  }

  // TypeScript with wrong module setting might pick CJS types
  {
    "module": "commonjs",
    "moduleResolution": "bundler"
  }
  ```

- **Not specifying types condition**:

  ```json
  // BAD: Types might not be found
  {
    "exports": {
      ".": "./index.js"
    }
  }

  // GOOD: Explicit types path
  {
    "exports": {
      ".": {
        "types": "./index.d.ts",
        "import": "./index.js",
        "require": "./index.cjs"
      }
    }
  }
  ```

**Package.json exports for your own package:**

```json
{
  "name": "@org/package",
  "type": "module",
  "exports": {
    ".": {
      "types": "./dist/index.d.ts",
      "import": "./dist/index.js"
    },
    "./utils": {
      "types": "./dist/utils/index.d.ts",
      "import": "./dist/utils/index.js"
    },
    "./package.json": "./package.json"
  }
}
```

**Subpath patterns (wildcards):**

```json
{
  "exports": {
    ".": "./dist/index.js",
    "./*": "./dist/*.js"
  }
}
```

```typescript
// Consumer can import any subpath
import { foo } from "@org/package/utils/foo"; // Resolves to dist/utils/foo.js
```

**How to diagnose exports resolution:**

```bash
# Trace resolution to see exports being used
tsc --traceResolution > resolution.txt 2>&1

# Look for exports field usage
grep "exports" resolution.txt | head -20

# Check if package.json is being read
grep "package.json" resolution.txt | head -10

# Verify correct entry point resolved
grep "resolved to" resolution.txt | head -10
```

**Testing exports locally:**

```bash
# Verify your package.json exports are valid
npx publint  # Checks for common issues
npx arethetypeswrong  # Checks type resolution

# Test resolution behavior
npx resolve-module "package/subpath"
```

**TypeScript 5.0+ improvements:**

- Better error messages when importing non-exported paths
- `resolvePackageJsonExports` works with `moduleResolution: "bundler"`
- Improved support for `typesVersions` fallback

**Migration from main/types to exports:**

```json
// Before (legacy)
{
  "main": "./dist/index.js",
  "types": "./dist/index.d.ts"
}

// After (modern)
{
  "exports": {
    ".": {
      "types": "./dist/index.d.ts",
      "import": "./dist/index.js",
      "require": "./dist/index.cjs"
    }
  },
  // Keep for backwards compatibility
  "main": "./dist/index.cjs",
  "types": "./dist/index.d.ts"
}
```

**References:**

- [TypeScript resolvePackageJsonExports](https://www.typescriptlang.org/tsconfig/resolvePackageJsonExports.html)
- [TypeScript resolvePackageJsonImports](https://www.typescriptlang.org/tsconfig/resolvePackageJsonImports.html)
- [Node.js Package Exports](https://nodejs.org/api/packages.html#exports)
- [Are The Types Wrong?](https://github.com/arethetypeswrong/arethetypeswrong.github.io)
