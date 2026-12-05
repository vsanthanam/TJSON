# Resuming the yyjson → Swift port

This file is a handoff. It records the goal, the rules, how parity is measured, what has been
verified, what is still open, and the tools used along the way, so that another agent can continue
from the point where work stopped on 2026-12-05.

All paths are relative to the repository root unless they start with `/`.

## 1. Goal

> port yyjson to swift while maintain performance parity across platforms

"Parity" has been judged, and challenged, like this:

- **Correctness**: every differential suite against C yyjson reports 0 failures on every platform
  that can be reached, plus unit tests and a sanitizer run.
- **Performance**: every row of `tjson-bench` is at or above 100% of C, or the gap is explained with
  evidence (identical disassembly, a C-vs-C measurement). "It is a layout artifact" without proof
  was rejected twice, and both times a real cause existed.
- **Completeness**: every public yyjson 0.13.0 function has a Swift counterpart, and a claim of
  completeness must agree with the audit table (section 9).

Status of each:

| Criterion | Status |
| --- | --- |
| Correctness | Met on nine CI jobs (section 4): Linux x86_64 and aarch64, macOS arm64 and x86_64, Windows x86_64 and arm64, AddressSanitizer, wasm32, and a watchOS arm64_32 compile check. |
| Performance | Group means are at or above C on every platform. Individual rows fall under 100% on every platform; section 5 gives the control measurement that bounds what a single row can show, and lists the rows that fall outside it. |
| Completeness | `audit.tsv` has no MISSING row (section 9). |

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

For this repository only, the owner added:

- "This repo is yours, you are free to commit to it and push to main (on this repo only)"
- "If you want access to compute, you are free to create github actions on runners of various
  platforms and push directly to main, as this is your repository that you own, created just for
  you."

Other constraints that applied: do not put the owner's name, email or other personal details into
requests to outside services; report results faithfully, including failures and anything skipped.

## 3. Repository layout

```
Package.swift                 library package "TJSON" (tools 6.4, trait DifferentialTesting)
Sources/TJSON/
  Core/                       internal, faithful port of yyjson.c / yyjson.h
  Reading/ Writing/ Values/   public unsafe tier for immutable documents
  Mutable/                    public unsafe tier (UnsafeMutable*) and managed Mutable* classes
  Managed/                    managed classes (JSONDocument, JSONValue, ...)
  Pointers/ Patching/         JSON Pointer, JSON Patch, JSON Merge Patch
  YYJSONVersion.swift
Tests/TJSONTests/             Swift Testing, 7 suites, 81 tests
.github/workflows/ci.yml      correctness and a benchmark on every platform (section 4)
.github/workflows/bench.yml   benchmarks and profiles on chosen runners (section 5)
Benchmarks/                   nested package "TJSONBenchmarks" (Swift 5 language mode)
  bootstrap.sh                downloads yyjson (commit be9bd74, v0.13.0) and the benchmark corpus
  verify.sh                   bootstrap + build + the nine differential suites (+ "bench" to benchmark)
  Sources/CYYJSON/            C yyjson, built with -O3 (yyjson.c / yyjson.h are fetched, not tracked)
  Sources/CYYJSONControl/     the same yyjson.c compiled a second time under renamed symbols
  Sources/tjson-diff/         differential harness, Swift vs C
  Sources/tjson-bench/        benchmark, Swift vs C, and C vs its second build
  Scratch/                    scratch tools, audit and result logs (section 9)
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
`Sources/CYYJSONControl/rename.h` lists the 52 symbols `yyjson.c` exports; if the pinned yyjson
commit changes, regenerate it from `llvm-nm --defined-only --extern-only` on the CYYJSON object.

## 4. Measuring correctness

### The nine differential suites

```sh
cd Benchmarks && ./verify.sh
```

`tjson-diff <suite> ...` takes these arguments (as `verify.sh` passes them):

| Suite | Arguments | Checks, 0 failures |
| --- | --- | --- |
| `read` | `<json-dir> 300` | 538,967 |
| `write` | `<json-dir> 1500` | 471,812 |
| `mutwrite` | `<json-dir>` | 689,820 |
| `numbers` | `<num-dir> 200000` | 59,953,082 |
| `incr` | `<json-dir>` | 1,217,683 |
| `misc` | `<json-dir> <num-dir> <tmp-dir>` | 5,636,528 (5,633,504 on Windows) |
| `mut` | `<json-dir>` | 539,167 |
| `ptr` | `<json-dir>` | 323,045 |
| `patch` | `<json-dir>` | 1,335,220 |

`<json-dir>` is `Benchmarks/Upstream/yyjson/test/data/json`, `<num-dir>` is
`Benchmarks/Upstream/yyjson/test/data/num`. Each run prints `files: N` and ends with
`checks: N, bytes: N, failures: N`; the first 40 mismatches are printed as `MISMATCH ...` lines.
`misc` prints a line per section (`section name: N checks`). A run that finds no input files
prints `no files under <dir>` and exits with status 2.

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

On Windows the harness runs on a thread with a large stack, because it recurses once per nesting
level and the main thread has 1 MB.

### Mutation testing the harness

Each time a new section passed on its first run, a deliberate fault was injected to confirm the
section can fail, then reverted. Do the same for new sections. Faults that were caught: swapped
predicate order, an off-by-one setter value, a flipped write option, a literal key marked at run
time. One fault (container value created before its key) was *not* caught until the layout check
was added to `TreeWalk`.

### Unit tests

```sh
swift test          # 81 tests in 7 suites
```

Swift Testing notes: a closure whose only `try` sits inside `#expect(...)` needs an explicit
`throws` (`{ pointer throws in`), and a mutating call cannot appear inside `#expect(...)`; hoist it
to a `let`.

