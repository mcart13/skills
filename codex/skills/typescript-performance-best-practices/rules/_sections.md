# Sections

This file defines all sections, their ordering, impact levels, and descriptions.
The section ID (in parentheses) is the filename prefix used to group rules.

---

## 1. Build Graph & Incremental (build)

**Impact:** CRITICAL
**Description:** Large TypeScript repos are bottlenecked by the project graph. Use references and incremental builds to avoid full re-checks.

## 2. Program Scope & Inputs (scope)

**Impact:** HIGH
**Description:** Misconfigured input globs are a top source of slow builds. Keep the program scope tight and auditable.

## 3. Module Resolution & Imports (resolve)

**Impact:** HIGH
**Description:** Module resolution can dominate compile time in large projects. Use modern resolution and keep paths explicit.

## 4. Type Acquisition & Lib Checks (types)

**Impact:** MEDIUM-HIGH
**Description:** Automatic type acquisition and lib checking can dominate editor and build time. Keep global types explicit.

## 5. Type System Complexity (type)

**Impact:** CRITICAL
**Description:** Complex type expressions dominate compile time. Keep public types simple, named, and cache-friendly.

## 6. Declaration Emit & Public API (dts)

**Impact:** MEDIUM-HIGH
**Description:** Declaration emit can be a bottleneck for large libraries. Use explicit options to keep .d.ts small and fast to generate.

## 7. Editor/tsserver Performance (tsserver)

**Impact:** MEDIUM-HIGH
**Description:** Large composite projects can overwhelm the language server. Use tsserver-specific options to reduce work.

## 8. Diagnostics & Profiling (diag)

**Impact:** MEDIUM
**Description:** Use compiler diagnostics to find slow paths and mis-scoped inputs before refactoring.
