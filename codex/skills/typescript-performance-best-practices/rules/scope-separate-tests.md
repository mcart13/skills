---
title: Separate Test Compilation
impact: HIGH
impactDescription: 20-40% faster production builds; cleaner type-checking boundaries
tags: scope, typescript, performance, tests, tsconfig, project-references
---

## Separate Test Compilation

Test files should not be part of your production TypeScript program. Including them inflates the compilation scope, adds test framework types to production code, and makes builds slower. Use a separate tsconfig for tests.

**Impact:**

- Tests in production config: **20-40% more files** to process, slower builds
- Separate test config: Faster production builds, cleaner dependency boundaries

**Why separation matters:**

1. **Build speed**: Production builds shouldn't process test files
2. **Type isolation**: Test utilities (mocks, matchers) shouldn't leak into prod types
3. **Bundle size analysis**: Easier to see what's actually shipped
4. **Editor performance**: IDE can load just prod files for production work

**Incorrect (tests in main build):**

```json
// tsconfig.json
{
  "compilerOptions": {
    "strict": true,
    "outDir": "dist"
  },
  "include": ["src", "tests"] // Tests compiled with production!
}
```

This means:

- `tsc` processes all test files
- Test types (Jest, Vitest matchers) are in scope
- `dist/` contains compiled test files

**Also incorrect (tests mixed in src):**

```
src/
  utils.ts
  utils.test.ts    # Test file in production directory
  component.tsx
  component.spec.tsx
```

```json
{
  "include": ["src"] // Tests get included because they're in src/
}
```

**Correct (separate test config):**

```json
// tsconfig.json - production
{
  "compilerOptions": {
    "strict": true,
    "outDir": "dist"
  },
  "include": ["src"],
  "exclude": ["**/*.test.ts", "**/*.spec.ts", "**/__tests__"]
}

// tsconfig.test.json - tests
{
  "extends": "./tsconfig.json",
  "compilerOptions": {
    "noEmit": true  // Tests don't need JS output
  },
  "include": ["src", "tests", "**/*.test.ts", "**/*.spec.ts"]
}
```

**Better: Project references for tests:**

```json
// tsconfig.json - production (composite for referencing)
{
  "compilerOptions": {
    "composite": true,
    "declaration": true,
    "outDir": "dist"
  },
  "include": ["src"]
}

// tsconfig.test.json - tests reference production
{
  "compilerOptions": {
    "noEmit": true
  },
  "references": [
    { "path": "./" }  // References the production config
  ],
  "include": ["tests", "**/*.test.ts"]
}
```

**When NOT to apply:**

- Very small projects where separation adds more complexity than benefit
- Quick prototypes where structure isn't important yet
- Packages where test count is trivial (<5 test files)

**How to diagnose test inclusion:**

```bash
# Check if test files are in the production program
tsc --listFiles | grep -E "\.(test|spec)\.ts"
tsc --listFiles | grep "__tests__"

# If any output, tests are being included

# Compare file counts
tsc --listFiles | wc -l                    # With tests
tsc -p tsconfig.prod.json --listFiles | wc -l  # Without tests
```

**Common mistakes:**

- **Forgetting to exclude test patterns**:

  ```json
  // BAD: src/ includes colocated tests
  {
    "include": ["src"]
  }

  // GOOD: Explicit exclusion
  {
    "include": ["src"],
    "exclude": ["**/*.test.ts", "**/*.spec.ts", "**/__tests__/**"]
  }
  ```

- **Test config not extending production**:

  ```json
  // BAD: Duplicate all settings
  // tsconfig.test.json
  {
    "compilerOptions": {
      "target": "ES2022",  // Duplicated from prod
      "module": "NodeNext",
      // ...20 more duplicated options
    }
  }

  // GOOD: Extend production config
  {
    "extends": "./tsconfig.json",
    "compilerOptions": {
      "noEmit": true
    },
    "include": ["tests"]
  }
  ```

- **Not configuring test runner to use test config**:

  ```javascript
  // jest.config.js
  module.exports = {
    transform: {
      "^.+\\.tsx?$": [
        "ts-jest",
        {
          tsconfig: "tsconfig.test.json", // Use test config!
        },
      ],
    },
  };
  ```

  ```javascript
  // vitest.config.ts
  export default {
    test: {
      typecheck: {
        tsconfig: "tsconfig.test.json",
      },
    },
  };
  ```

**Colocated tests pattern:**

Many projects colocate tests next to source files. This requires careful exclusion:

```
src/
  utils.ts
  utils.test.ts      # Colocated test
  components/
    Button.tsx
    Button.test.tsx  # Colocated test
```

```json
// tsconfig.json
{
  "include": ["src"],
  "exclude": [
    "**/*.test.ts",
    "**/*.test.tsx",
    "**/*.spec.ts",
    "**/*.spec.tsx"
  ]
}

// tsconfig.test.json
{
  "extends": "./tsconfig.json",
  "include": ["src"],  // Include everything
  "exclude": []        // Remove the test exclusions
}
```

**Dedicated tests directory pattern:**

Simpler - just put tests in a separate folder:

```
src/           # Production code only
  utils.ts
  components/
tests/         # All tests here
  utils.test.ts
  components/
    Button.test.tsx
```

```json
// tsconfig.json - automatically excludes tests/
{
  "include": ["src"]
}

// tsconfig.test.json
{
  "extends": "./tsconfig.json",
  "include": ["src", "tests"]
}
```

**Package.json scripts:**

```json
{
  "scripts": {
    "build": "tsc", // Uses tsconfig.json (prod)
    "typecheck": "tsc --noEmit", // Prod types only
    "typecheck:all": "tsc -p tsconfig.test.json --noEmit", // Include tests
    "test": "vitest" // Uses tsconfig.test.json via config
  }
}
```

**References:**

- [TypeScript Project References](https://www.typescriptlang.org/docs/handbook/project-references.html)
- [TypeScript Performance Wiki](https://github.com/microsoft/TypeScript/wiki/Performance)
