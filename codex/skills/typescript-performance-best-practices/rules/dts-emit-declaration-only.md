---
title: Emit Declarations Only When Needed
impact: MEDIUM-HIGH
impactDescription: Skips JS emit entirely; useful when bundler handles JavaScript output
tags: dts, typescript, performance, emitDeclarationOnly, declaration, bundler
---

## Emit Declarations Only When Needed

When using a bundler (Vite, esbuild, webpack) for JavaScript output, TypeScript doesn't need to emit `.js` files. Use `emitDeclarationOnly` to generate only `.d.ts` files, letting the faster bundler handle JavaScript transpilation.

**Impact:**

- Full emit: TypeScript generates both `.js` and `.d.ts` files
- Declaration only: TypeScript generates only `.d.ts` files
- Speed gain: Eliminates JavaScript emit phase; bundlers are 10-100x faster for JS transpilation

**Why use emitDeclarationOnly:**

1. **Bundlers are faster**: esbuild/swc transpile JS 10-100x faster than tsc
2. **Avoid duplicate work**: No need for TypeScript to generate JS that bundler overwrites
3. **Cleaner build**: TypeScript focuses on types, bundler focuses on output
4. **Parallel workflows**: Type-checking can run alongside bundler

**Incorrect (full JS emit with bundler):**

```json
{
  "compilerOptions": {
    "declaration": true,
    "outDir": "./dist"
  }
}
```

TypeScript emits both `.js` and `.d.ts`, but your bundler ignores the `.js` files.

**Correct (declaration-only emit):**

```json
{
  "compilerOptions": {
    "declaration": true,
    "emitDeclarationOnly": true,
    "declarationDir": "./dist/types"
  }
}
```

Now TypeScript only generates `.d.ts` files. Your bundler handles JavaScript.

**When NOT to apply:**

- Using tsc as your only build tool (no bundler)
- Server-side Node.js without bundling step
- When you need TypeScript's JavaScript output
- Building libraries that ship TypeScript-compiled JS

**Common build setups:**

```json
// Vite/Remix/Next.js project
{
  "compilerOptions": {
    "noEmit": true  // Bundler handles everything
  }
}

// Library with bundler for JS, tsc for types
{
  "compilerOptions": {
    "declaration": true,
    "emitDeclarationOnly": true,
    "declarationDir": "./dist/types"
  }
}

// Node.js without bundler
{
  "compilerOptions": {
    "declaration": true,
    "outDir": "./dist"
  }
}
```

**Build pipeline patterns:**

```bash
# Parallel: types and JS built simultaneously
tsc --emitDeclarationOnly &
esbuild src/index.ts --outdir=dist &
wait

# Sequential: bundler first, then types
esbuild src/index.ts --outdir=dist
tsc --emitDeclarationOnly
```

**Common mistakes:**

- **Confusing noEmit and emitDeclarationOnly**:

  ```json
  // noEmit: true - Emit NOTHING (pure type-checking)
  // emitDeclarationOnly: true - Emit .d.ts files only

  // For type-checking in dev mode
  { "noEmit": true }

  // For building library types
  { "declaration": true, "emitDeclarationOnly": true }
  ```

- **Forgetting declaration: true**:

  ```json
  // BAD: emitDeclarationOnly requires declaration
  {
    "emitDeclarationOnly": true
  }
  // Error: Option 'emitDeclarationOnly' cannot be specified without 'declaration'

  // GOOD: Both options together
  {
    "declaration": true,
    "emitDeclarationOnly": true
  }
  ```

- **Not setting declarationDir**:

  ```json
  // BAD: .d.ts files alongside source
  {
    "declaration": true,
    "emitDeclarationOnly": true
  }

  // GOOD: .d.ts files in dist/types
  {
    "declaration": true,
    "emitDeclarationOnly": true,
    "declarationDir": "./dist/types"
  }
  ```

**Package.json types field:**

```json
{
  "name": "@org/package",
  "main": "./dist/index.js",
  "types": "./dist/types/index.d.ts",
  "exports": {
    ".": {
      "types": "./dist/types/index.d.ts",
      "import": "./dist/index.js"
    }
  }
}
```

**How to diagnose emit performance:**

```bash
# Compare full emit vs declaration only
time tsc --declaration --outDir dist
time tsc --declaration --emitDeclarationOnly --outDir dist

# See what files would be emitted
tsc --declaration --emitDeclarationOnly --listEmittedFiles

# Check emit time in extended diagnostics
tsc --extendedDiagnostics 2>&1 | grep "Emit time"
```

**Combining with incremental:**

```json
{
  "compilerOptions": {
    "declaration": true,
    "emitDeclarationOnly": true,
    "declarationDir": "./dist/types",
    "incremental": true,
    "tsBuildInfoFile": "./node_modules/.cache/tsc/types.tsbuildinfo"
  }
}
```

Incremental builds skip unchanged files, further reducing declaration emit time.

**References:**

- [TypeScript emitDeclarationOnly Option](https://www.typescriptlang.org/tsconfig/emitDeclarationOnly.html)
- [TypeScript declaration Option](https://www.typescriptlang.org/tsconfig/declaration.html)
