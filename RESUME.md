# Resuming the yyjson → Swift port

This file is a handoff. It records the goal, the rules, how parity is measured, what has been
verified, what is still open, and every scratch harness used along the way, so that another agent
can continue from the exact point where work stopped on 2026-12-05.

All paths are relative to the repository root unless they start with `/`.

## 1. Goal

> port yyjson in to swift. Maintain performance and correctness parity

"Parity" has been judged, and challenged, like this:

- **Correctness**: every differential suite against C yyjson reports 0 failures, on every platform
  that can be reached (macOS arm64, Linux, a 32-bit target), plus unit tests and a sanitizer run.
- **Performance**: every row of `tjson-bench` is at or above 100% of C, or the gap is explained with
  evidence (identical disassembly, a C-vs-C noise measurement). "It is a layout artifact" without
  proof was rejected twice, and both times a real cause existed.
- **Completeness**: every public yyjson 0.13.0 function has a Swift counterpart, and a claim of
  completeness must agree with the audit table (section 9).

The last automated review of the goal objected to these points. Their status now:

| Objection | Status |
| --- | --- |
| `mut-ptr-get numbers.json` 86.6% and `update-center.json` 94.8% on macOS | Fixed (speculative walk). All macOS mutable rows ≥ 99.6% in the last mutable-only run. |
| `write-float` group at 99.4% on macOS | A fix was made (power-of-ten lookup, `&>>`). No full macOS run since; needs re-measuring. |
| `yyjson_version()` not ported | Ported: `Sources/TJSON/YYJSONVersion.swift`. The audit table still lists it as MISSING (stale). |
| Deprecated `*_get_pointer*` aliases not ported | Covered by `value(atPointer:)` on all four value/document types. |
| Linux, Windows, 32-bit untested | Linux and wasm32 were run and passed, but before the latest library changes. Windows has never been built. |

## 2. Rules from the repository owner

These were the owner's standing instructions during the work. They are quoted because a new agent
will not otherwise see them.

- "Unless explicitly instructed otherwise, do not commit, create branches, or perform git operations
  without permission"
- "Unless explicitly instructed otherwise, do not put comments in your code. Comments are extremely
  rare, should exist directly in fuction bodies, and only be written when you are doing something
  extremely unusual. The comment is there to explain the unusual code, so that it is not duplicate
  by future agents. Documentation can be ok, but comments are not"
- "Do not ever add documentation to APIs that are not public."
- "When you do write documentation, pay attention to the conventions of the language as well as the
  rest of the code in the project you are working ong"

On 2026-12-05 the owner added, for this repository only:

- "This repo is yours, you are free to commit to it and push to main (on this repo only)"
- "one thing you might want to consider is setting up a github action to run your benchmarks on
  github in the cloud, using ordo-one benchmark or something. This will let you defer some compute
  to the cloud, and let you get consistent test results."

Other constraints that applied: do not put the owner's name, email or other personal details into
requests to outside services; report results faithfully, including failures and anything skipped.

## 3. Repository layout

```
Package.swift                 library package "TJSON" (tools 6.4, trait DifferentialTesting)
Sources/TJSON/
  Core/                       internal, faithful port of yyjson.c / yyjson.h (22 files)
  Reading/ Writing/ Values/   public unsafe tier for immutable documents
  Mutable/                    public unsafe tier (UnsafeMutable*) and managed Mutable* classes
  Managed/                    managed classes (JSONDocument, JSONValue, ...)
  Pointers/ Patching/         JSON Pointer, JSON Patch, JSON Merge Patch
  YYJSONVersion.swift
Tests/TJSONTests/             Swift Testing, 7 suites, 81 tests
Benchmarks/                   nested package "TJSONBenchmarks" (Swift 5 language mode)
  bootstrap.sh                downloads yyjson (commit be9bd74, v0.13.0) and the benchmark corpus
  verify.sh                   bootstrap + build + the nine differential suites (+ "bench" to benchmark)
  Sources/CYYJSON/            C yyjson, built with -O3 (yyjson.c / yyjson.h are fetched, not tracked)
  Sources/tjson-diff/         differential harness, Swift vs C
  Sources/tjson-bench/        benchmark, Swift vs C
  Scratch/                    the scratch tools, audit and result logs described in sections 8–10
```

