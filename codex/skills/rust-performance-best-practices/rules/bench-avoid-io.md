---
title: Avoid I/O in Microbenchmarks
impact: HIGH
impactDescription: I/O variance is 10-1000x greater than CPU variance, masks real performance
tags: bench, io, measurement, microbenchmark, variance
---

## Avoid I/O in Microbenchmarks

Microbenchmarks measure CPU-bound work in isolation. Including I/O (file reads, network, printing, logging) introduces massive variance that drowns out the signal you're trying to measure. A single println! can take longer than millions of CPU operations, making your benchmark useless for detecting small improvements.

**Impact**: I/O in benchmarks:

- Variance: 10-1000x higher than pure CPU work
- Timing: I/O can be 1000x slower than the operation you're measuring
- Noise: System load, disk cache state affect results unpredictably
- Masking: 50% CPU improvement invisible when I/O dominates

**The problem visualized:**

```
Pure CPU benchmark (good):
  Run 1: 1.23 µs
  Run 2: 1.25 µs
  Run 3: 1.24 µs
  Variance: 2%

CPU + println! (bad):
  Run 1: 45.2 µs
  Run 2: 123.7 µs  (buffer flush happened)
  Run 3: 52.1 µs
  Run 4: 891.3 µs  (OS scheduler interfered)
  Variance: 2000%

Your 20% improvement? Invisible in the noise.
```

**Incorrect (I/O in benchmark loop):**

```rust
fn bench_with_io(c: &mut Criterion) {
    c.bench_function("with_io", |b| {
        b.iter(|| {
            let result = compute(black_box(42));
            println!("Result: {}", result);  // WRONG: I/O in benchmark
            result
        })
    });
}
// Results: 50-500 µs (mostly println! overhead)
// Variance: enormous
// Usefulness: zero
```

**Correct (pure computation):**

```rust
fn bench_pure(c: &mut Criterion) {
    c.bench_function("pure", |b| {
        b.iter(|| {
            let result = compute(black_box(42));
            black_box(result)
        })
    });
}
// Results: 150 ns
// Variance: low
// Usefulness: you can detect 5% improvements
```

**What counts as I/O:**

```rust
// ALL of these ruin microbenchmarks:
println!("{}", result);           // stdout
eprintln!("debug: {}", x);        // stderr
log::info!("computed {}", x);     // logging (even if "off", there's overhead)
file.write_all(&data)?;           // file I/O
file.read(&mut buf)?;             // file I/O
stream.write(&bytes)?;            // network
std::fs::read_to_string(path)?;   // file I/O
env::var("KEY")?;                 // can hit filesystem
```

**Handling setup I/O correctly:**

```rust
fn bench_with_setup_io(c: &mut Criterion) {
    // I/O in setup is FINE - it's not measured
    let data = std::fs::read_to_string("testdata.txt").unwrap();

    c.bench_function("process", |b| {
        b.iter(|| {
            // Pure CPU work here - no I/O
            process(black_box(&data))
        })
    });
}
```

**When you need I/O benchmarks:**

```rust
// For I/O benchmarks, use iter_batched to isolate setup
fn bench_file_write(c: &mut Criterion) {
    c.bench_function("file_write", |b| {
        b.iter_batched(
            // Setup: create fresh file (not measured)
            || tempfile::tempfile().unwrap(),
            // Benchmark: the actual write (measured)
            |mut file| {
                file.write_all(black_box(b"data")).unwrap();
                black_box(file)
            },
            BatchSize::SmallInput,
        )
    });
}
```

**Logging in benchmarks:**

```rust
// Problem: Even "disabled" logging has overhead
use log::info;

fn bench_with_logging(c: &mut Criterion) {
    // Even if log level is OFF, macro still evaluates some code
    c.bench_function("with_logging", |b| {
        b.iter(|| {
            let x = compute(black_box(42));
            info!("computed {}", x);  // Still has overhead!
            x
        })
    });
}

// Solution: Compile out logging for benchmarks
// Or just don't include logging in benchmark code
```

**Benchmarking I/O-heavy code:**

```rust
// For whole-system benchmarks including I/O, use hyperfine instead
// hyperfine './my_program input.txt'

// Or use Criterion with longer measurement times to average out I/O variance
fn bench_io_heavy(c: &mut Criterion) {
    let mut group = c.benchmark_group("io_heavy");
    group.measurement_time(Duration::from_secs(30));  // Long measurement
    group.sample_size(50);  // Fewer samples, each more representative

    group.bench_function("full_pipeline", |b| {
        b.iter(|| {
            // Accept that variance will be high
            full_pipeline_with_io()
        })
    });
}
```

**Isolating CPU work from I/O:**

```rust
// If your function mixes CPU and I/O, split it for proper benchmarking

// Original function (hard to benchmark)
fn process_file(path: &str) -> Result<Summary> {
    let data = std::fs::read_to_string(path)?;  // I/O
    let parsed = parse(&data);                   // CPU
    let result = analyze(parsed);                // CPU
    Ok(result)
}

// Split for benchmarking
fn bench_parsing(c: &mut Criterion) {
    let data = std::fs::read_to_string("test.txt").unwrap();  // Setup I/O
    c.bench_function("parse", |b| b.iter(|| parse(black_box(&data))));
}

fn bench_analysis(c: &mut Criterion) {
    let parsed = /* pre-parsed data */;
    c.bench_function("analyze", |b| b.iter(|| analyze(black_box(&parsed))));
}
```

**Common mistakes:**

1. **Debug printing in benchmarks**: Remove all println!/eprintln!
2. **Logging crates**: Even disabled logging has overhead
3. **File I/O in benchmark loop**: Read data in setup
4. **Tracing/metrics**: Disable for benchmarks
5. **Expecting low variance with I/O**: Accept high variance or avoid I/O

**The decision tree:**

```
Measuring CPU performance?
├── Yes → Remove ALL I/O from benchmark loop
│         Use setup for data loading
│         Use black_box for results
│
└── No, measuring I/O throughput?
    ├── Use hyperfine for whole-program timing
    ├── Or Criterion with iter_batched
    └── Expect and accept high variance
```

**References:**

- [Criterion.rs - Timing Loops](https://bheisler.github.io/criterion.rs/book/user_guide/timing_loops.html)
- [The Rust Performance Book - Benchmarking](https://nnethercote.github.io/perf-book/benchmarking.html)