### CI

`.github/workflows/ci.yml` runs on every push to `main` and on manual dispatch (inputs: `seconds`
per benchmark case, `filter` group prefix). A newer push to the same branch cancels a run in
progress, so batch pushes to `main`. Jobs:

| Job | Runner | What it runs |
| --- | --- | --- |
| Linux x86_64, Linux aarch64 | `ubuntu-24.04`, `ubuntu-24.04-arm`, container `swift:6.4.3-noble` | unit tests, nine suites, benchmark |
| macOS arm64, macOS x86_64 | `macos-26`, `macos-15-intel` | unit tests, nine suites, benchmark |
| Windows x86_64, Windows arm64 | `windows-2025`, `windows-11-arm` | unit tests, nine suites, benchmark |
| AddressSanitizer | `ubuntu-24.04` | `Benchmarks/Scratch/tools/asan-run.sh`: nine suites with smaller counts, fails on any sanitizer report |
| wasm32 (32-bit) | `ubuntu-24.04` | unit tests and nine suites under wasmkit, with smaller counts for `read`, `write` and `numbers` |
| watchOS arm64_32 | `macos-26` | compile check of the library only |

Every job that runs the suites fails unless it sees nine `failures: 0` lines. The benchmark step
never gates. Logs are uploaded as artifacts and can be read without downloading:

```sh
gh api 'repos/<owner>/<repo>/actions/runs?per_page=5'
gh api repos/<owner>/<repo>/actions/runs/<run-id>/jobs
gh api repos/<owner>/<repo>/actions/jobs/<job-id>/logs
```

CI-RESULT-PLACEHOLDER

Things that were learned getting CI green:

- Windows: `fseek` takes a 32-bit offset; the harness needs the large-stack thread above.
- wasm32: WASI resolves a relative path only against a preopened `.`, so the job passes absolute
  data paths. Before that fix the file-driven suites ran on zero files and still printed
  `failures: 0`; that is why `tjson-diff` now refuses to run on an empty directory and the job
  prints the `files:` lines. The suites are interpreted and the job takes about 40 minutes.
- macOS: the job uses the newest Xcode that has Swift 6.4 and falls back to the swift.org
  toolchain. `macos-15-intel` runners are scarce; a job can wait 10 to 40 minutes for one.

### Running the other targets by hand

- **32-bit (wasm32)**: SDK
  `https://download.swift.org/swift-6.4.3-release/wasm-sdk/swift-6.4.3-RELEASE/swift-6.4.3-RELEASE_wasm.artifactbundle.tar.gz`,
  sha256 `5f24408dc9737ce4cb23b7e3ed4306cabfa02cc02f22ab260b14579b955d4b12`, then
  `swift sdk install <file>`. The build and run commands are in the `wasm32` job. Standard output
  is lost when a Swift trap fires; print to standard error and build a debug harness to get file
  and line.
- **32-bit compile check (macOS only)**:
  `swift build --triple arm64_32-apple-watchos11.0 --sdk "$(xcrun --sdk watchos --show-sdk-path)" --scratch-path <tmp>`.
- **AddressSanitizer**: `Benchmarks/Scratch/tools/asan-run.sh` reads `TJSON_REPO` (repository
  root) and `TJSON_SCRATCH` (a build directory) and uses
  `ASAN_OPTIONS=detect_leaks=0:allocator_may_return_null=1`.

## 5. Measuring performance

