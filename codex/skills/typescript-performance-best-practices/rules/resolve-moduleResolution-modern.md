---
title: Use Modern moduleResolution
impact: HIGH
impactDescription: Classic mode does extra disk I/O and fails on modern package.json exports
tags: resolve, typescript, performance, moduleResolution, nodenext, bundler
---

## Use Modern moduleResolution

Modern resolution modes (`nodenext`, `bundler`) align with how Node.js and bundlers actually resolve modules. They support package.json `exports`/`imports` fields and avoid the wasteful fallback searches of legacy modes.

**Impact:**

- Classic mode: Searches multiple locations per import, ignores package.json exports
- Node mode (legacy): Doesn't understand ESM/CJS duality or conditional exports
- Modern modes: Direct resolution via package.json exports, fewer disk lookups

**Why legacy modes are slower:**

1. **Classic mode** searches sibling directories and ancestor directories looking for `.ts` files
2. **Node (legacy)** doesn't understand package.json `exports`, falls back to index file probing
3. **Modern modes** consult exports field directly, reducing I/O operations
4. Package.json `exports` provides explicit mappings—no guessing needed

**Incorrect (classic resolution):**

```json
{
  "compilerOptions": {
    "moduleResolution": "classic"
  }
}
```

Classic mode was designed for AMD/RequireJS and searches in patterns no modern tool uses.

**Incorrect (legacy node resolution):**

```json
{
  "compilerOptions": {
    "moduleResolution": "node"
  }
}
```

The legacy "node" mode doesn't understand:

- package.json `exports` field
- Conditional exports (`import` vs `require`)
- Self-referencing package imports

**Correct (for Node.js runtime):**

```json
{
  "compilerOptions": {
    "module": "nodenext",
    "moduleResolution": "nodenext"
  }
}
```

Use `nodenext` when:

- Code runs directly in Node.js (not bundled)
- Publishing libraries (ensures compatibility)
- Using ESM with `.js` extensions in imports

**Correct (for bundled applications):**

```json
{
  "compilerOptions": {
    "module": "esnext",
    "moduleResolution": "bundler"
  }
}
```

Use `bundler` when:

- Using Vite, Webpack, esbuild, Parcel
- You don't want to add `.js` extensions to imports
- The bundler handles all module resolution at build time

**When NOT to apply:**

- Maintaining legacy codebases that genuinely use AMD
- Specific toolchain requirements (some old test runners)
- Gradual migration where changing resolution breaks too much at once

**Resolution mode comparison:**

| Mode       | exports/imports | Extension Required | Conditional Exports | Use Case                   |
| ---------- | --------------- | ------------------ | ------------------- | -------------------------- |
| `classic`  | No              | No                 | No                  | Legacy AMD only            |
| `node`     | No              | No                 | No                  | Legacy CJS                 |
| `node16`   | Yes             | Yes (.js)          | Yes                 | Node.js direct execution   |
| `nodenext` | Yes             | Yes (.js)          | Yes                 | Node.js (tracks latest)    |
| `bundler`  | Yes             | No                 | Yes                 | Vite/Webpack/esbuild/Turbo |

**Common mistakes:**

- **Mismatching module and moduleResolution**:

  ```json
  // BAD: Incompatible combination
  {
    "module": "esnext",
    "moduleResolution": "nodenext"
  }

  // GOOD: Matching combinations
  {
    "module": "nodenext",
    "moduleResolution": "nodenext"
  }
  // OR
  {
    "module": "esnext",
    "moduleResolution": "bundler"
  }
  ```

- **Using node16 but expecting extensionless imports**:

  ```typescript
  // With moduleResolution: "node16"
  import { foo } from "./utils"; // Error! Needs extension

  import { foo } from "./utils.js"; // Correct (even for .ts source)
  ```

- **Using bundler mode for a library published to npm**:

  ```json
  // BAD: Library consumers using Node.js will fail
  {
    "moduleResolution": "bundler"
  }

  // GOOD: Libraries should use nodenext
  {
    "moduleResolution": "nodenext"
  }
  ```

**How to diagnose resolution issues:**

```bash
# Trace resolution for specific imports
tsc --traceResolution > resolution.txt 2>&1
grep "Resolution for module" resolution.txt | head -20

# Look for failed lookups indicating wrong mode
grep "Failed" resolution.txt | head -10

# Check if exports field is being respected
grep "package.json.*exports" resolution.txt

# See total file I/O (includes resolution)
tsc --extendedDiagnostics 2>&1 | grep "I/O"
```

**Framework-specific settings:**

```json
// Next.js / Remix (bundled)
{
  "module": "esnext",
  "moduleResolution": "bundler"
}

// Node.js library / CLI tool
{
  "module": "nodenext",
  "moduleResolution": "nodenext"
}

// Universal library (published to npm)
{
  "module": "nodenext",
  "moduleResolution": "nodenext"
}
```

**Migration path from legacy:**

1. Set `moduleResolution: "bundler"` or `"nodenext"`
2. Fix any imports that relied on legacy resolution behavior
3. Update imports to include extensions if using `nodenext`
4. Verify package.json `exports` are correct in dependencies

**References:**

- [TypeScript moduleResolution Option](https://www.typescriptlang.org/tsconfig/moduleResolution.html)
- [Choosing Compiler Options Guide](https://www.typescriptlang.org/docs/handbook/modules/guides/choosing-compiler-options.html)
- [Is nodenext right for libraries?](https://blog.andrewbran.ch/is-nodenext-right-for-libraries-that-dont-target-node-js/)