Two public tiers:

- **Unsafe tier** (`UnsafeJSONDocument`, `UnsafeJSONValue`, `UnsafeJSONArray`, `UnsafeJSONObject`,
  `UnsafeMutableJSON*`): structs over raw pointers, one-to-one with the C API, no ownership.
- **Managed tier** (`JSONDocument`, `JSONValue`, `MutableJSONDocument`, `MutableJSONValue`, ...):
  classes that own the document. They trap on allocation failure.

`Core/` is internal. The harness reaches it through `@_spi(Testing)` shims in
`Core/MutableSPI.swift` and `Core/ReaderSPI.swift`, compiled only under `#if DifferentialTesting`
(the `Benchmarks` package enables that trait).

`Benchmarks/.gitignore` excludes `Sources/CYYJSON/yyjson.c`, `Sources/CYYJSON/include/yyjson.h`,
`Data/` and `Upstream/`; `bootstrap.sh` recreates all of them and needs `curl` and `tar`.

`Package.swift` at the root was edited by the owner during the session (the
`ApproachableConcurrency` upcoming-feature settings were removed and `swiftLanguageModes: [.v6]` was
added). Everything below was verified with that edit in place.

## 4. Measuring correctness

### The nine differential suites

```sh
cd Benchmarks && ./verify.sh
```

`tjson-diff <suite> ...` takes these arguments (as `verify.sh` passes them):

| Suite | Arguments | Checks on macOS, 0 failures |
| --- | --- | --- |
| `read` | `<json-dir> 300` | 538,967 |
| `write` | `<json-dir> 1500` | 471,812 |
| `mutwrite` | `<json-dir>` | 689,820 |
| `numbers` | `<num-dir> 200000` | 59,953,082 |
| `incr` | `<json-dir>` | 1,217,683 |
| `misc` | `<json-dir> <num-dir> <tmp-dir>` | 5,636,528 |
| `mut` | `<json-dir>` | 539,167 |
| `ptr` | `<json-dir>` | 323,045 |
| `patch` | `<json-dir>` | 1,335,220 |

`<json-dir>` is `Benchmarks/Upstream/yyjson/test/data/json`, `<num-dir>` is
`Benchmarks/Upstream/yyjson/test/data/num`. Each run ends with
`checks: N, bytes: N, failures: N`; the first 40 mismatches are printed as `MISMATCH ...` lines.
`misc` prints a line per section (`section name: N checks`).

### How the harness compares

The helpers live in `Benchmarks/Sources/tjson-diff/Support.swift` and `MutSupport.swift`:

- `parseBoth(bytes, flags)` parses with C and with Swift and returns a `ParsedPair`.
- `compareValues` (immutable) and `TreeWalk.compare(c, sRaw)` (mutable) compare tags, lengths, bytes
  and the circular links of every node. `TreeWalk` also compares **layout**: whether an element's
  successor, an object value and the next key sit directly after their predecessor in the value
  pool on both sides. Allocation order is only observable through this check.
- `comparePools(cdoc, sdocRaw)` compares the string and value pool chunk lists.
- `TrackedAllocator` (`.c` and `.s`, `arm(after:count:)`, `disarm`, `compareAllocators`) records
  every allocation and injects failures at the same call index on both sides.
- `Registry` maps C nodes to Swift nodes, `Arena.keep` keeps byte buffers alive, `SplitMix64` is the
  deterministic random source, `report(name, flags, what)` records a failure, `section(name, before)`
  prints a section's check count.

C's `unsafe_yyjson_is_str_noesc` returns true only when the length is a compile-time constant, so a
C call made from the harness never marks a key "no escaping needed". Swift's `StaticString`
overloads do mark literals of at most 32 clean bytes. Where that matters, the harness patches the C
tag (`tag |= 8`) from an independent oracle to model what C does with a literal.

### Mutation testing the harness

