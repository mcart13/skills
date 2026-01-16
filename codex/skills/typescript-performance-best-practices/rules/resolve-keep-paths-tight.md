---
title: Keep paths Mappings Tight
impact: HIGH
impactDescription: Wildcards add resolution overhead per import; scoped prefixes enable instant matching
tags: resolve, typescript, performance, paths, aliases, resolution
---

## Keep paths Mappings Tight

TypeScript's `paths` option creates module aliases, but overly broad patterns (especially catch-all wildcards) increase resolution work. Each import must be checked against all path patterns, and wildcards can accidentally shadow real packages.

**Impact:**

- Catch-all `*` patterns: Every import checked against paths, potential package shadowing
- Scoped prefixes (`@app/*`): Quick prefix check, no ambiguity with npm packages
- Resolution overhead compounds: N imports × M path patterns = significant I/O in large codebases

**Why scoped paths are faster:**

1. **Prefix matching is O(1)**: Check if import starts with `@app/` is instant
2. **Catch-all is O(n)**: Must check every pattern, then fall back to node_modules
3. **No ambiguity**: `@app/utils` clearly isn't an npm package
4. **Tooling support**: Build tools can optimize prefixed paths better

**Incorrect (catch-all paths):**

```json
{
  "compilerOptions": {
    "baseUrl": ".",
    "paths": {
      "*": ["src/*"]
    }
  }
}
```

Problems:

- Every import like `lodash` first checks `src/lodash` before node_modules
- Can accidentally shadow npm packages if you have matching files
- Adds resolution overhead to every single import

**Incorrect (too many broad patterns):**

```json
{
  "compilerOptions": {
    "baseUrl": ".",
    "paths": {
      "components/*": ["src/components/*"],
      "utils/*": ["src/utils/*"],
      "hooks/*": ["src/hooks/*"],
      "services/*": ["src/services/*"],
      "types/*": ["src/types/*"]
    }
  }
}
```

Problems:

- No visual distinction from npm packages
- Easy to confuse `utils/foo` with an npm package named `utils`
- Multiple patterns to check per import

**Correct (scoped paths):**

```json
{
  "compilerOptions": {
    "baseUrl": ".",
    "paths": {
      "@/*": ["src/*"]
    }
  }
}
```

Or with more specific scopes:

```json
{
  "compilerOptions": {
    "baseUrl": ".",
    "paths": {
      "@app/*": ["src/*"],
      "@shared/*": ["packages/shared/src/*"]
    }
  }
}
```

**When NOT to apply:**

- Single small project where resolution overhead is negligible
- Migrating legacy codebase incrementally (keep old patterns temporarily)
- When build tool requires specific path patterns
- Monorepo workspace aliases that are already scoped

**Path pattern complexity guide:**

| Pattern          | Resolution Cost | Risk             | Recommendation      |
| ---------------- | --------------- | ---------------- | ------------------- |
| `*`              | High            | Shadows packages | Avoid               |
| `foo/*`          | Medium          | Confusing        | Use scoped instead  |
| `@app/*`         | Low             | None             | Recommended         |
| `@org/package/*` | Low             | None             | Great for monorepos |
| `~/\*`           | Low             | None             | Common convention   |

**Common mistakes:**

- **Not configuring build tool to match**:

  ```json
  // tsconfig.json
  {
    "paths": { "@app/*": ["src/*"] }
  }

  // vite.config.ts - MUST match!
  export default {
    resolve: {
      alias: {
        "@app": path.resolve(__dirname, "src"),
      },
    },
  };
  ```

- **Forgetting baseUrl is prepended**:

  ```json
  // With baseUrl: "."
  // paths: { "@app/*": ["src/*"] }
  // Resolves @app/foo to ./src/foo (relative to project root)

  // With baseUrl: "./src"
  // paths: { "@app/*": ["*"] }
  // Resolves @app/foo to ./src/foo (same result, different config)
  ```

- **Creating circular alias patterns**:

  ```json
  // BAD: Can cause infinite resolution loops in some tools
  {
    "paths": {
      "@a/*": ["packages/a/src/*"],
      "@b/*": ["packages/b/src/*"]
    }
  }
  // Where @a imports @b and @b imports @a

  // GOOD: Use workspace protocol in monorepos instead
  // package.json
  {
    "dependencies": {
      "@org/a": "workspace:*",
      "@org/b": "workspace:*"
    }
  }
  ```

**Monorepo path patterns:**

```json
// Root tsconfig.json
{
  "compilerOptions": {
    "baseUrl": ".",
    "paths": {
      "@org/shared/*": ["packages/shared/src/*"],
      "@org/ui/*": ["packages/ui/src/*"]
    }
  }
}
```

**How to diagnose path resolution issues:**

```bash
# Trace resolution to see paths being checked
tsc --traceResolution > resolution.txt 2>&1

# Look for your path patterns
grep "@app" resolution.txt | head -20

# See if paths are resolving correctly
grep "Module name '@app" resolution.txt

# Find imports falling through to node_modules
grep "Loading module .* from 'node_modules'" resolution.txt

# Check resolution time (I/O Read includes path lookups)
tsc --extendedDiagnostics 2>&1 | grep "I/O"
```

**Build tool configuration examples:**

```javascript
// vite.config.ts
import { defineConfig } from "vite";
import path from "path";

export default defineConfig({
  resolve: {
    alias: {
      "@app": path.resolve(__dirname, "./src"),
      "@shared": path.resolve(__dirname, "./packages/shared/src"),
    },
  },
});
```

```javascript
// webpack.config.js
module.exports = {
  resolve: {
    alias: {
      "@app": path.resolve(__dirname, "src"),
    },
  },
};
```

```javascript
// jest.config.js
module.exports = {
  moduleNameMapper: {
    "^@app/(.*)$": "<rootDir>/src/$1",
  },
};
```

**Modern alternative - package.json imports:**

TypeScript 4.7+ with `nodenext`/`bundler` resolution supports package.json `imports`:

```json
// package.json
{
  "imports": {
    "#app/*": "./src/*",
    "#shared/*": "./packages/shared/src/*"
  }
}
```

```typescript
// No tsconfig paths needed!
import { utils } from "#app/utils";
```

This is the standard Node.js way and works without any build tool configuration.

**References:**

- [TypeScript paths Option](https://www.typescriptlang.org/tsconfig/paths.html)
- [TypeScript baseUrl Option](https://www.typescriptlang.org/tsconfig/baseUrl.html)
- [Package.json imports field](https://nodejs.org/api/packages.html#subpath-imports)
