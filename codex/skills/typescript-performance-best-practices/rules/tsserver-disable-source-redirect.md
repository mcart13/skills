---
title: Disable Source-of-Project Redirect
impact: MEDIUM-HIGH
impactDescription: Uses .d.ts files instead of source across project boundaries; prevents constant recompilation during editing
tags: tsserver, typescript, performance, disableSourceOfProjectReferenceRedirect, editor, declarations
---

## Disable Source-of-Project Redirect

By default, when navigating to code in a referenced project, the editor redirects to the original `.ts` source files. This can cause constant recompilation as you edit. The `disableSourceOfProjectReferenceRedirect` option makes the editor use compiled `.d.ts` files instead, significantly improving responsiveness.

**Impact:**

- Without flag: Editor loads and watches source files across project boundaries
- With flag: Editor uses compiled declarations (.d.ts files)
- Responsiveness: Eliminates cross-project recompilation stutters
- Trade-off: "Go to Definition" lands on `.d.ts` instead of source

**Why disableSourceOfProjectReferenceRedirect matters:**

1. **No cross-project recompilation**: Editing in one package doesn't recompile others
2. **Faster type-checking**: Declaration files are pre-compiled
3. **Reduced memory**: Source files from other packages not loaded
4. **Better scaling**: Impact grows with dependency depth

**Incorrect (source redirect on):**

```
packages/
├── core/
│   ├── src/
│   │   └── index.ts      <- Changes here...
│   └── tsconfig.json
├── ui/
│   ├── src/
│   │   └── Button.tsx    <- ...trigger recompilation here
│   └── tsconfig.json
└── app/
    ├── src/
    │   └── index.ts      <- ...and here (cascade)
    └── tsconfig.json
```

Editing `core/src/index.ts` causes tsserver to recompile `ui` and `app`.

**Correct (source redirect off):**

```json
// packages/ui/tsconfig.json
{
  "compilerOptions": {
    "composite": true,
    "disableSourceOfProjectReferenceRedirect": true
  },
  "references": [{ "path": "../core" }]
}
```

Now `ui` reads `core/dist/index.d.ts` instead of `core/src/index.ts`.

**When NOT to apply:**

- When you need "Go to Definition" to land on source code
- During active development of both packages simultaneously
- If you run `tsc --build --watch` anyway (declarations always current)
- Small projects where recompilation is fast

**The source redirect behavior:**

```
Without disableSourceOfProjectReferenceRedirect:

import { User } from '@org/core';
        ↓ Go to Definition
Opens: packages/core/src/types.ts (source file)
        ↓
tsserver parses entire core package source
        ↓
Any edit triggers recompilation

With disableSourceOfProjectReferenceRedirect:

import { User } from '@org/core';
        ↓ Go to Definition
Opens: packages/core/dist/types.d.ts (declaration)
        ↓
tsserver uses pre-compiled declarations
        ↓
Edits don't trigger cross-project recompilation
```

**Common mistakes:**

- **Forgetting to build declarations first**:

  ```bash
  # BAD: Declarations don't exist
  # Editor shows errors or missing types

  # GOOD: Build before opening in editor
  tsc --build
  ```

- **Not running watch mode in background**:

  ```bash
  # When using disableSourceOfProjectReferenceRedirect,
  # run TypeScript build watch to keep declarations current:
  tsc --build --watch

  # Or use turbo/nx for smarter rebuilds:
  turbo watch build
  ```

- **Expecting source code navigation**:

  ```typescript
  // With the flag enabled:
  // Ctrl+Click on `processUser` goes to .d.ts
  import { processUser } from "@org/core";

  // To see source, manually open the file or:
  // 1. Disable flag temporarily
  // 2. Use "Go to Source Definition" (VS Code command)
  ```

**Best practice: Development workflow:**

```bash
# Terminal 1: Watch mode keeps declarations current
tsc --build --watch

# Terminal 2: Your development server
pnpm dev

# Now you get:
# - Fast editor responsiveness (uses .d.ts)
# - Current types (watch rebuilds on change)
# - No cross-project recompilation in editor
```

**Configuration for monorepo:**

```json
// packages/core/tsconfig.json
{
  "compilerOptions": {
    "composite": true,
    "declaration": true,
    "declarationMap": true,  // Enables source navigation from .d.ts
    "outDir": "./dist"
  }
}

// packages/ui/tsconfig.json
{
  "compilerOptions": {
    "composite": true,
    "declaration": true,
    "declarationMap": true,
    "disableSourceOfProjectReferenceRedirect": true
  },
  "references": [
    { "path": "../core" }
  ]
}
```

**Using declarationMap for better navigation:**

```json
{
  "compilerOptions": {
    "declaration": true,
    "declarationMap": true, // <-- Generates .d.ts.map files
    "disableSourceOfProjectReferenceRedirect": true
  }
}
```

With `declarationMap: true`:

- "Go to Definition" still lands on `.d.ts`
- VS Code's "Go to Source Definition" works (Ctrl+F12)
- Source maps connect declarations back to source

**How to diagnose recompilation issues:**

```bash
# Watch tsserver activity in VS Code
# Command: "TypeScript: Open TS Server Log"
# Look for "Building project" or "Recompiling" entries

# Check if declarations exist
ls packages/*/dist/*.d.ts

# Verify declarationMaps exist for navigation
ls packages/*/dist/*.d.ts.map

# Monitor compilation triggers
# In VS Code settings: "typescript.tsserver.log": "verbose"
```

**Performance comparison:**

| Scenario               | Without Flag     | With Flag    |
| ---------------------- | ---------------- | ------------ |
| Edit in core package   | Recompiles ui    | No recompile |
| Hover on imported type | Parses source    | Reads .d.ts  |
| Go to Definition       | Opens .ts source | Opens .d.ts  |
| Memory per dependency  | Full source      | Declaration  |
| Deep dependency chains | Cascade rebuilds | Isolated     |

**References:**

- [TypeScript disableSourceOfProjectReferenceRedirect](https://www.typescriptlang.org/tsconfig/disableSourceOfProjectReferenceRedirect.html)
- [Project References Documentation](https://www.typescriptlang.org/docs/handbook/project-references.html)
- [declarationMap Option](https://www.typescriptlang.org/tsconfig/declarationMap.html)
