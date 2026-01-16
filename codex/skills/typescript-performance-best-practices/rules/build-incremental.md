---
title: Enable Incremental Builds
impact: CRITICAL
impactDescription: 20-80% faster rebuilds; seconds instead of minutes for warm builds
tags: build, typescript, performance, incremental, tsbuildinfo
---

## Enable Incremental Builds

Incremental builds save compiler state (types, dependency graph, file checksums) to a `.tsbuildinfo` file, allowing TypeScript to skip re-checking unchanged files on subsequent builds. This is the single highest-impact setting for projects not using project references.

**Impact by scenario:**

- Cold build (no cache): Same as non-incremental
- Warm build (1-2 files changed): **60-80% faster** (seconds vs minutes)
- Warm build (no changes): **90%+ faster** (near-instant validation)
- CI with cached `.tsbuildinfo`: **20-40% faster** overall

**Real-world benchmarks:**

- 500-file project: 45s full build → 8s incremental rebuild (38% improvement even on first incremental)
- Large monorepo: 6.2 min → 1.3 min (79% improvement) with incremental + project references
- Angular app: 5s → 2.5s (50% improvement) with incremental program support

**What incremental does NOT help:**

- First build (no prior state to reuse)
- Builds where every file changed (no savings possible)
- Type-checking only (`--noEmit`) in some configurations

**Incorrect (no incremental - full re-check every time):**

```json
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "NodeNext",
    "strict": true
  }
}
```

Every `tsc` run re-parses and type-checks all files from scratch.

**Correct (incremental enabled):**

```json
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "NodeNext",
    "strict": true,
    "incremental": true,
    "tsBuildInfoFile": "node_modules/.cache/tsbuildinfo"
  }
}
```

**When NOT to apply:**

- CI builds that never have cache (no benefit, slight overhead)
- Docker builds without layer caching for node_modules
- Projects under 20 files (overhead exceeds benefit)
- When using `--noEmit` with `--watch` (watch mode has its own incremental system)

**How to diagnose if incremental is helping:**

```bash
# First build (cold)
time tsc --extendedDiagnostics
# Note "Check time" and "Total time"

# Second build (warm, no changes)
time tsc --extendedDiagnostics
# Should be dramatically faster

# Compare with/without incremental
tsc --extendedDiagnostics --incremental false  # baseline
tsc --extendedDiagnostics --incremental true   # should be faster on rebuild

# Verify .tsbuildinfo exists
ls -la *.tsbuildinfo  # or wherever you put it
```

**Common mistakes:**

- **`.tsbuildinfo` in wrong location gets deleted**: Put it in `node_modules/.cache/` so it survives reinstalls but not clean builds

  ```json
  // BAD: Gets deleted by clean scripts, committed to git
  { "tsBuildInfoFile": "./tsconfig.tsbuildinfo" }

  // GOOD: Survives npm install, ignored by git
  { "tsBuildInfoFile": "node_modules/.cache/tsbuildinfo" }
  ```

- **Incremental + `--noEmit` can be slow**: There's a known issue where initial `--watch` or `--incremental` builds can be 3x slower than plain `tsc`. Test on your project.

- **Not passing `-f` for clean builds**: Use `tsc -b -f` (force) when you need to rebuild everything, otherwise stale cache can cause issues.

- **Forgetting in CI**: If CI has no cache, incremental adds ~5% overhead for the `.tsbuildinfo` write. Either cache it between runs or disable for CI.

**Interaction with other settings:**

- **`composite: true`**: Implies `incremental: true` automatically
- **`--watch` mode**: Uses its own incremental system; the `incremental` flag affects non-watch builds
- **Project references**: Each referenced project gets its own `.tsbuildinfo`

**CI caching strategy:**

```yaml
# GitHub Actions example
- name: Cache TypeScript build info
  uses: actions/cache@v3
  with:
    path: |
      **/node_modules/.cache/tsbuildinfo
      **/*.tsbuildinfo
    key: ts-build-${{ hashFiles('**/tsconfig.json', '**/package-lock.json') }}
    restore-keys: |
      ts-build-

- name: Type check
  run: tsc --incremental
```

**References:**

- [TypeScript Incremental Option](https://www.typescriptlang.org/tsconfig/incremental.html)
- [TypeScript 3.4 Release Notes (incremental introduced)](https://www.typescriptlang.org/docs/handbook/release-notes/typescript-3-4.html)
- [How We Cut TypeScript Compile Times by 85%](https://dev.to/jose_loui_ce3703a67547b15/how-we-cut-typescript-compile-times-by-85-and-saved-our-sanity-45ab)
