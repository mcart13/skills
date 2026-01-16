---
title: Disable Filename-Based Type Acquisition
impact: MEDIUM
impactDescription: Prevents ATA from guessing @types based on import names; reduces false downloads
tags: types, typescript, performance, typeAcquisition, ATA, filename-based
---

## Disable Filename-Based Type Acquisition

When Automatic Type Acquisition (ATA) is enabled, TypeScript can infer which `@types` packages to download based on import statements and filename patterns. This can lead to unwanted downloads for private packages, local modules, or packages that don't have DefinitelyTyped types. Disable filename-based acquisition to prevent these false positives.

**Impact:**

- Filename-based ATA on: Downloads @types for any import that might match
- Filename-based ATA off: Only downloads @types for packages in `package.json`
- Reduction: Fewer unnecessary network requests and cache entries

**Why disable filename-based acquisition:**

1. **Private packages**: `import { util } from "@myorg/util"` triggers search for `@types/myorg__util`
2. **Local modules**: `import "./config"` might trigger search for `@types/config`
3. **Wasted requests**: npm registry calls for non-existent packages
4. **False positives**: May download wrong types for similarly-named packages

**Incorrect (filename-based acquisition on):**

```json
{
  "typeAcquisition": {
    "enable": true
  }
}
```

With this config, importing `@company/api` triggers a search for `@types/company__api`.

**Correct (filename-based acquisition off):**

```json
{
  "typeAcquisition": {
    "enable": true,
    "disableFilenameBasedTypeAcquisition": true
  }
}
```

Now ATA only looks at `package.json` dependencies, not import statements.

**When NOT to apply:**

- Quick prototyping with many untyped imports
- When you want maximum IntelliSense coverage automatically
- Small JavaScript projects with few dependencies
- When you're not using private packages or unusual import patterns

**How filename-based acquisition works:**

```typescript
// File: app.js
import express from "express"; // ATA: search for @types/express ✓
import { config } from "./config"; // ATA: might search for @types/config ✗
import { api } from "@mycompany/api"; // ATA: search for @types/mycompany__api ✗
import Chart from "chart.js"; // ATA: search for @types/chart.js ✓
```

With `disableFilenameBasedTypeAcquisition: true`, only the packages actually listed in `package.json` trigger ATA.

**Common mistakes:**

- **Forgetting this option only matters when ATA is enabled**:

  ```json
  // This setting has no effect when ATA is disabled
  {
    "typeAcquisition": {
      "enable": false,
      "disableFilenameBasedTypeAcquisition": true // Ignored
    }
  }
  ```

- **Not understanding the scope**:

  ```typescript
  // Filename-based acquisition ONLY affects:
  // - Dynamic imports: import("lodash")
  // - Regular imports: import lodash from "lodash"
  // - Triple-slash references: /// <reference types="lodash" />

  // It does NOT affect:
  // - package.json dependency scanning
  // - Explicit typeAcquisition.include
  ```

**Recommended configurations:**

```json
// JavaScript project with private packages
{
  "compilerOptions": {
    "checkJs": true
  },
  "typeAcquisition": {
    "enable": true,
    "disableFilenameBasedTypeAcquisition": true,
    "include": ["node", "jest"]
  }
}

// JavaScript project - maximum control
{
  "typeAcquisition": {
    "enable": true,
    "disableFilenameBasedTypeAcquisition": true,
    "include": ["node", "express", "jest"],
    "exclude": []
  }
}
```

**How ATA resolves package names:**

| Import Statement      | @types Package Searched |
| --------------------- | ----------------------- |
| `import "lodash"`     | `@types/lodash`         |
| `import "@org/pkg"`   | `@types/org__pkg`       |
| `import "chart.js"`   | `@types/chart.js`       |
| `import "@scope/a-b"` | `@types/scope__a-b`     |

The scoped package naming convention uses `__` (double underscore) for scopes.

**Troubleshooting ATA requests:**

```bash
# Check VS Code TS Server log
# Command Palette: "TypeScript: Open TS Server Log"
# Search for: "Trying to load typings"

# See what ATA is trying to download
grep -i "type acquisition" /path/to/tsserver.log

# Clear ATA cache to reset
rm -rf ~/.cache/typescript/*/node_modules/@types
```

**Alternative: Fully explicit types:**

Instead of relying on ATA at all:

```bash
# Use typesync to find @types packages for your deps
npx typesync

# Install them explicitly
npm install -D @types/lodash @types/express @types/jest

# Then disable ATA entirely
```

```json
{
  "typeAcquisition": {
    "enable": false
  }
}
```

This is the most predictable approach for TypeScript projects.

**References:**

- [TypeScript disableFilenameBasedTypeAcquisition](https://www.typescriptlang.org/tsconfig/disableFilenameBasedTypeAcquisition.html)
- [TypeScript typeAcquisition](https://www.typescriptlang.org/tsconfig/typeAcquisition.html)