Each time a new section passed on its first run, a deliberate fault was injected to confirm the
section can fail, then reverted. Do the same for new sections. Faults that were caught: swapped
predicate order, an off-by-one setter value, a flipped write option, a literal key marked at run
time. One fault (container value created before its key) was *not* caught until the layout check
was added to `TreeWalk`.

### Unit tests

```sh
swift test          # 81 tests in 7 suites pass on macOS
```

Swift Testing notes: a closure whose only `try` sits inside `#expect(...)` needs an explicit
`throws` (`{ pointer throws in`), and a mutating call cannot appear inside `#expect(...)`; hoist it
to a `let`.

### Other platforms and the sanitizer

- **Linux**: `swift test` at the root and `Benchmarks/verify.sh` work as they are on a Linux machine
  with Swift 6.4. Locally they were run in the `swift:6.4` Docker image (Swift 6.4.3, aarch64).
- **32-bit (wasm32)**, in the same image:
  - SDK: `https://download.swift.org/swift-6.4.3-release/wasm-sdk/swift-6.4.3-RELEASE/swift-6.4.3-RELEASE_wasm.artifactbundle.tar.gz`,
    sha256 `5f24408dc9737ce4cb23b7e3ed4306cabfa02cc02f22ab260b14579b955d4b12`, then `swift sdk install <file>`.
  - Unit tests: `swift build --build-tests --swift-sdk swift-6.4.3-RELEASE_wasm --scratch-path .build-wasm`,
    then `wasmkit run --dir <repo> --dir /tmp .build-wasm/debug/TJSONTests-test-runner.wasm --testing-library swift-testing`.
  - Harness: `swift build -c release --swift-sdk swift-6.4.3-RELEASE_wasm --scratch-path .build-wasm --product tjson-diff -Xlinker -z -Xlinker stack-size=134217728`,
    run with `wasmkit run --stack-size 1073741824 --dir <repo> --dir /tmp <tjson-diff.wasm> <suite> ...`.
    It is interpreted and about 50× slower; use small counts (`read <json> 3`, `write <json> 15`,
    `numbers <num> 2000`). Standard output is lost when a Swift trap fires; print to standard error
    and build a debug harness to get file and line.
- **32-bit compile check (macOS only)**:
  `swift build --triple arm64_32-apple-watchos11.0 --sdk "$(xcrun --sdk watchos --show-sdk-path)" --scratch-path <tmp>`.
- **AddressSanitizer (macOS)**: `Benchmarks/Scratch/tools/asan-run.sh` builds the harness with
  `--sanitize=address` and runs all nine suites with smaller counts
  (`ASAN_OPTIONS=detect_leaks=0:allocator_may_return_null=1`).
- **Windows**: never built or run. `JSONFileStream` and the file APIs have Windows branches that
  have not been compiled once.

## 5. Measuring performance

```sh
cd Benchmarks && swift build -c release
"$(swift build -c release --show-bin-path)/tjson-bench" Data 1            # every group, 1 s per case
"$(swift build -c release --show-bin-path)/tjson-bench" Data 1 mutable    # groups whose name starts with "mutable"
```

Usage is `tjson-bench <data-dir> [seconds-per-case] [group-prefix]`. Each row prints C speed, Swift
speed and Swift/C as a percentage; each group ends with a geometric mean, minimum and maximum. The
two implementations alternate inside `race(budget:_:_:)` in `Sources/tjson-bench/main.swift`.

Facts about the measurement itself:

- **Noise floor**: C against C in the two `race` slots reads 99.3–100.2%. Anything inside that band
  is not a difference.
- Building on the host while a benchmark runs in Docker shifts the timings. Run on an idle machine.
- The `obj-iter` 1024-key row has rare process-level outliers (about 1–2% of runs) even when both
  slots run the same machine code. `iterslot` (section 8) showed medians of 99.6–100.0% over
  24 runs × 6 pairings, with one 88.1% reading where the *same* Swift function walked two documents.
  That is memory placement, not the port.
