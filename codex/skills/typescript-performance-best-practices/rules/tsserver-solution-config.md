---
title: Use a Solution tsconfig
impact: MEDIUM-HIGH
impactDescription: Prevents double compilation of files; solution config with files:[] coordinates builds without compiling
tags: tsserver, typescript, performance, solution, tsconfig, monorepo, project-references
---

## Use a Solution tsconfig

A solution tsconfig is a root-level configuration that only references other projects without compiling any files itself. Using `"files": []` prevents the solution from accidentally including and double-compiling source files, while still enabling `tsc --build` to coordinate all project builds.

**Impact:**

- Without files:[]: Root config may compile sources AND referenced projects compile them
- With files:[]: Root config only coordinates, no double compilation
- Build time: Eliminates wasted work from duplicate compilation
- Correctness: Prevents subtle bugs from different compile settings

**Why solution tsconfig matters:**

1. **No double compilation**: Files aren't compiled by both root and package configs
2. **Clear separation**: Solution coordinates, packages compile
3. **Predictable builds**: Each file compiled exactly once
4. **Faster CI**: No wasted duplicate work

**Incorrect (solution compiles sources):**

```json
// tsconfig.json (root)
{
  "compilerOptions": {
    "outDir": "./dist"
  },
  "include": ["packages/**/*"],
  "references": [{ "path": "./packages/core" }, { "path": "./packages/ui" }]
}
```

**What happens:**

1. `tsc` compiles everything in `packages/**/*` to `./dist`
2. `tsc --build` also compiles each referenced project to their own `outDir`
3. Files compiled twice with potentially different settings

**Correct (solution only references):**

```json
// tsconfig.json (root) - Solution config
{
  "files": [],
  "references": [
    { "path": "./packages/core" },
    { "path": "./packages/ui" },
    { "path": "./apps/web" }
  ]
}
```

**What happens:**

1. `tsc --build` builds each referenced project exactly once
2. No files compiled at root level
3. Clear, predictable build order

**When NOT to apply:**

- Single-project repositories (no references needed)
- When you intentionally want root-level compilation
- Projects without project references structure

**Anatomy of a solution config:**

```json
{
  // Empty array - compile nothing directly
  "files": [],

  // Reference all buildable projects
  "references": [
    { "path": "./packages/core" },
    { "path": "./packages/ui" },
    { "path": "./apps/web" }
  ]

  // No compilerOptions needed (each project has its own)
  // No include/exclude needed (files: [] takes precedence)
}
```

**Common mistakes:**

- **Using include instead of files:[]**:

  ```json
  // BAD: include still picks up files
  {
    "include": [],
    "references": [...]
  }
  // Problem: Empty include may still find files via defaults

  // GOOD: files:[] explicitly compiles nothing
  {
    "files": [],
    "references": [...]
  }
  ```

- **Adding compilerOptions to solution**:

  ```json
  // BAD: Solution shouldn't have compiler options
  {
    "compilerOptions": {
      "strict": true,
      "target": "ES2022"
    },
    "files": [],
    "references": [...]
  }

  // GOOD: Use tsconfig.base.json for shared options
  // tsconfig.base.json
  {
    "compilerOptions": {
      "strict": true,
      "target": "ES2022"
    }
  }

  // packages/core/tsconfig.json
  {
    "extends": "../../tsconfig.base.json",
    "compilerOptions": { "composite": true }
  }

  // tsconfig.json (solution)
  {
    "files": [],
    "references": [...]
  }
  ```

- **Confusing solution with base config**:

  ```
  // These are different files with different purposes:

  tsconfig.json       # Solution - references projects, compiles nothing
  tsconfig.base.json  # Base - shared compilerOptions, extended by projects
  tsconfig.build.json # Sometimes used for build-specific settings
  ```

- **Forgetting to reference all entry points**:

  ```json
  // BAD: Missing apps/web reference
  {
    "files": [],
    "references": [
      { "path": "./packages/core" },
      { "path": "./packages/ui" }
      // Missing: { "path": "./apps/web" }
    ]
  }
  // Running tsc --build won't build apps/web

  // GOOD: All buildable projects referenced
  {
    "files": [],
    "references": [
      { "path": "./packages/core" },
      { "path": "./packages/ui" },
      { "path": "./apps/web" }
    ]
  }
  ```

**Complete monorepo configuration:**

```
monorepo/
├── tsconfig.json           # Solution (files: [], references)
├── tsconfig.base.json      # Shared compiler options
├── packages/
│   ├── core/
│   │   └── tsconfig.json   # extends base, composite: true
│   └── ui/
│       └── tsconfig.json   # extends base, composite: true, references core
└── apps/
    └── web/
        └── tsconfig.json   # extends base, references ui
```

**File contents:**

```json
// tsconfig.json (solution)
{
  "files": [],
  "references": [
    { "path": "./packages/core" },
    { "path": "./packages/ui" },
    { "path": "./apps/web" }
  ]
}

// tsconfig.base.json (shared settings)
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "NodeNext",
    "moduleResolution": "NodeNext",
    "strict": true,
    "esModuleInterop": true,
    "skipLibCheck": true,
    "declaration": true,
    "declarationMap": true
  }
}

// packages/core/tsconfig.json
{
  "extends": "../../tsconfig.base.json",
  "compilerOptions": {
    "composite": true,
    "outDir": "./dist",
    "rootDir": "./src"
  },
  "include": ["src"]
}

// packages/ui/tsconfig.json
{
  "extends": "../../tsconfig.base.json",
  "compilerOptions": {
    "composite": true,
    "outDir": "./dist",
    "rootDir": "./src"
  },
  "references": [{ "path": "../core" }],
  "include": ["src"]
}
```

**How to diagnose double compilation:**

```bash
# Check if root config picks up files
tsc --listFiles | head -20
# If this lists source files, root is compiling them

# Compare with --build output
tsc --build --listFiles | head -20
# This shows what project references compile

# Find duplicate output files
find . -name "*.js" -path "*/dist/*" | sort | uniq -d

# Verify solution config compiles nothing
tsc --showConfig
# "files" should be [] and no "include" should appear
```

**Build commands:**

```bash
# Build all projects via solution
tsc --build

# Build with verbose output
tsc --build --verbose

# Clean and rebuild
tsc --build --clean && tsc --build

# Build specific project (still respects dependencies)
tsc --build packages/ui

# Watch mode
tsc --build --watch
```

**Package.json scripts pattern:**

```json
{
  "scripts": {
    "build": "tsc --build",
    "build:clean": "tsc --build --clean && tsc --build",
    "build:watch": "tsc --build --watch",
    "typecheck": "tsc --build --noEmit"
  }
}
```

**References:**

- [TypeScript Project References](https://www.typescriptlang.org/docs/handbook/project-references.html)
- [TypeScript files Option](https://www.typescriptlang.org/tsconfig/files.html)
- [tsc --build Documentation](https://www.typescriptlang.org/docs/handbook/project-references.html#build-mode-for-typescript)
