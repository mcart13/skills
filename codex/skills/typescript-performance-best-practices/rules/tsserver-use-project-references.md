---
title: Use Project References for Editors
impact: HIGH
impactDescription: Reduces editor memory from ~3GB to <1GB; enables per-project isolation and incremental checking
tags: tsserver, typescript, performance, project-references, editor, memory, monorepo
---

## Use Project References for Editors

Splitting a large codebase into separate TypeScript projects with references dramatically reduces tsserver memory usage and improves editor responsiveness. Instead of loading everything as one giant program, the editor can work with isolated, incrementally-built projects.

**Impact:**

- Single project (monorepo as one): 2-3GB+ memory, slow navigation
- Project references: <1GB memory, fast navigation
- Real-world: Memory reduction of 60-70% in large monorepos
- Startup: Seconds faster when not loading entire codebase

**Why project references transform editor performance:**

1. **Memory isolation**: Each project has separate type-checking state
2. **Incremental by design**: Only changed projects rebuild
3. **Parallel builds**: Independent projects build simultaneously
4. **Scoped loading**: Editor loads only what you're working on

**Incorrect (single giant project):**

```json
// tsconfig.json - Everything in one project
{
  "compilerOptions": {
    "outDir": "./dist"
  },
  "include": ["src", "packages/**/*", "apps/**/*"]
}
```

Opens any file -> loads entire codebase (thousands of files).

**Correct (project references):**

```json
// Root tsconfig.json - Solution file
{
  "files": [],
  "references": [
    { "path": "packages/core" },
    { "path": "packages/ui" },
    { "path": "packages/api" },
    { "path": "apps/web" }
  ]
}

// packages/core/tsconfig.json
{
  "compilerOptions": {
    "composite": true,
    "declaration": true,
    "outDir": "./dist"
  },
  "include": ["src"]
}

// packages/ui/tsconfig.json
{
  "compilerOptions": {
    "composite": true,
    "declaration": true,
    "outDir": "./dist"
  },
  "references": [
    { "path": "../core" }
  ],
  "include": ["src"]
}
```

Opens file in `packages/ui` -> loads only `ui` and its immediate dependencies.

**When NOT to apply:**

- Very small codebases (under 50 files)
- Heavily interconnected code that can't be separated
- Rapid prototyping where structure isn't established
- When refactoring costs outweigh memory savings

**Project structure that works:**

```
monorepo/
├── tsconfig.json              # Solution (references only)
├── tsconfig.base.json         # Shared compiler options
├── packages/
│   ├── core/                  # No dependencies
│   │   ├── tsconfig.json      # composite: true
│   │   ├── src/
│   │   └── dist/
│   ├── ui/                    # Depends on core
│   │   ├── tsconfig.json      # references: [core]
│   │   ├── src/
│   │   └── dist/
│   └── api/                   # Depends on core
│       ├── tsconfig.json      # references: [core]
│       ├── src/
│       └── dist/
└── apps/
    └── web/                   # Depends on ui, api
        ├── tsconfig.json      # references: [ui, api]
        └── src/
```

**Dependency graph should mirror package graph:**

```
Package dependencies:        Project references:

@org/web                     apps/web/tsconfig.json
  ├── @org/ui       →          references: [ui, api]
  └── @org/api
      └── @org/core          packages/api/tsconfig.json
                               references: [core]
```

**Common mistakes:**

- **Missing composite flag**:

  ```json
  // BAD: Project references require composite
  {
    "references": [{ "path": "../core" }]
    // Error: Referenced project must have composite: true
  }

  // GOOD: Enable composite in referenced project
  // core/tsconfig.json
  {
    "compilerOptions": {
      "composite": true
    }
  }
  ```

- **Circular references**:

  ```json
  // packages/a/tsconfig.json
  { "references": [{ "path": "../b" }] }

  // packages/b/tsconfig.json
  { "references": [{ "path": "../a" }] }
  // Error: Circular reference detected
  ```

- **Solution config that includes source**:

  ```json
  // BAD: Solution file compiles sources
  {
    "include": ["packages/**/*"],
    "references": [...]
  }

  // GOOD: Solution file only references
  {
    "files": [],
    "references": [...]
  }
  ```

- **Uneven project sizes**:

  ```
  // BAD: One huge project, many tiny ones
  packages/
  ├── everything/    (50,000 files)
  ├── util-a/        (5 files)
  └── util-b/        (3 files)

  // GOOD: Balanced project sizes
  packages/
  ├── core/          (500 files)
  ├── data/          (400 files)
  ├── ui/            (600 files)
  └── api/           (450 files)
  ```

**Migration strategy for existing monorepo:**

```bash
# Step 1: Identify logical boundaries
# Look at package.json workspaces or import patterns

# Step 2: Create tsconfig in each package
for pkg in packages/*/; do
  cat > "$pkg/tsconfig.json" << 'EOF'
{
  "extends": "../../tsconfig.base.json",
  "compilerOptions": {
    "composite": true,
    "declaration": true,
    "outDir": "./dist",
    "rootDir": "./src"
  },
  "include": ["src"]
}
EOF
done

# Step 3: Add references based on imports
# Analyze with: grep -r "from '@org/" packages/*/src

# Step 4: Create solution tsconfig
cat > tsconfig.json << 'EOF'
{
  "files": [],
  "references": [
    { "path": "./packages/core" },
    { "path": "./packages/ui" }
  ]
}
EOF

# Step 5: Build and verify
tsc --build --verbose
```

**How to diagnose project reference issues:**

```bash
# Verify project structure
tsc --build --dry --verbose

# Check what's actually being loaded (VS Code)
# Command: "TypeScript: Open TS Server Log"
# Look for "Loading project" entries

# Measure memory before and after
ps aux | grep tsserver | awk '{print $6/1024 " MB"}'

# List all project configs
find . -name "tsconfig.json" -not -path "*/node_modules/*"

# Verify composite is set correctly
grep -l "composite" packages/*/tsconfig.json
```

**Memory comparison (real-world monorepo):**

| Configuration      | Memory Usage | Files Loaded | Startup Time |
| ------------------ | ------------ | ------------ | ------------ |
| Single project     | 2.8 GB       | 15,000       | 12s          |
| Project references | 0.9 GB       | 2,000        | 3s           |
| + lazy loading     | 0.5 GB       | 500          | 1s           |

**Best practices:**

```json
// tsconfig.base.json - Shared settings
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "NodeNext",
    "strict": true,
    "declaration": true,
    "declarationMap": true,
    "sourceMap": true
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
```

**References:**

- [TypeScript Project References](https://www.typescriptlang.org/docs/handbook/project-references.html)
- [TypeScript Performance Wiki - Project References](https://github.com/microsoft/TypeScript/wiki/Performance#using-project-references)
- [Nx: Everything You Need to Know About TypeScript Project References](https://nx.dev/blog/typescript-project-references)