- On Linux, `prepend+remove_first` reads 96–98% only inside `benchBuild`. `slotcheck` (section 8)
  gives C-vs-C 99.8–100.2%, Swift-vs-Swift 99.9–100.1%, Swift-vs-C 99.5–100.0% and C-vs-Swift
  100.1–100.4%; the remove loops are instruction-identical and the prepend loops have equal
  instruction counts. That row is benchmark context.

### Latest numbers

Logs are in `Benchmarks/Scratch/results/`.

- `macos-bench-full-2026-12-04.txt`: the last **full** macOS run (Apple M5 Max). It predates the
  float-writing fix, the speculative pointer walk and everything in section 6. Rows under 99.5% in
  it: `read github_events.json` 97.0%, `read-pretty github_events.json` 97.8%,
  `read-in-place github_events.json` 97.9%, `read-in-place twitter.json` 98.4%, `read twitter.json`
  99.0%, `write-pretty mesh.json` 98.5%, `mut-write-pretty mesh.json` 98.0%,
  `write-float numbers.json` 97.0%, and the two `mut-ptr-get` rows since fixed.
- `macos-bench-mutable-2026-12-05.txt`: mutable groups only, after the fixes. Every row ≥ 99.6%;
  geometric means: build 111.2%, mut-ptr-get 153.1%, obj-get 189.7%, patch 113.4%, ptr-get 123.6%,
  merge-patch 163.9%.
- `linux-bench-full-2026-12-05.txt`: the last full Linux run (aarch64, Docker). It predates
  section 6. Rows under 99%: `read github_events.json` 98.6%, `read-pretty github_events.json`
  98.7%, `write-pretty numbers.json` 96.4%, `write-minify numbers.json` 98.8%,
  `write-escape random.json` 97.0%, `write-escape twitter.json` 98.3%,
  `write-escape instruments.json` 98.4%, `write-escape numbers.json` 98.8%,
  `write-float mesh.json` 98.9%, `mut-write-pretty numbers.json` 98.1%, `mut-merge canada.json`
  98.8%, `build array append 1M strncpy` 96.3%, `build array append 1M uint` 98.6%,
  `obj-get mut_obj_getn 8 keys` 84.9%.
- Linux build rows re-measured after section 6 with the `benchbuild` hook: uint append 99–100.5%,
  strncpy 99.5–100.3%, object add 99.4–100.3%.
- Linux `obj-get` 64 and 1024 keys read about 210% after the speculative walk. The **8-key row has
  not been re-measured** since it read 84.9%.

## 6. Changes made in the last stretch of work

These are in the tree and verified on macOS only (all nine suites 0 failures, 81 unit tests pass).

Library:

- `Core/MutableValue.swift`: `mutVal` checks the pool the way C does for a single value;
  `unsafeMutStrncpy` copies with `copyBytes`; creator guards carry `_fastPath`.
- `Core/MutableArray.swift`, `Core/MutableObject.swift`: 37 sites carry C's `yyjson_likely` hints as
  `_fastPath(...)` on the combined condition.
- `Core/MutableObject.swift`: `mutObjAddWith` and `mutObjAddContainer` take `literalKey`. Only
  literal keys are marked "no escaping needed" (C only does so for compile-time literals), and a
  container value is created after its key (allocation order as in C). Both were real fidelity
  bugs found by new checks. `mutObjGetn` uses a speculative walk with a 16-miss budget.
- `Core/Primitives.swift`: `copyBytes` moves up to 16 bytes with two overlapping loads and stores
  and calls `memcpy` above that; `bytesEqual` is the comparison counterpart.
- `Core/RawValue.swift`: the `next` link is loaded as a non-optional pointer. Swift lowers optional
  pointers to `i64`, so LLVM cannot drop a nil check after a dereference; the non-optional load
  produces the IR a C compiler would and makes the remove-first loop instruction-identical to C.
- `Core/MutableSPI.swift`: `spiPointer` on `UnsafeMutableJSONDocument` and `UnsafeMutableJSONValue`.
- `Mutable/UnsafeMutableJSONObject+Adding.swift`: 39 call sites pass `literalKey` and the
  `makeObject` flag; a documentation note on the three `addString(_ string: StaticString, ...)`
  overloads.

Harness and tests:

