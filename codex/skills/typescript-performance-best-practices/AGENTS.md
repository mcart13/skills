# TypeScript Performance Best Practices

**Version 0.2.0**  
Codex  
January 2026

> **Note:**  
> This document is mainly for agents and LLMs to follow when maintaining,  
> generating, or refactoring TypeScript codebases. Humans  
> may also find it useful, but guidance here is optimized for automation  
> and consistency by AI-assisted workflows.

---

## Abstract

Comprehensive performance optimization guide for TypeScript codebases, designed for AI agents and LLMs. Contains 43 rules across 8 categories, prioritized by impact from critical project-graph and type-system optimizations to diagnostics and tsserver tuning. Each rule includes explanations, incorrect vs. correct examples, and references to official TypeScript documentation.

---

## Table of Contents

1. [Build Graph & Incremental](#1-build-graph-incremental) — **CRITICAL**
   - 1.1 [Use Project References](#11-use-project-references)
   - 1.2 [Mark Referenced Projects as Composite](#12-mark-referenced-projects-as-composite)
   - 1.3 [Enable Incremental Builds](#13-enable-incremental-builds)
   - 1.4 [Store tsbuildinfo in Cache](#14-store-tsbuildinfo-in-cache)
   - 1.5 [Use Build Mode (tsc -b)](#15-use-build-mode-tsc-b)
   - 1.6 [Assume Direct-Dependency Changes](#16-assume-direct-dependency-changes)
2. [Program Scope & Inputs](#2-program-scope-inputs) — **HIGH**
   - 2.1 [Keep include Narrow](#21-keep-include-narrow)
   - 2.2 [Exclude Build Output](#22-exclude-build-output)
   - 2.3 [Avoid Broad Glob Patterns](#23-avoid-broad-glob-patterns)
   - 2.4 [Use files for Small Libraries](#24-use-files-for-small-libraries)
   - 2.5 [Separate Test Compilation](#25-separate-test-compilation)
3. [Module Resolution & Imports](#3-module-resolution-imports) — **HIGH**
   - 3.1 [Use Modern moduleResolution](#31-use-modern-moduleresolution)
   - 3.2 [Use bundler Resolution for Bundlers](#32-use-bundler-resolution-for-bundlers)
   - 3.3 [Keep paths Mappings Tight](#33-keep-paths-mappings-tight)
   - 3.4 [Respect package.json exports/imports](#34-respect-package-json-exports-imports)
   - 3.5 [Minimize baseUrl Usage](#35-minimize-baseurl-usage)
4. [Type Acquisition & Lib Checks](#4-type-acquisition-lib-checks) — **MEDIUM-HIGH**
   - 4.1 [Limit Global @types Packages](#41-limit-global-types-packages)
   - 4.2 [Restrict typeRoots](#42-restrict-typeroots)
   - 4.3 [Skip Library Declaration Checking](#43-skip-library-declaration-checking)
   - 4.4 [Control Automatic Type Acquisition](#44-control-automatic-type-acquisition)
   - 4.5 [Disable Filename-Based Type Acquisition](#45-disable-filename-based-type-acquisition)
5. [Type System Complexity](#5-type-system-complexity) — **CRITICAL**
   - 5.1 [Annotate Exported APIs](#51-annotate-exported-apis)
   - 5.2 [Add Explicit Return Types](#52-add-explicit-return-types)
   - 5.3 [Name Complex Types](#53-name-complex-types)
   - 5.4 [Avoid Deep Intersection Chains](#54-avoid-deep-intersection-chains)
   - 5.5 [Avoid Huge Unions in Public APIs](#55-avoid-huge-unions-in-public-apis)
   - 5.6 [Export Named Types for Declarations](#56-export-named-types-for-declarations)
6. [Declaration Emit & Public API](#6-declaration-emit-public-api) — **MEDIUM-HIGH**
   - 6.1 [Emit Declarations Only When Needed](#61-emit-declarations-only-when-needed)
   - 6.2 [Use declarationDir for Outputs](#62-use-declarationdir-for-outputs)
   - 6.3 [Strip Internal Types](#63-strip-internal-types)
   - 6.4 [Enable isolatedDeclarations](#64-enable-isolateddeclarations)
   - 6.5 [Use --noCheck with isolatedDeclarations](#65-use-nocheck-with-isolateddeclarations)
7. [Editor/tsserver Performance](#7-editor-tsserver-performance) — **MEDIUM-HIGH**
   - 7.1 [Disable Referenced Project Load](#71-disable-referenced-project-load)
   - 7.2 [Disable Solution Searching](#72-disable-solution-searching)
   - 7.3 [Disable Source-of-Project Redirect](#73-disable-source-of-project-redirect)
   - 7.4 [Use Project References for Editors](#74-use-project-references-for-editors)
   - 7.5 [Use a Solution tsconfig](#75-use-a-solution-tsconfig)
8. [Diagnostics & Profiling](#8-diagnostics-profiling) — **MEDIUM**
   - 8.1 [Use extendedDiagnostics](#81-use-extendeddiagnostics)
   - 8.2 [Use diagnostics for Quick Stats](#82-use-diagnostics-for-quick-stats)
   - 8.3 [Use explainFiles](#83-use-explainfiles)
   - 8.4 [Use traceResolution](#84-use-traceresolution)
   - 8.5 [Generate a Compiler Trace](#85-generate-a-compiler-trace)
   - 8.6 [List Program Files](#86-list-program-files)

---

## 1. Build Graph & Incremental

**Impact: CRITICAL**

Large TypeScript repos are bottlenecked by the project graph. Use references and incremental builds to avoid full re-checks.

### 1.1 Use Project References

**Impact: CRITICAL**

Project references let TypeScript build only out-of-date subprojects and reuse outputs across the graph.

**Incorrect (single giant project):**

```json
{
  "include": ["packages/**/src"]
}
```

**Correct (referenced projects):**

```json
{
  "files": [],
  "references": [
    { "path": "packages/core" },
    { "path": "packages/ui" }
  ]
}
```

Reference: [Project References](https://www.typescriptlang.org/docs/handbook/project-references.html)

### 1.2 Mark Referenced Projects as Composite

**Impact: CRITICAL**

Referenced projects must enable `composite` so TypeScript can locate outputs quickly.

**Incorrect (composite disabled):**

```json
{
  "compilerOptions": {
    "composite": false
  }
}
```

**Correct (composite enabled):**

```json
{
  "compilerOptions": {
    "composite": true
  }
}
```

Reference: [Project References](https://www.typescriptlang.org/docs/handbook/project-references.html)

### 1.3 Enable Incremental Builds

**Impact: CRITICAL**

Incremental builds persist compiler state to speed up subsequent builds.

**Incorrect (incremental disabled):**

```json
{
  "compilerOptions": {
    "target": "ES2022"
  }
}
```

**Correct (incremental enabled):**

```json
{
  "compilerOptions": {
    "target": "ES2022",
    "incremental": true
  }
}
```

Reference: [incremental option](https://www.typescriptlang.org/tsconfig/incremental.html)

### 1.4 Store tsbuildinfo in Cache

**Impact: CRITICAL**

Set `tsBuildInfoFile` so incremental data is reused across environments and watch sessions.

**Incorrect (no build info path):**

```json
{
  "compilerOptions": {
    "incremental": true
  }
}
```

**Correct (stable build info cache):**

```json
{
  "compilerOptions": {
    "incremental": true,
    "tsBuildInfoFile": "node_modules/.cache/tsbuildinfo"
  }
}
```

Reference: [incremental option](https://www.typescriptlang.org/tsconfig/incremental.html)

### 1.5 Use Build Mode (tsc -b)

**Impact: CRITICAL**

`tsc -b` orchestrates builds and skips up-to-date projects automatically.

**Incorrect (single project build):**

```bash
tsc -p tsconfig.json
```

**Correct (build mode):**

```bash
tsc -b
```

Reference: [Project References](https://www.typescriptlang.org/docs/handbook/project-references.html)

### 1.6 Assume Direct-Dependency Changes

**Impact: CRITICAL**

`assumeChangesOnlyAffectDirectDependencies` reduces rebuild scope for large reference graphs.

**Incorrect (full dependency rebuilds):**

```json
{
  "compilerOptions": {
    "incremental": true
  }
}
```

**Correct (direct dependency rebuilds):**

```json
{
  "compilerOptions": {
    "incremental": true,
    "assumeChangesOnlyAffectDirectDependencies": true
  }
}
```

Reference: [Project References](https://www.typescriptlang.org/docs/handbook/project-references.html)

## 2. Program Scope & Inputs

**Impact: HIGH**

Misconfigured input globs are a top source of slow builds. Keep the program scope tight and auditable.

### 2.1 Keep include Narrow

**Impact: HIGH**

Tight include patterns reduce filesystem scanning and unexpected files in the program.

**Incorrect (broad include):**

```json
{
  "include": ["**/*"]
}
```

**Correct (narrow include):**

```json
{
  "include": ["src"]
}
```

Reference: [TSConfig reference](https://www.typescriptlang.org/tsconfig)

### 2.2 Exclude Build Output

**Impact: HIGH**

Generated output and dependencies should not be part of the program inputs.

**Incorrect (output included):**

```json
{
  "include": ["src", "dist"]
}
```

**Correct (output excluded):**

```json
{
  "include": ["src"],
  "exclude": ["dist", "build", "node_modules"]
}
```

Reference: [TSConfig reference](https://www.typescriptlang.org/tsconfig)

### 2.3 Avoid Broad Glob Patterns

**Impact: HIGH**

Broad globs pull in extra files and slow parsing; prefer targeted globs.

**Incorrect (broad glob):**

```json
{
  "include": ["**/*.ts"]
}
```

**Correct (targeted glob):**

```json
{
  "include": ["src/**/*.ts"]
}
```

Reference: [TSConfig reference](https://www.typescriptlang.org/tsconfig)

### 2.4 Use files for Small Libraries

**Impact: HIGH**

For small leaf packages, `files` is faster and more predictable than wide includes.

**Incorrect (directory include):**

```json
{
  "include": ["src"]
}
```

**Correct (explicit files):**

```json
{
  "files": ["src/index.ts", "src/types.ts"]
}
```

Reference: [TSConfig reference](https://www.typescriptlang.org/tsconfig)

### 2.5 Separate Test Compilation

**Impact: HIGH**

Use a test tsconfig or project reference so production builds avoid test files.

**Incorrect (tests included in main build):**

```json
{
  "include": ["src", "tests"]
}
```

**Correct (tests isolated):**

```json
{
  "include": ["src"],
  "references": [{ "path": "./tsconfig.test.json" }]
}
```

Reference: [Project References](https://www.typescriptlang.org/docs/handbook/project-references.html)

## 3. Module Resolution & Imports

**Impact: HIGH**

Module resolution can dominate compile time in large projects. Use modern resolution and keep paths explicit.

### 3.1 Use Modern moduleResolution

**Impact: HIGH**

Modern resolution modes align with Node.js and bundlers and avoid legacy resolution work.

**Incorrect (classic resolution):**

```json
{
  "compilerOptions": {
    "moduleResolution": "classic"
  }
}
```

**Correct (modern resolution):**

```json
{
  "compilerOptions": {
    "moduleResolution": "nodenext"
  }
}
```

Reference: [moduleResolution option](https://www.typescriptlang.org/tsconfig)

### 3.2 Use bundler Resolution for Bundlers

**Impact: HIGH**

Bundler mode supports modern package.json resolution without requiring file extensions.

**Incorrect (node resolution for bundler):**

```json
{
  "compilerOptions": {
    "moduleResolution": "node16"
  }
}
```

**Correct (bundler resolution):**

```json
{
  "compilerOptions": {
    "moduleResolution": "bundler"
  }
}
```

Reference: [moduleResolution option](https://www.typescriptlang.org/tsconfig)

### 3.3 Keep paths Mappings Tight

**Impact: HIGH**

Broad `paths` mappings increase lookup work and can shadow real packages.

**Incorrect (catch-all paths):**

```json
{
  "compilerOptions": {
    "baseUrl": ".",
    "paths": { "*": ["src/*"] }
  }
}
```

**Correct (scoped paths):**

```json
{
  "compilerOptions": {
    "baseUrl": ".",
    "paths": { "@app/*": ["src/*"] }
  }
}
```

Reference: [paths option](https://www.typescriptlang.org/tsconfig)

### 3.4 Respect package.json exports/imports

**Impact: HIGH**

TypeScript can consult package.json `exports`/`imports` to resolve packages accurately.

**Incorrect (exports/imports disabled):**

```json
{
  "compilerOptions": {
    "resolvePackageJsonExports": false,
    "resolvePackageJsonImports": false
  }
}
```

**Correct (exports/imports enabled):**

```json
{
  "compilerOptions": {
    "resolvePackageJsonExports": true,
    "resolvePackageJsonImports": true
  }
}
```

Reference: [resolvePackageJsonExports option](https://www.typescriptlang.org/tsconfig/resolvePackageJsonExports.html)

### 3.5 Minimize baseUrl Usage

**Impact: HIGH**

`baseUrl` changes resolution semantics; keep it scoped and justified.

**Incorrect (broad baseUrl):**

```json
{
  "compilerOptions": {
    "baseUrl": "."
  }
}
```

**Correct (scoped baseUrl):**

```json
{
  "compilerOptions": {
    "baseUrl": "./src"
  }
}
```

Reference: [baseUrl option](https://www.typescriptlang.org/tsconfig)

## 4. Type Acquisition & Lib Checks

**Impact: MEDIUM-HIGH**

Automatic type acquisition and lib checking can dominate editor and build time. Keep global types explicit.

### 4.1 Limit Global @types Packages

**Impact: MEDIUM-HIGH**

Explicit `types` prevents every visible @types package from loading globally.

**Incorrect (implicit @types):**

```json
{
  "compilerOptions": {}
}
```

**Correct (explicit types list):**

```json
{
  "compilerOptions": {
    "types": ["node", "jest"]
  }
}
```

Reference: [types option](https://www.typescriptlang.org/tsconfig/types.html)

### 4.2 Restrict typeRoots

**Impact: MEDIUM-HIGH**

Restricting `typeRoots` reduces filesystem scanning for declarations.

**Incorrect (default typeRoots):**

```json
{
  "compilerOptions": {}
}
```

**Correct (restricted typeRoots):**

```json
{
  "compilerOptions": {
    "typeRoots": ["./types", "./node_modules/@types"]
  }
}
```

Reference: [typeRoots option](https://www.typescriptlang.org/tsconfig)

### 4.3 Skip Library Declaration Checking

**Impact: MEDIUM-HIGH**

`skipLibCheck` avoids re-checking stable dependency declarations.

**Incorrect (full lib checking):**

```json
{
  "compilerOptions": {
    "skipLibCheck": false
  }
}
```

**Correct (skip lib checking):**

```json
{
  "compilerOptions": {
    "skipLibCheck": true
  }
}
```

Reference: [skipLibCheck option](https://www.typescriptlang.org/tsconfig)

### 4.4 Control Automatic Type Acquisition

**Impact: MEDIUM-HIGH**

`typeAcquisition` lets JS projects avoid pulling in unnecessary @types packages.

**Incorrect (implicit type acquisition):**

```json
{
  "typeAcquisition": { }
}
```

**Correct (typeAcquisition disabled):**

```json
{
  "typeAcquisition": {
    "enable": false
  }
}
```

Reference: [typeAcquisition option](https://www.typescriptlang.org/tsconfig/typeAcquisition.html)

### 4.5 Disable Filename-Based Type Acquisition

**Impact: MEDIUM-HIGH**

Disable filename-based acquisition to avoid surprise @types downloads.

**Incorrect (filename-based acquisition on):**

```json
{
  "typeAcquisition": {
    "enable": true
  }
}
```

**Correct (filename-based acquisition off):**

```json
{
  "typeAcquisition": {
    "enable": true,
    "disableFilenameBasedTypeAcquisition": true
  }
}
```

Reference: [disableFilenameBasedTypeAcquisition](https://www.typescriptlang.org/tsconfig/disableFilenameBasedTypeAcquisition.html)

## 5. Type System Complexity

**Impact: CRITICAL**

Complex type expressions dominate compile time. Keep public types simple, named, and cache-friendly.

### 5.1 Annotate Exported APIs

**Impact: CRITICAL**

Exported functions and values benefit from named types so declaration emit does less work.

**Incorrect (anonymous exported type):**

```ts
export const config = {
  retries: 3,
  headers: { accept: "application/json" }
}
```

**Correct (named exported type):**

```ts
export interface Config {
  retries: number
  headers: { accept: string }
}

export const config: Config = {
  retries: 3,
  headers: { accept: "application/json" }
}
```

Reference: [TypeScript Performance wiki](https://github.com/microsoft/TypeScript/wiki/Performance)

### 5.2 Add Explicit Return Types

**Impact: CRITICAL**

Explicit return types keep inferred types small and stable, speeding up checking.

**Incorrect (inferred return type):**

```ts
export function makeUser(id: string) {
  return { id, createdAt: new Date() }
}
```

**Correct (explicit return type):**

```ts
export interface User {
  id: string
  createdAt: Date
}

export function makeUser(id: string): User {
  return { id, createdAt: new Date() }
}
```

Reference: [TypeScript Performance wiki](https://github.com/microsoft/TypeScript/wiki/Performance)

### 5.3 Name Complex Types

**Impact: CRITICAL**

Named types make relationships cacheable and reduce re-computation of large anonymous types.

**Incorrect (inline complex type):**

```ts
type Result = Promise<{ data: { id: string; meta: { tags: string[] } } }>

export function load(): Result {
  return fetchData()
}
```

**Correct (named complex type):**

```ts
interface Meta { tags: string[] }
interface Data { id: string; meta: Meta }
export type Result = Promise<Data>

export function load(): Result {
  return fetchData()
}
```

Reference: [TypeScript Performance wiki](https://github.com/microsoft/TypeScript/wiki/Performance)

### 5.4 Avoid Deep Intersection Chains

**Impact: CRITICAL**

Interfaces flatten and cache relationships more effectively than long intersection chains.

**Incorrect (intersection chain):**

```ts
type User = Base & { id: string } & { name: string }
```

**Correct (flattened interface):**

```ts
interface User extends Base {
  id: string
  name: string
}
```

Reference: [TypeScript Performance wiki](https://github.com/microsoft/TypeScript/wiki/Performance)

### 5.5 Avoid Huge Unions in Public APIs

**Impact: CRITICAL**

Large unions are expensive to relate. Use a base type in broad APIs and narrow locally.

**Incorrect (large union API):**

```ts
type Mode = "on" | "off" | "auto" | "manual" | "test" | "debug" | "safe" | "fast"

export function setMode(mode: Mode) {}
```

**Correct (base type plus narrowing):**

```ts
type KnownMode = "on" | "off" | "auto"

export function setMode(mode: string) {
  if (mode === "on" || mode === "off" || mode === "auto") {
    // narrow locally
  }
}
```

Reference: [TypeScript Performance wiki](https://github.com/microsoft/TypeScript/wiki/Performance)

### 5.6 Export Named Types for Declarations

**Impact: CRITICAL**

Explicitly export named types to avoid large anonymous types in declarations.

**Incorrect (implicit import() types):**

```ts
// foo.ts
export function makeRequest() {
  return other()
}
```

**Correct (named export types):**

```ts
// foo.ts
import type { Result } from "./types"

export function makeRequest(): Result {
  return other()
}
```

Reference: [TypeScript Performance wiki](https://github.com/microsoft/TypeScript/wiki/Performance)

## 6. Declaration Emit & Public API

**Impact: MEDIUM-HIGH**

Declaration emit can be a bottleneck for large libraries. Use explicit options to keep .d.ts small and fast to generate.

### 6.1 Emit Declarations Only When Needed

**Impact: MEDIUM-HIGH**

`emitDeclarationOnly` skips JS output and speeds up declaration-only builds.

**Incorrect (full JS emit):**

```json
{
  "compilerOptions": {
    "declaration": true
  }
}
```

**Correct (declaration-only emit):**

```json
{
  "compilerOptions": {
    "declaration": true,
    "emitDeclarationOnly": true
  }
}
```

Reference: [emitDeclarationOnly option](https://www.typescriptlang.org/tsconfig/emitDeclarationOnly.html)

### 6.2 Use declarationDir for Outputs

**Impact: MEDIUM-HIGH**

`declarationDir` isolates declaration emit and avoids mixing outputs.

**Incorrect (mixed output):**

```json
{
  "compilerOptions": {
    "declaration": true
  }
}
```

**Correct (declarationDir set):**

```json
{
  "compilerOptions": {
    "declaration": true,
    "declarationDir": "./dist/types"
  }
}
```

Reference: [declarationDir option](https://www.typescriptlang.org/tsconfig)

### 6.3 Strip Internal Types

**Impact: MEDIUM-HIGH**

`stripInternal` reduces public surface area and declaration size.

**Incorrect (internal APIs exported):**

```ts
/** @internal */
export const hidden = 1

export function api() {
  return hidden
}
```

**Correct (internal APIs stripped):**

```ts
/** @internal */
export const hidden = 1

export function api() {
  return 1
}
// build with stripInternal: true
```

Reference: [stripInternal option](https://www.typescriptlang.org/tsconfig/stripInternal.html)

### 6.4 Enable isolatedDeclarations

**Impact: MEDIUM-HIGH**

`isolatedDeclarations` ensures exports are explicit so tools can emit .d.ts quickly.

**Incorrect (implicit exports):**

```ts
export const value = makeValue()
```

**Correct (annotated exports):**

```ts
export const value: Value = makeValue()
```

Reference: [isolatedDeclarations option](https://www.typescriptlang.org/tsconfig/isolatedDeclarations.html)

### 6.5 Use --noCheck with isolatedDeclarations

**Impact: MEDIUM-HIGH**

With `isolatedDeclarations`, `--noCheck` can emit .d.ts faster during iteration.

**Incorrect (full typecheck for emit):**

```bash
tsc --declaration --emitDeclarationOnly
```

**Correct (noCheck emit):**

```bash
tsc --declaration --emitDeclarationOnly --noCheck
```

Reference: [TypeScript 5.6 release notes](https://devblogs.microsoft.com/typescript/announcing-typescript-5-6/)

## 7. Editor/tsserver Performance

**Impact: MEDIUM-HIGH**

Large composite projects can overwhelm the language server. Use tsserver-specific options to reduce work.

### 7.1 Disable Referenced Project Load

**Impact: MEDIUM-HIGH**

`disableReferencedProjectLoad` prevents eager loading of all projects in the editor.

**Incorrect (eager loading):**

```json
{
  "compilerOptions": { }
}
```

**Correct (on-demand loading):**

```json
{
  "compilerOptions": {
    "disableReferencedProjectLoad": true
  }
}
```

Reference: [disableReferencedProjectLoad option](https://www.typescriptlang.org/tsconfig/disableReferencedProjectLoad.html)

### 7.2 Disable Solution Searching

**Impact: MEDIUM-HIGH**

`disableSolutionSearching` improves responsiveness in large composite projects.

**Incorrect (solution searching on):**

```json
{
  "compilerOptions": { }
}
```

**Correct (solution searching off):**

```json
{
  "compilerOptions": {
    "disableSolutionSearching": true
  }
}
```

Reference: [disableSolutionSearching option](https://www.typescriptlang.org/tsconfig/disableSolutionSearching.html)

### 7.3 Disable Source-of-Project Redirect

**Impact: MEDIUM-HIGH**

`disableSourceOfProjectReferenceRedirect` keeps tsserver from loading source across project boundaries.

**Incorrect (source redirect on):**

```json
{
  "compilerOptions": { }
}
```

**Correct (source redirect off):**

```json
{
  "compilerOptions": {
    "disableSourceOfProjectReferenceRedirect": true
  }
}
```

Reference: [disableSourceOfProjectReferenceRedirect option](https://www.typescriptlang.org/tsconfig/disableSourceOfProjectReferenceRedirect.html)

### 7.4 Use Project References for Editors

**Impact: MEDIUM-HIGH**

Splitting projects reduces tsserver memory use and speeds up navigation.

**Incorrect (single giant project):**

```json
{
  "include": ["src", "packages"]
}
```

**Correct (referenced projects):**

```json
{
  "files": [],
  "references": [
    { "path": "packages/core" },
    { "path": "packages/ui" }
  ]
}
```

Reference: [Project References](https://www.typescriptlang.org/docs/handbook/project-references.html)

### 7.5 Use a Solution tsconfig

**Impact: MEDIUM-HIGH**

A solution tsconfig with `files: []` avoids accidental double compilation.

**Incorrect (solution compiles sources):**

```json
{
  "include": ["src"]
}
```

**Correct (solution only references):**

```json
{
  "files": [],
  "references": [
    { "path": "./packages/core" },
    { "path": "./packages/ui" }
  ]
}
```

Reference: [Project References](https://www.typescriptlang.org/docs/handbook/project-references.html)

## 8. Diagnostics & Profiling

**Impact: MEDIUM**

Use compiler diagnostics to find slow paths and mis-scoped inputs before refactoring.

### 8.1 Use extendedDiagnostics

**Impact: MEDIUM**

`extendedDiagnostics` surfaces time spent in parsing, binding, and checking.

**Incorrect (no diagnostics):**

```json
{
  "compilerOptions": { }
}
```

**Correct (extended diagnostics enabled):**

```json
{
  "compilerOptions": {
    "extendedDiagnostics": true
  }
}
```

Reference: [extendedDiagnostics option](https://www.typescriptlang.org/tsconfig/extendedDiagnostics.html)

### 8.2 Use diagnostics for Quick Stats

**Impact: MEDIUM**

`diagnostics` is a lighter-weight view of compiler timings.

**Incorrect (no diagnostics):**

```json
{
  "compilerOptions": { }
}
```

**Correct (diagnostics enabled):**

```json
{
  "compilerOptions": {
    "diagnostics": true
  }
}
```

Reference: [diagnostics option](https://www.typescriptlang.org/tsconfig/diagnostics.html)

### 8.3 Use explainFiles

**Impact: MEDIUM**

`explainFiles` helps identify unexpected inputs that slow builds.

**Incorrect (unclear inputs):**

```json
{
  "compilerOptions": { }
}
```

**Correct (explainFiles enabled):**

```json
{
  "compilerOptions": {
    "explainFiles": true
  }
}
```

Reference: [explainFiles option](https://www.typescriptlang.org/tsconfig/explainFiles.html)

### 8.4 Use traceResolution

**Impact: MEDIUM**

`traceResolution` prints module resolution steps for debugging.

**Incorrect (no resolution trace):**

```json
{
  "compilerOptions": { }
}
```

**Correct (traceResolution enabled):**

```json
{
  "compilerOptions": {
    "traceResolution": true
  }
}
```

Reference: [traceResolution option](https://www.typescriptlang.org/tsconfig/traceResolution.html)

### 8.5 Generate a Compiler Trace

**Impact: MEDIUM**

`generateTrace` produces traces to analyze compiler work in detail.

**Incorrect (no trace):**

```bash
tsc -p .
```

**Correct (generateTrace enabled):**

```bash
tsc -p . --generateTrace trace/
```

Reference: [generateTrace option](https://www.typescriptlang.org/tsconfig/generateTrace.html)

### 8.6 List Program Files

**Impact: MEDIUM**

`listFiles` prints all files in the compilation, useful for scope audits.

**Incorrect (unknown inputs):**

```json
{
  "compilerOptions": { }
}
```

**Correct (listFiles enabled):**

```json
{
  "compilerOptions": {
    "listFiles": true
  }
}
```

Reference: [TSConfig reference](https://www.typescriptlang.org/tsconfig)
