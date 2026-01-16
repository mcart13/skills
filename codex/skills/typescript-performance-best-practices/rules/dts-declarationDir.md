---
title: Use declarationDir for Outputs
impact: MEDIUM
impactDescription: Organizes .d.ts output; simplifies packaging and avoids source pollution
tags: dts, typescript, performance, declarationDir, declaration, output
---

## Use declarationDir for Outputs

The `declarationDir` option specifies a separate output directory for `.d.ts` files. This keeps declaration files organized, separate from source code, and makes packaging libraries simpler.

**Impact:**

- Without declarationDir: `.d.ts` files land alongside `.js` in outDir, or next to sources
- With declarationDir: All `.d.ts` files go to a dedicated folder
- Benefit: Cleaner output structure, easier to package and publish

**Why use declarationDir:**

1. **Clean separation**: Types in one folder, JS in another
2. **Package exports**: Easy to configure package.json `types` field
3. **Source isolation**: Keep `.d.ts` files out of source directories
4. **Selective publishing**: Can include only types folder if needed

**Incorrect (mixed output):**

```json
{
  "compilerOptions": {
    "declaration": true,
    "outDir": "./dist"
  }
}
```

Result:

```
dist/
├── index.js
├── index.d.ts      # Mixed with JS
├── utils.js
├── utils.d.ts      # Mixed with JS
└── ...
```

**Correct (declarationDir set):**

```json
{
  "compilerOptions": {
    "declaration": true,
    "outDir": "./dist",
    "declarationDir": "./dist/types"
  }
}
```

Result:

```
dist/
├── index.js
├── utils.js
└── types/
    ├── index.d.ts  # Organized!
    └── utils.d.ts
```

**When NOT to apply:**

- Small projects where organization doesn't matter
- When consuming tools expect `.d.ts` alongside `.js`
- Single-file outputs where separation is overkill
- When using bundler that handles all output

**Common directory structures:**

```
# Pattern 1: Types in dist/types
dist/
├── index.js
├── index.cjs
└── types/
    └── index.d.ts

# Pattern 2: Parallel dist-types folder
dist/
├── index.js
└── index.cjs
dist-types/
└── index.d.ts

# Pattern 3: Types at package root (less common)
types/
└── index.d.ts
dist/
└── index.js
```

**Package.json configuration:**

```json
{
  "name": "@org/package",
  "main": "./dist/index.js",
  "module": "./dist/index.mjs",
  "types": "./dist/types/index.d.ts",
  "exports": {
    ".": {
      "types": "./dist/types/index.d.ts",
      "import": "./dist/index.mjs",
      "require": "./dist/index.js"
    }
  }
}
```

**Common mistakes:**

- **declarationDir outside outDir with composite**:

  ```json
  // BAD with composite: true
  {
    "compilerOptions": {
      "composite": true,
      "outDir": "./dist",
      "declarationDir": "../types"  // Outside rootDir
    }
  }
  // Error: Cannot write file outside of rootDir

  // GOOD: Keep declarationDir inside outDir
  {
    "compilerOptions": {
      "composite": true,
      "outDir": "./dist",
      "declarationDir": "./dist/types"
    }
  }
  ```

- **Forgetting to update package.json types**:

  ```json
  // BAD: types points to wrong location
  {
    "types": "./dist/index.d.ts"
  }

  // GOOD: types matches declarationDir
  {
    "types": "./dist/types/index.d.ts"
  }
  ```

- **Using with emitDeclarationOnly but no outDir**:

  ```json
  // BAD: .d.ts files land in source directory
  {
    "declaration": true,
    "emitDeclarationOnly": true
  }

  // GOOD: Specify where declarations go
  {
    "declaration": true,
    "emitDeclarationOnly": true,
    "declarationDir": "./dist/types"
  }
  ```

**Project references consideration:**

With project references, each project can have its own declarationDir:

```json
// packages/core/tsconfig.json
{
  "compilerOptions": {
    "composite": true,
    "declaration": true,
    "declarationDir": "./dist/types"
  }
}

// packages/app/tsconfig.json
{
  "compilerOptions": {
    "composite": true,
    "declaration": true,
    "declarationDir": "./dist/types"
  },
  "references": [
    { "path": "../core" }
  ]
}
```

**How to verify output structure:**

```bash
# See what files are emitted
tsc --listEmittedFiles

# Check declaration output location
tsc --listEmittedFiles | grep ".d.ts"

# Verify types are accessible
cat dist/types/index.d.ts
```

**Publishing checklist:**

```json
// package.json
{
  "files": [
    "dist" // Include entire dist (has types subdirectory)
  ],
  // OR be explicit
  "files": ["dist/index.js", "dist/types"]
}
```

**References:**

- [TypeScript declarationDir Option](https://www.typescriptlang.org/tsconfig/declarationDir.html)
- [TypeScript declaration Option](https://www.typescriptlang.org/tsconfig/declaration.html)