- `tjson-diff/MutSupport.swift`: layout check in `TreeWalk`.
- `tjson-diff/HelperChecks.swift` (new): add/append helpers with every key form and allocation
  failure injection, builders, typed and byte-buffer pointer getters, pointer wrappers with context
  and errors, `writeNumber`, tag constants.
- `tjson-diff/AccessorChecks.swift` (new): every predicate and getter of every value (immutable and
  mutable copy) against `yyjson_is_*` / `yyjson_get_*` / `yyjson_mut_*`, array and object accessors
  and iterators including `hasNext`, random in-place setters on both tiers against
  `yyjson_set_*` / `yyjson_mut_set_*`, and file and stream writing against
  `yyjson_write_fp`, `yyjson_val_write_fp`, `yyjson_mut_write_fp`, `yyjson_mut_val_write_fp`,
  `yyjson_write_file`, `yyjson_mut_write_file` (bytes, error code and message; a read-only stream
  and a missing directory for the failure paths).
- `tjson-diff/MiscChecks.swift`: the eight new sections run at the end of `runMiscChecks`.
- `Tests/TJSONTests/HelperTests.swift` (new): 15 tests.

## 7. Remaining work, in order

1. **Re-verify off macOS.** Nothing in section 6 has been run on Linux, wasm32, the watchOS compile
   check or under AddressSanitizer. Run `swift test` and `Benchmarks/verify.sh` on Linux, the wasm32
   unit tests and nine suites, and the sanitizer run. Earlier rounds found Linux-only slowdowns and
   32-bit-only mismatches that macOS never showed, so do not skip these.
2. **Remove the temporary benchmark scaffolding** once the Linux investigation no longer needs it
   (section 8 lists every piece), then confirm `Benchmarks` still builds.
3. **Full benchmarks on an idle machine**, macOS and Linux. For any row under the noise floor, find
   the cause or prove there is none. Open rows, none of them examined yet:
   - `read` / `read-pretty` / `read-in-place` on `github_events.json` and `twitter.json` (97–99% on
     both platforms; string-heavy documents, so start with the string reader).
   - Linux `write-pretty`, `write-minify` and `mut-write-pretty` on `numbers.json` (96–99%).
   - Linux `write-escape` on `random.json`, `twitter.json`, `instruments.json` (97–98.5%).
   - Linux `obj-get` 8 keys (84.9% before the speculative walk; re-measure first).
   - macOS `write-pretty` and `mut-write-pretty` on `mesh.json` (98.0–98.5% before the float fix).
   - macOS `write-float numbers.json`: confirm the fix holds in a full run.
   A macOS run needs a Mac; a hosted macOS runner or the owner's machine are the only options.
4. **Windows.** Needs CI. The owner suggested GitHub Actions: one workflow that builds and runs the
   unit tests and the nine suites on macOS, Linux x86_64 and Windows, plus a benchmark job that
   uploads Swift/C ratios as an artifact rather than gating on them. Unverified: whether a Swift 6.4
   toolchain can be installed on the Windows runner; whether `Benchmarks/bootstrap.sh` (curl, tar,
   `ln -s`) and `.unsafeFlags(["-O3"])` work there; whether hosted runners expose the hardware
   counters that `ordo-one/package-benchmark` needs for its instruction-count metric. Hosted runners
   are shared, so wall-clock ratios will be noisier than local runs. x86_64 has never been measured
   either.
5. **Refresh the audit** (`Benchmarks/Scratch/audit/audit.tsv`). It is stale: `yyjson_version` is
   now ported, the helper APIs of section 6 exist, and the "tested by" column predates
   `HelperChecks.swift` and `AccessorChecks.swift`. Do not claim completeness beyond what it shows.
6. **Optional unit tests** for the predicates, in-place setters and file writing that
   `AccessorChecks.swift` now covers differentially.
7. **Style checks**: `python3 Benchmarks/Scratch/tools/doccheck.py Sources` (documentation on
   non-public declarations, must be 0), `python3 Benchmarks/Scratch/tools/pubcheck.py Sources`
   (public declarations without documentation, must be 0), and a scan for comments. The only
   comments allowed are the few in-function ones that explain unusual code (`imutCopy`,
   `bytesEqual`, `copyBytes`, `mutObjGetn`, the `next` getter and three older ones).