```sh
cd Benchmarks && swift build -c release
"$(swift build -c release --show-bin-path)/tjson-bench" Data 1            # every group, 1 s per case
"$(swift build -c release --show-bin-path)/tjson-bench" Data 1 read       # groups whose name starts with "read"
"$(swift build -c release --show-bin-path)/tjson-bench" Data 1 control    # the control groups
```

Usage is `tjson-bench <data-dir> [seconds-per-case] [group-prefix]`. The two implementations
alternate inside `race(budget:_:_:)` in `Sources/tjson-bench/main.swift`, so both run the same
number of iterations in one process. Each row prints C speed, Swift speed and two ratios: `mean`
(ratio of mean iteration times) and `best` (ratio of best iteration times). Each group ends with
the geometric mean, minimum and maximum of `best`. The prefix `mutable` selects every group defined
in `MutableBench.swift`.

### The control groups

`control-read`, `control-read-minified`, `control-read-pretty`, `control-write-minify`,
`control-write-pretty`, `control-write-float`, `control-write-escape` and `control-imut-mut-copy`
race C yyjson against `CYYJSONControl`, a second build of the same `yyjson.c` under renamed
symbols, each on a document it read itself. The two builds are instruction-identical (checked by
diffing their disassembly); only their addresses and the addresses of their data differ. The groups
run only when the prefix selects them.

They exist because the question "is this row slower, or is that placement?" kept coming up and
could not be answered by argument. They answer it by measurement: on every platform, two builds of
identical code differ by several percent on individual rows, the same rows in the same direction
on every round.

CONTROL-PLACEHOLDER

What follows from this:

- A single row a few percent under 100% is not evidence that the port is slower on that row. Ask
  whether the row falls outside what the control shows for that platform, and whether it does so on
  every round and on more than one microarchitecture.
- The earlier noise floor of 99.3–100.2% was measured with the same function in both slots. That
  measures the timer, not placement, and it understates what a row can show.
- The rule from section 1 still stands for anything outside the control spread: find the cause.
  Every such row found in this stretch had one (section 6).

### The Bench workflow

`.github/workflows/bench.yml` is dispatched by hand:

```sh
gh api -X POST repos/<owner>/<repo>/actions/workflows/bench.yml/dispatches -f ref=<branch> \
  -f 'inputs[runners]=ubuntu-24.04 macos-15-intel' -f 'inputs[filters]=read write-escape' \
  -f 'inputs[repeat]=3'
```

| Input | Meaning |
| --- | --- |
| `runners` | space-separated runner labels; default is all six |
| `filters` | space-separated group prefixes; empty runs every group except the controls |
| `seconds` | seconds per case, default 1 |
| `repeat` | number of rounds, default 1 |
| `profile` | jobs for `Benchmarks/Scratch/tools/ci-prof.sh` separated by `;` (Linux and macOS); replaces the benchmark |
| `build_flags` | extra arguments for `swift build` |

Runner CPUs seen: `ubuntu-24.04` is a lottery between AMD EPYC 7763 (Zen 3), EPYC 9V74 and Intel
Xeon 6975P-C; `ubuntu-24.04-arm` is Neoverse-N2; `macos-26` is a virtual Apple M1; `macos-15-intel`
is an i7-8700B (Coffee Lake); `windows-2025` is AMD Zen 4; `windows-11-arm` is Azure Cobalt 100.
All are shared virtual machines. Results repeat well within a run and less well between runs, so
compare rounds of one run and check a finding on a second run.

### Profiling on a runner

None of the runners, and not the development container either, expose hardware counters. Two
tools stand in:

- `ci-prof.sh` with a job `<dataset.json|all> <seconds> <group>` runs that group on one dataset
  under a sampler (`linuxprof/prof.c`) and prints the hottest functions, source lines and
  instructions, then every sampled instruction of the two hottest functions. C and Swift alternate
  in one process, so their sample counts compare directly. On Linux the sampler is a `SIGPROF`
  timer; on macOS that signal is only delivered when the thread enters the kernel, so there a
  second thread suspends the main thread and reads its program counter.
- A job that starts with `count` (Linux only) runs under callgrind instead and prints how often
  every instruction of the hottest yyjson function and the hottest TJSON function ran. Both run the
  same number of iterations, so equal work shows as equal counts and an extra instruction per
  element shows as one more line at the loop's count.

### Latest numbers

BENCH-PLACEHOLDER

## 6. Changes made in this stretch of work

Library, each found from a row that fell outside the noise on at least one platform:

- `Core/NumberWriter.swift`: the trim and rounding decisions of the binary-to-decimal conversion
  use bitwise operators and conditional moves as C does. The short-circuit operators they replaced
  stayed branches on x86-64 and mispredicted on random significands (`write-float` 73–91% of C on
  Linux x86_64 before, 104–107% after).
