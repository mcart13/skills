# Sections

This file defines all sections, their ordering, impact levels, and descriptions.
The section ID (in parentheses) is the filename prefix used to group rules.

---

## 1. Build Profiles & Codegen (build)

**Impact:** CRITICAL
**Description:** Release profiles and codegen settings have the largest impact on runtime speed and binary size.

## 2. Benchmarking & Measurement (bench)

**Impact:** HIGH
**Description:** Accurate measurements require optimized builds and optimizer-resistant benchmarks.

## 3. Allocation & Ownership (alloc)

**Impact:** HIGH
**Description:** Preallocating and borrowing reduce allocator churn and copies.

## 4. Data Structures & Layout (data)

**Impact:** MEDIUM-HIGH
**Description:** Choosing the right data structure often yields the largest wins. Prefer cache-friendly collections.

## 5. Iteration & Algorithms (iter)

**Impact:** MEDIUM
**Description:** Iterator pipelines are lazy and avoid intermediate allocations when used directly.

## 6. Concurrency & Synchronization (sync)

**Impact:** MEDIUM
**Description:** Synchronization choices affect contention and throughput. Use the right primitives and keep critical sections short.

## 7. I/O & Buffering (io)

**Impact:** MEDIUM
**Description:** Small I/O operations are expensive; use buffering and batch reads/writes.

## 8. Unsafe & Low-Level (unsafe)

**Impact:** LOW
**Description:** Unsafe tools can unlock performance but must preserve invariants and safety.
