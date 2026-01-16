# Sections

This file defines all sections, their ordering, impact levels, and descriptions.
The section ID (in parentheses) is the filename prefix used to group rules.

---

## 1. Measurement & Profiling (prof)

**Impact:** CRITICAL
**Description:** Measure before optimizing. Go's benchmark and profiling tools identify real hot paths.

## 2. Allocation & Data Structures (alloc)

**Impact:** HIGH
**Description:** Allocation-heavy code increases GC pressure. Preallocate and use slice/map primitives effectively.

## 3. Strings, Bytes & Encoding (bytes)

**Impact:** HIGH
**Description:** Hot-path string and byte manipulation benefits from buffer reuse and explicit growth.

## 4. Concurrency & Synchronization (conc)

**Impact:** HIGH
**Description:** Unbounded concurrency and lock contention create tail latency. Use bounded work and appropriate locks.

## 5. GC & Memory Limits (gc)

**Impact:** HIGH
**Description:** GC pressure and memory limits dominate tail latency in Go services. Tune GC based on workload.

## 6. I/O & Networking (io)

**Impact:** HIGH
**Description:** I/O dominates latency in most services. Use buffering, streaming, and reusable clients.

## 7. Runtime & Scheduling (rt)

**Impact:** MEDIUM
**Description:** Scheduling behavior and timers can waste CPU. Prefer blocking on channels over busy loops.

## 8. Work Avoidance & Caching (work)

**Impact:** MEDIUM
**Description:** Avoid repeated work in hot paths by caching derived data and minimizing per-request setup.