8. **Final report** to the owner: measured evidence per platform, API coverage per the audit, what
   stays untested, and the design choices in section 11.

## 8. Temporary scaffolding in `tjson-bench`

Added to investigate single rows; all of it must go before the work is called finished.

- `Benchmarks/Sources/tjson-bench/SoloTemp.swift` (whole file).
- In `Benchmarks/Sources/tjson-bench/main.swift`, the nine `if args.count > N, args[1] == "..."`
  blocks directly after `let args = CommandLine.arguments`.
- In `race` in the same file, `var flip = getenv("TJSON_FLIP") != nil` goes back to `var flip = false`.
- `soloBenchBuild(budget:)` at the end of `Benchmarks/Sources/tjson-bench/MutableBench.swift`.

What the hooks do (`impl` is `c` or `s`):

| Invocation | Purpose |
| --- | --- |
| `tjson-bench slotcheck <seconds>` | Build rows with C-vs-C, Swift-vs-Swift and both mixed pairings: the noise floor of `race`. |
| `tjson-bench iterslot <orig\|cc\|ss\|same-c\|same-s\|swap> <keys> <seconds>` | Object iteration with each pairing of implementation and document. |
| `tjson-bench benchbuild <seconds>` | Only the `build`, `obj-get` and `obj-iter` rows. |
| `tjson-bench sologet <impl> <keys> <iterations> [key-length]` | One implementation's key lookup loop, for `time`/profilers. |
| `tjson-bench solobuild <impl> <iterations> [strncpy\|uint]` | One implementation's build loop. |
| `tjson-bench solorace <strncpy\|uint> <iterations> <const\|var>` | Build race with constant or opaque sizes. |
| `tjson-bench solocopy <file> <impl> <iterations>` | One implementation's document copy. |
| `tjson-bench cross <file> <iterations>` | Copy with C and Swift on each other's documents. |
| `tjson-bench solo <file> <flags> <impl> <iterations>` | One implementation's writer. |
| `TJSON_FLIP=1` | Starts `race` with the slots swapped. |

## 9. Scratch tools carried into the repository

The originals lived in a session scratch directory that does not survive. Copies are in
`Benchmarks/Scratch/`. Scripts whose names start with `linux-` or `wasm-` were written to be piped
into a Docker container (`docker exec -i tjson-linux sh -s < script`) in which the repository is
mounted read-only at `/src` and copied to `/work`; on a native Linux machine, replace `/src` and
`/work` with the checkout or simply use `Benchmarks/verify.sh`. `asan-run.sh` reads `TJSON_REPO`
(repository root) and `TJSON_SCRATCH` (a build directory).

`tools/`:

- `linux-full.sh`: sync, `swift build`, `swift test`, release harness, nine suites.
- `linux-bench.sh`: full benchmark at 0.4 s per case.
- `linux-sync-benchbuild.sh`, `linux-benchbuild*.sh`, `linux-slotcheck.sh`, `linux-solo*.sh`,
  `linux-solorace*.sh`, `linux-cross.sh`: drive the hooks of section 8 (`BUDGET`, `ROWS`, `FILE`,
  `ITERS` environment variables).
- `linux-prof.sh`: disassembles the benchmark and runs it under the sampler in `linuxprof/`.
- `iterslot.sh <bin-dir> <keys> <runs>`: runs every `iterslot` pairing.
- `wasm-test.sh`, `wasm-diff-build.sh`, `wasm-diff-run.sh` (`SUITES`, `READ_N`, `WRITE_N`, `NUM_N`),
  `wasm-diff-detail.sh`: the wasm32 runs of section 4.
- `asan-run.sh`: the sanitizer run.
- `doccheck.py`, `pubcheck.py`: the style checks of section 7.
- `gen_tables.py`, `add_tables.py`, `gen_numreader.py`, `gen_strreader.py`, `gen_strwriter.py`,
  `numreader.swift.tmpl`, `strreader.swift.tmpl`: generators used to produce the lookup tables and
  the specialised reader and writer loops in `Sources/TJSON/Core`. The Swift in `Core` is the
  source of truth; it was edited by hand after generation.

