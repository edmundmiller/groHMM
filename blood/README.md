# Blood dgamma cache for groHMM

Based on bioc/groHMM `d83ee48` (1.39.0), whose `src/`, `R/` and `NAMESPACE` match 1.37.0.

[nf-core/nascent#249](https://github.com/nf-core/nascent/issues/249): Baum–Welch training in
`detectTranscripts()` spends most of its time in `dGAMMA`, which calls R's `dgamma` again and
again with the same observation and the same two state parameters. This branch caches those
log densities. The cache is written in [Blood](https://github.com/anomalyco/blood) and linked
into groHMM's shared library as a static archive.

## How it works

- `gamma_cache/cache.blood` owns the cache logic: for each integer observation `1..=4096`
  (read count + 1) it keeps two slots of `(shape bits, scale bits, log-density bits)`, newest
  first, which is 192 KiB in total. A lookup hits only when shape and scale match bit for bit,
  so a hit returns exactly the double R's `dgamma` returned for those inputs.
- `src/hmmHeader.h` keeps groHMM's `dGAMMA` signature. With `GROHMM_GAMMA_CACHE` defined it asks
  Blood first. On a miss it calls R's `dgamma` as before and stores the result. Fractional,
  out-of-range and NaN observations always miss. NaN densities are never stored, so R's
  warning for invalid parameters still appears on every call. Initialization, arithmetic order,
  convergence and decoding are unchanged.
- The storage is a zeroed C array in `src/hmmMiscFunctions.c`. A zero shape word means "empty",
  so shape `+0.0` is never cached. groHMM's C code is single-threaded. `mclapply` workers are
  forked processes, so each one has its own copy.
- `R_init_groHMM` refuses to load if Blood's storage size and the C array disagree.

## Build

`src/Makevars` runs `blood build` for the static archive and header, so `R CMD INSTALL` needs
the Blood toolchain on `PATH`, or `BLOOD=/path/to/blood`. Alternatively set
`GAMMA_CACHE_PREBUILT` to a directory with `libgamma_cache.a` and `gamma_cache.h` built
elsewhere; `container/Dockerfile` does this to pin a build for nf-core/nascent. Built and tested with Blood 0.0.19
on macOS arm64. Blood's static archives also target Linux x86-64 and arm64, but this branch
has not been built there yet.

groHMM 1.37.0 itself, with or without this change, does not compile against R 4.5 headers
(`const int false` in `DecayAlgorithm.c`) or under clang's default C23 mode. Build with
R <= 4.4 and `CFLAGS += -std=gnu17`.

## Tests

```sh
cd blood/gamma_cache && blood test && blood check && blood lint
blood/validate/regression.sh STOCK_LIB CACHED_LIB   # real C path vs stock, byte-identical
```

`regression.R` runs three fits in one process (parameters change, then return to the first
set) on counts that hit the first and last cached observations, the first uncached one, a
fractional value and repeats. The Blood unit tests cover cache semantics directly. Each of
these deliberately broken caches fails at least one of the two suites:

| Mutant | Caught by |
| --- | --- |
| Hit ignores shape and scale | both |
| Observations 4095 and 4096 share a slot | regression |
| Fractional observations cached | regression |
| Only one way checked (extra misses only) | unit tests |
| NaN densities stored | unit tests |

## Validation harness

```sh
blood/validate/run.sh WORK STOCK_LIB CACHED_LIB GXF BAM...      # 63 paired fits
blood/validate/compare.sh WORK STOCK_LIB CACHED_LIB GXF NASCENT BAM...
```

`run.sh` prepares windows and consensus annotations once. It then runs every point of
nascent's grid (UTS 5..45 by 5 × LtProbB -100..-400 by 50) as a separate `Rscript`, stock
first, one fit at a time. `compare.sh` checks that every serialized fit and Baum–Welch trace
is byte-identical and that the merged tuning tables match. It then runs nascent's own
`bin/grohmm_transcriptcalling.R` (threshold 1) with each build and compares the raw
transcripts, final BED, evaluation and density outputs byte for byte, before summarizing
time and peak RSS.

## Boundary cost

Each `dGAMMA` hit is one exported Blood call, about 19 ns on an M-series Mac against roughly
2 ns for an inline C table. Most of that is Blood's export guard: a trap-guard reset, `setjmp`,
thread-local runtime entry and exit. Sampling a cached fit put about two-thirds of the
remaining time in that boundary rather than in the cache lookup itself.

## Pinned container for nf-core/nascent

`container/Dockerfile` at `392bebf` was built with Wave into
`quay.io/nf-core/grohmm-blood:59307a7f8df78ecd`
(`sha256:85dbbd8da15437ceef95bebd306c16658a94f8d4a186fe04ad7f8065c984d4d2`), with `BLOOD_CPU=generic`. The build runs the
Blood unit tests, rebuilds groHMM inside `community.wave.seqera.io/library/grohmm:833aa94cad4202ac`
with its own conda compiler, and fails unless `validate/regression.R` gives byte-identical output
before and after.
