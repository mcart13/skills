---
title: Control Automatic Type Acquisition
impact: MEDIUM-HIGH
impactDescription: Prevents background @types downloads; reduces editor startup latency
tags: types, typescript, performance, typeAcquisition, JavaScript, ATA
---

## Control Automatic Type Acquisition

TypeScript's Automatic Type Acquisition (ATA) automatically downloads `@types` packages for JavaScript projects. While helpful for quick prototyping, it adds network latency, unpredictable downloads, and can include types you don't need. For TypeScript projects and controlled environments, disable or restrict ATA.

**Impact:**

- ATA enabled: Editor downloads @types packages on demand (network calls)
- ATA disabled: No automatic downloads, explicit type management
- Latency: Each ATA download adds 100ms-2s to editor responsiveness

**Why control ATA matters:**

1. **Editor startup**: ATA runs on project open, delaying language features
2. **Unpredictable behavior**: Different machines may get different types
3. **Network dependency**: Requires npm registry access
4. **Version conflicts**: Auto-acquired types may not match library versions

**When ATA is active:**

- JavaScript projects (no `.ts` files)
- `jsconfig.json` projects
- Editor environments (VS Code, WebStorm)
- Not active in `tsc` command-line compilation

**Incorrect (implicit type acquisition):**

```json
{
  "typeAcquisition": {}
}
```

Or no `typeAcquisition` field at all. ATA will:

- Scan your `package.json` dependencies
- Download `@types` packages for any without types
- Re-check periodically for updates

**Correct (typeAcquisition disabled):**

```json
{
  "typeAcquisition": {
    "enable": false
  }
}
```

Or for TypeScript projects, this is in `tsconfig.json`:

```json
{
  "compilerOptions": {},
  "typeAcquisition": {
    "enable": false
  }
}
```

**When NOT to apply:**

- JavaScript projects that benefit from IntelliSense
- Quick prototyping where explicit types are overkill
- Environments where you want zero-config type support
- Learning TypeScript with a JavaScript codebase

**Selective type acquisition:**

Instead of all-or-nothing, control which packages get ATA:

```json
{
  "typeAcquisition": {
    "enable": true,
    "include": ["jest", "node"],
    "exclude": ["express", "lodash"]
  }
}
```

This enables ATA but only for specific packages.

**Common mistakes:**

- **Disabling ATA in JavaScript projects without alternative**:

  ```json
  // BAD: No types at all
  {
    "typeAcquisition": { "enable": false }
  }

  // GOOD: Explicitly install needed types
  // npm install -D @types/node @types/jest
  ```

- **Not realizing ATA only affects editors**:

  ```bash
  # ATA doesn't affect tsc builds
  tsc --build  # Uses only installed types

  # ATA only affects:
  # - VS Code language service
  # - WebStorm TypeScript service
  # - Other editors with TS integration
  ```

- **Confusing ATA with @types in node_modules**:

  ```bash
  # Manually installed (not ATA)
  npm install -D @types/node

  # ATA downloads (to a different cache)
  # Typically: ~/.cache/typescript/*/node_modules/@types
  ```

**Differences: TypeScript vs JavaScript projects:**

```json
// TypeScript project (tsconfig.json)
// ATA is OFF by default - types come from node_modules
{
  "compilerOptions": {
    "strict": true
  }
}

// JavaScript project (jsconfig.json)
// ATA is ON by default - editor auto-downloads types
{
  "compilerOptions": {
    "checkJs": true
  }
}
```

**Where ATA stores types:**

```bash
# VS Code ATA cache (varies by OS)
# macOS: ~/Library/Caches/typescript
# Linux: ~/.cache/typescript
# Windows: %LOCALAPPDATA%\Microsoft\TypeScript

# Check what's been acquired
ls ~/.cache/typescript/*/node_modules/@types
```

**For CI/CD environments:**

```json
// Always disable ATA in CI - no network calls
{
  "typeAcquisition": {
    "enable": false
  }
}
```

CI should use explicitly installed types from `package.json`.

**How to diagnose ATA issues:**

```bash
# Check if ATA is running (VS Code)
# Command Palette: "TypeScript: Open TS Server Log"
# Look for: "Auto-type acquisition"

# See what types would be acquired
npx typesync  # Shows @types packages matching your deps

# Clear ATA cache (fixes stale types)
rm -rf ~/.cache/typescript
```

**Recommended setups:**

```json
// TypeScript project (explicit types)
{
  "compilerOptions": {
    "types": ["node", "jest"]
  },
  "typeAcquisition": {
    "enable": false
  }
}

// JavaScript project (controlled ATA)
{
  "compilerOptions": {
    "checkJs": true,
    "allowJs": true
  },
  "typeAcquisition": {
    "enable": true,
    "include": ["node"],
    "exclude": ["express"]
  }
}
```

**References:**

- [TypeScript typeAcquisition Option](https://www.typescriptlang.org/tsconfig/typeAcquisition.html)
- [TypeScript JavaScript Support](https://www.typescriptlang.org/docs/handbook/type-checking-javascript-files.html)