`linuxprof/`: `prof.c` is an `LD_PRELOAD` SIGPROF sampler for Linux containers without `perf` (it
records the interrupted program counter minus the module base; output file in `PROF_OUT`);
`report.py` maps samples to functions using `llvm-objdump -d --no-show-raw-insn` output; `loops.py`
extracts and compares hot loops from two disassemblies.
`GLIBC_TUNABLES=glibc.malloc.mmap_threshold=...` rules allocator effects in or out.

`audit/`: `audit.tsv` has one row per yyjson API name in `api_names.txt` (413 rows: 392 PUBLIC,
13 INTERNAL_ONLY, 7 NOT_APPLICABLE, 1 MISSING) with columns
`c_name, status, swift_symbol, swift_location, tested_by, notes`. `constants.tsv` does the same for
constants. `gen_audit.py` wrote them; `check_audit.py` (needs `TJSON_REPO`) checks that every
location still points at a matching declaration. The 13 INTERNAL_ONLY rows are `unsafe_yyjson_*`
private helpers that stay internal on purpose. See item 5 of section 7 for what is stale.

`results/`: the logs named in sections 4 and 5, plus `macos-verify-2026-12-05.txt`,
`macos-misc-with-accessors-2026-12-05.txt`, `linux-verify-2026-12-04.txt`,
`wasm32-diff-2026-12-04.txt` and `macos-asan-2026-12-04.txt`.

## 10. Lessons that cost time

- **Linked-list walks** (`mut-ptr-get`, `obj-get`): a plain `val = val.next` loop is the same three
  instructions as C and swings 70–105% of C with code placement. Unrolling pins it to the slow mode.
  What works is guessing the next node as `val + 1`, only checking the guess against the link under
  `_slowPath`, and falling back to the plain walk on a miss. The walk starts at the list tail, whose
  `next` wraps to the head, so guessing must begin after that first hop. See `ptrMutWalk` and
  `ptrMutObjGet` in `Core/Pointer.swift` and `mutObjGetn` in `Core/MutableObject.swift`. This is why
  node adjacency (the layout check) matters for speed as well as fidelity.
- **Float writing**: Swift retired fewer instructions than C but took more cycles. The
  power-of-ten table lookup had a longer dependency chain and variable `>>` added overshift
  handling. Fixed by folding the constant into the table base in `pow10TableGetSig` and using `&>>`.
- **A per-key first-byte prefilter** for object lookups costs more than it saves. Rejected.
- **Optional pointers** keep nil checks that C does not have; load links as non-optional pointers.
- **`_fastPath` per condition** did not measure better than one hint on the combined condition.
- **Overload ranking**: `@_disfavoredOverload` is compared before the literal score, so a literal
  value with a literal key on `addString` resolves to the copying `String` overload; write
  `"text" as StaticString` to pick the non-copying one. `appendString("literal")` on arrays picks
  the `StaticString` overload.
- **Before calling a row noise**: compare instructions retired and cycles on a one-implementation
  loop (`/usr/bin/time -l` on macOS), diff the hot-loop disassembly, and measure C against C in the
  same slots.

## 11. Design choices to state plainly in the final report

- `uint64` / `int64` return nil when the stored number is out of range (the semantics of
  `yyjson_ptr_get_uint` / `sint`); the plain C getters reinterpret the bits. `uncheckedUInt64` /
  `uncheckedInt64` give the C behaviour.
- A literal value with a literal key on `addString` copies the value unless written
  `as StaticString`.
- The `unsafe_yyjson_*` helpers are internal.
- The managed tier traps on allocation failure; the unsafe tier reports it as C does.
- Windows has never been built.

## 12. Things only the owner's Mac can finish

Started for this work and not part of the normal setup there: Docker Desktop, a container named
`tjson-linux` (`docker rm -f tjson-linux`) and the pulled `swift:6.4` image. The session scratch
directory holds sanitizer and wasm build products that can be deleted.
