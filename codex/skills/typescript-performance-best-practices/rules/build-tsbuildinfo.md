---
title: Store tsbuildinfo in Cache
impact: CRITICAL
impactDescription: Enables cross-session build reuse; cache location affects CI/local performance
tags: build, typescript, performance, incremental, tsbuildinfo, cache
---

## Store tsbuildinfo in Cache

The `.tsbuildinfo` file is the heart of incremental builds. Its location determines whether build state persists across sessions, survives `npm install`, and can be cached in CI. Get this wrong and you lose all incremental benefits.

**Impact:**

- Correct location: **60-90% faster** warm builds, CI caching works
- Wrong location: File gets deleted, every build is cold, no benefit from `incremental`

**Where the file goes by default:**

- Without `tsBuildInfoFile`: Next to your `outDir`/`outFile` or in the project root
- This default often gets cleaned by build scripts (`rm -rf dist`) or ignored

**Incorrect (no explicit path - gets deleted):**

```json
{
  "compilerOptions": {
    "incremental": true,
    "outDir": "dist"
    // tsBuildInfoFile defaults to dist/tsconfig.tsbuildinfo
    // Gets wiped by "rm -rf dist" clean scripts!
  }
}
```

```bash
# Clean script destroys incremental cache
rm -rf dist  # Goodbye, .tsbuildinfo
npm run build  # Full rebuild, incremental benefits lost
```

**Correct (stable cache location):**

```json
{
  "compilerOptions": {
    "incremental": true,
    "outDir": "dist",
    "tsBuildInfoFile": "node_modules/.cache/tsbuildinfo"
  }
}
```

**Why `node_modules/.cache/`:**

1. Survives `rm -rf dist` clean scripts
2. Survives `npm install` (npm preserves existing files in node_modules)
3. Automatically excluded from git (node_modules in .gitignore)
4. Standard location for build caches (Next.js, Vite, ESLint use this pattern)
5. Gets cleared on `rm -rf node_modules` (fresh start when needed)

**Alternative locations:**

```json
// For monorepos - separate cache per package
{ "tsBuildInfoFile": "../../node_modules/.cache/ts/${configDir}/tsbuildinfo" }

// For projects without node_modules
{ "tsBuildInfoFile": ".cache/tsbuildinfo" }

// Never do this - gets committed to git
{ "tsBuildInfoFile": "./tsconfig.tsbuildinfo" }  // BAD
```

**When NOT to apply:**

- Ephemeral CI environments without caching (file won't persist anyway)
- Docker builds without volume mounts for cache (no benefit)
- When you intentionally want clean builds every time

**How to diagnose issues:**

```bash
# Check if tsbuildinfo exists after build
find . -name "*.tsbuildinfo" -type f

# Check if it survives your clean script
npm run clean
find . -name "*.tsbuildinfo" -type f  # Should still exist!

# Verify incremental is actually helping
tsc --extendedDiagnostics 2>&1 | grep "Incremental"
# Should show: "Version: X.X.X" and various incremental stats
```

**Common mistakes:**

- **Committing `.tsbuildinfo` to git**: Causes merge conflicts, is machine-specific

  ```gitignore
  # .gitignore
  *.tsbuildinfo
  ```

- **Putting it in `dist/`**: Gets deleted by clean scripts

- **Different paths for different tsconfigs**: In monorepos, ensure each project has a unique path

  ```json
  // packages/api/tsconfig.json
  { "tsBuildInfoFile": "../../node_modules/.cache/ts/api.tsbuildinfo" }

  // packages/web/tsconfig.json
  { "tsBuildInfoFile": "../../node_modules/.cache/ts/web.tsbuildinfo" }
  ```

- **Relative paths in different working directories**: Build tools may run from different locations, breaking the path

**CI caching strategies:**

```yaml
# GitHub Actions - cache the tsbuildinfo
- name: Cache TypeScript build info
  uses: actions/cache@v4
  with:
    path: |
      **/node_modules/.cache/ts*
      **/node_modules/.cache/tsbuildinfo*
    key: tsbuild-${{ runner.os }}-${{ hashFiles('**/tsconfig.json') }}-${{ github.sha }}
    restore-keys: |
      tsbuild-${{ runner.os }}-${{ hashFiles('**/tsconfig.json') }}-
      tsbuild-${{ runner.os }}-
```

```bash
# Verify cache is working in CI
echo "=== Build info files before build ===" && find . -name "*.tsbuildinfo"
tsc --extendedDiagnostics
echo "=== Build info files after build ===" && find . -name "*.tsbuildinfo"
```

**Interaction with project references:**

With project references, each subproject gets its own `.tsbuildinfo`. The root solution file coordinates them:

```
packages/
  core/
    dist/tsconfig.tsbuildinfo  # If using default location
  api/
    dist/tsconfig.tsbuildinfo
```

Better approach:

```
node_modules/
  .cache/
    ts/
      core.tsbuildinfo
      api.tsbuildinfo
```

**References:**

- [TypeScript tsBuildInfoFile Option](https://www.typescriptlang.org/tsconfig/tsBuildInfoFile.html)
- [TypeScript Incremental Option](https://www.typescriptlang.org/tsconfig/incremental.html)