- `Core/MutableDocument.swift`, `valMutCopy`: the type dispatch tests the low type bits instead of
  comparing against four constants, which the optimizer had turned into a jump table (55–83% of C on
  Zen 3 and Coffee Lake for number-heavy documents). A second test for "array or object" sends
  every scalar straight to the next value; that removed one instruction per value (33 against C's
  32) which showed as 4–8% on flat number arrays on every x86-64 machine.
- `Core/Pointer.swift`: long immutable array walks in pointer lookups use an unrolled loop; the
  compact loop paid an extra add per element on the load-to-load chain (82–85% on x86-64).
- `Core/StringWriter.swift`: the escape scan records the offset of the first byte that needs
  attention and advances `src` and `cur` once after the scan. Advancing by a different constant at
  each early exit, as C does, kept every `src + k` live and made AArch64 use write-back loads for
  all sixteen bytes (`write-escape` and `write-minify` 89–97% on Neoverse-N2 for string-heavy
  documents). The multi-byte handlers advance the pointers before storing their output, which stops
  the optimizer from merging the advances of all handlers into one block fed by constants in
  registers (`write-escape random.json` 96.5% on ARM before, 100% after).

Harness, benchmark and CI:

- `tjson-diff` lists files without `FileManager.enumerator`, refuses an empty directory, and runs on
  a large stack on Windows.
- `tjson-bench`: the `mean` column, the control groups, group selection by name for the mutable
  groups, and a key length for the object benchmarks that the optimizer cannot see. With a
  compile-time key length the C side was specialised differently on each platform and the 8-key
  lookup row swung between 72% and 404% for reasons that had nothing to do with either library.
- All temporary probes listed in the previous version of this file are gone.
- The two workflows of sections 4 and 5.
- `Benchmarks/Scratch/audit/` was regenerated against the current sources.

## 7. Remaining work

Nothing is known to be broken. In order of value:

1. **Rows outside the control spread** listed under "Latest numbers" in section 5, if any are left
   that matter to the owner. Start with `ci-prof.sh` on the runner that shows the row.
2. **Controls for the mutable groups.** The control groups cover reading, writing and the
   immutable-to-mutable copy. The pointer, patch, merge and build groups have none; several of
   their C sides are header inline functions compiled into the benchmark itself.
3. **Optional unit tests** for the predicates, in-place setters and file writing that
   `AccessorChecks.swift` covers differentially.
4. **A machine with hardware counters.** Every remaining question about a single row would be
   settled faster with instructions retired, cycles and branch mispredictions than with samples.

Style checks to rerun after any change: `python3 Benchmarks/Scratch/tools/doccheck.py Sources`
(documentation on non-public declarations, must be 0) and
`python3 Benchmarks/Scratch/tools/pubcheck.py Sources` (public declarations without documentation).
`pubcheck.py` reports 210 declarations, all of them `@_spi(Testing)` shims in
`Core/MutableSPI.swift` and `Core/ReaderSPI.swift`; they are not public API and stay undocumented.
The only comments in the sources are in-function notes on code that looks wrong but is deliberate.

## 8. What the benchmark harness must not do

Lessons about the measurement itself, each of which produced a false result at least once:

- **Compile-time constants in the benchmark.** A constant key length or count is propagated into
  the C inline functions and changes what is being measured, differently per platform. Pass such
  values through `runtimeValue`.
- **Setup that runs when its group is not selected.** Building the documents of another group
  changes the heap and the timings of the selected one.
- **Reading one round.** A row can read 88% once and 130% on the next three runs. Use `repeat` and
  look at every round.
- **glibc heap trimming.** A process that allocates and frees two blocks of about 128 KB at the top
  of the heap makes glibc shrink and grow the heap with `brk` on every iteration. Whether that
  happens depends on what was allocated before, not on the code under test.
  `MALLOC_TRIM_THRESHOLD_=268435456` rules it in or out.
- **Sample totals on a coarse timer.** With a 4 ms tick the Linux sampler collects about 250
  samples per second, too few to compare two functions; the runners sample faster than the
  development container did.

## 9. Scratch tools

`Benchmarks/Scratch/tools/`:

- `ci-prof.sh`: the profiling jobs of section 5. Environment: `PROF_JOBS`, `PROF_TOP`.
- `asan-run.sh`: the sanitizer run.
- `doccheck.py`, `pubcheck.py`: the style checks of section 7.
- `linux.sh`, `linux-full.sh`, `linux-bench.sh`, `wasm-test.sh`, `wasm-diff-build.sh`,
  `wasm-diff-run.sh`, `wasm-diff-detail.sh`: written to be piped into a Docker container named
  `tjson-linux` with the repository mounted at `/src`. CI replaced them; they are kept for running
  the same steps on a machine with Docker.
- `gen_tables.py`, `add_tables.py`, `gen_numreader.py`, `gen_strreader.py`, `gen_strwriter.py`,
  `numreader.swift.tmpl`, `strreader.swift.tmpl`: generators used to produce the lookup tables and
  the specialised reader and writer loops in `Sources/TJSON/Core`. The Swift in `Core` is the
  source of truth; it was edited by hand after generation.

`Benchmarks/Scratch/linuxprof/`: `prof.c` is the preloaded sampler (output file in `PROF_OUT`);
`hot.py <samples> <disassembly> <top> [functions]` is the report `ci-prof.sh` prints; `instr.py`
is the callgrind report; `report.py`, `lines.py` and `loops.py` are older helpers that map samples
to functions and compare hot loops of two disassemblies.

`Benchmarks/Scratch/audit/`: `audit.tsv` has one row per yyjson API name in `api_names.txt` (413
rows: 393 PUBLIC, 13 INTERNAL_ONLY, 7 NOT_APPLICABLE, no MISSING) with columns
`c_name, status, swift_symbol, swift_location, tested_by, notes`. `constants.tsv` does the same for
constants (145 rows: 125 PUBLIC, 15 NOT_APPLICABLE, 5 INTERNAL_ONLY). `gen_audit.py` wrote them;
`check_audit.py` (needs `TJSON_REPO`) checks that every location still points at a matching
declaration. The 13 INTERNAL_ONLY rows are `unsafe_yyjson_*` private helpers that stay internal on
purpose.

`Benchmarks/Scratch/results/`: RESULTS-PLACEHOLDER

## 10. Lessons about the generated code

- **Linked-list walks** (`mut-ptr-get`, `obj-get`): a plain `val = val.next` loop is the same three
  instructions as C and swings 70–105% of C with code placement. Unrolling pins it to the slow mode.
  What works is guessing the next node as `val + 1`, only checking the guess against the link under
  `_slowPath`, and falling back to the plain walk on a miss. The walk starts at the list tail, whose
  `next` wraps to the head, so guessing must begin after that first hop. See `ptrMutWalk` and
  `ptrMutObjGet` in `Core/Pointer.swift` and `mutObjGetn` in `Core/MutableObject.swift`. This is why
  node adjacency (the layout check) matters for speed as well as fidelity.
- **Jump tables**: a `switch` or an `if` chain over four or more constants becomes an indirect
  jump. In a loop that runs a few instructions per element that costs more than a chain of
  conditional branches on Zen 3 and Coffee Lake. Test bits instead.
- **Short-circuit operators and ternaries** stay branches on x86-64 where C's `&`, `|` and
  conditional expressions became conditional moves. On data-dependent conditions write the bitwise
  form.
- **Write-back addressing on AArch64**: when `p + k` is needed after a loop exit, the compiler may
  advance `p` inside the loop with pre- or post-indexed loads, which serialises loads that were
  independent. Keep an integer offset live instead of the advanced pointer.
- **Tail merging**: when every case of a state machine ends with `cur += n; src += m`, the
  optimizer sinks the additions into the common successor and passes `n` and `m` in registers.
  Advancing before the final stores of each case prevents it.
- **Throughput-bound loops**: in a loop of about 30 instructions per element with no long
  dependency chain, one extra instruction shows as 3–5%. Count instructions with the `count` job
  before looking anywhere else.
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
- **Things that were suspected and ruled out**: the Skylake jump-conditional erratum (building
  both sides with `-mbranches-within-32B-boundaries` and `-x86-branches-within-32B-boundaries`
  changed no row on Coffee Lake); a tuning mismatch between clang and swiftc (both emit
  `target-cpu=penryn, tune-cpu=generic` for x86_64 macOS and `x86-64, generic` elsewhere); the order
  in which the two documents of a write benchmark are created.

## 11. Design choices to state plainly

- `uint64` / `int64` return nil when the stored number is out of range (the semantics of
  `yyjson_ptr_get_uint` / `sint`); the plain C getters reinterpret the bits. `uncheckedUInt64` /
  `uncheckedInt64` give the C behaviour.
- A literal value with a literal key on `addString` copies the value unless written
  `as StaticString`.
- The `unsafe_yyjson_*` helpers are internal.
- The managed tier traps on allocation failure; the unsafe tier reports it as C does.
- watchOS arm64_32 is compiled but never run; no runner executes it. wasm32 is the 32-bit target
  that runs the suites.
