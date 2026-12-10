# Resuming the yyjson → Swift port

This file is a handoff. It records the goal, the rules, how parity is measured, what has been
verified, what is still open, and the tools used along the way, so that another agent can continue
from the point where work stopped on 2026-12-09.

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
| Performance | **Not measured in full at the head of the development branch, 8dd91e4, which is three code commits past the last full matrix (ce4c30a) and not on `main`; section 5, "Latest numbers", says what was and was not measured. What follows describes c4a36a5 and is superseded in part by the blocks for ce4c30a and 8dd91e4 there.** At c4a36a5 (section 5, "Earlier runs"), on seventy-eight machines of sixteen kinds, four builds of the same sources on each (three under Windows arm64): no group of the default build is under 97.2% of C (`obj-iter` on the EPYC 7763 under Linux, 97.2–98.4% on six machines) and none is under 98.6% on any other kind (`build` on one Cobalt 100 under Windows, `obj-iter` 98.7% on one EPYC 9V74). A row is held against parity when it is under 100% in every round of every build on some machine. Six rows are, on eighteen machines, and none on nine of the sixteen kinds; each was taken apart afterwards, and on each of the eighteen machines the same test holds more rows of yyjson's own second copy against yyjson (3 to 19 of 179) than of TJSON's (1 or 2): `obj-iter mut_obj_iter 64 keys` on the EPYC 7763 and the EPYC 9V74 under Linux (96.7–99.9%) and `obj-iter mut_obj_iter 8 keys` on one Xeon 6975P-C under Linux (99.6–99.9%) are one alignment directive in the benchmark: the two closures are the same instructions, the compiler aligns one block of the loop in the closure that calls yyjson and not in the one that calls TJSON, and with either closure given the other's directive and both loops at the same offsets within their lines the row reads a median of 100.0% on each of the three processors in four builds, for 97.2%, 97.2% and 99.6% in the build as compiled on the same machines (four EPYC 7763, eleven EPYC 9V74, nine Xeon 6975P-C); `read-pretty numbers.json` on the EPYC 7763 under Linux (96.8–99.8%; the reader is the instructions that read 102.9–105.9% one measured commit earlier, and the row follows how far into a 64-byte line the function starts: 94.8–97.7% at 0 bytes, where the head's build has it, and 104.2–110.7% at 16; with every address held it follows the number of instructions before a number's digits with a period of six, the core's dispatch width), `write-float canada.json` on the Xeon 8370C under Linux (98.3–99.1%; TJSON executes fewer instructions there than yyjson; with every address held the row repeats with a period of five no-ops, the core's allocation width, in TJSON's writer over 2.0 points and in yyjson's against itself over 1.1, and one no-op puts TJSON's at 101.1–101.4%), and three rows that one or two machines of a kind held with two rounds a build and none holds with eight: `obj-iter mut_obj_iter 8 keys` on the Cobalt 100 under Windows (97.8–99.9% on two of five; on eleven, every machine at 100.0% or more in three to seven rounds of eight in the default build, median 100.0%), `write-minify canada.json` on the EPYC 9V45 under Linux (99.9% on one of nine; on five, every machine at 100.0% or more in the default build, median 100.0%) and `build array append 1M uint` on the EPYC 9V45 under Windows (99.8% on one of five; on two, both at 100.0% or more in each of five builds, medians 99.6–100.3%). The largest gap that only the default build has is the incremental reader on `citm_catalog.json` under Linux on four x86-64 kinds, 95.0–99.1% for 107–114% in another build: the reader is unchanged since a commit whose default build read 124–150%. There `incrRead` starts 48 bytes into a line, where one of its white-space loops lies across two 64-byte lines, and the same instructions started at 0 bytes read the document 4–9% faster on three kinds; yyjson's reader has none of its three such loops across a line in that build, one in the builds with aligned functions and two in others, which are its three speeds; and such a loop by itself takes about twice the cycles across two lines on every processor measured (section 5). Causes that were not placement were found on the way and removed: the timing function gave yyjson the better of two copies of its loop in three groups (2466e86), a nil check that the optimizer could not drop cost one row up to 3.5% on the Neoverse-V3 (ddbcb9d), a form of the nil checks that only Linux on x86-64 compiled took one or two more taken jumps a pass in the `build` loops (1a1680c), and hints on checks that carry no weight in yyjson's compiled code gave three `build` loops another order of blocks (0d2ac2a, f5bea5f). `build object add 200k strn/uint` on the Xeon 8370C and 8573C, the row with the longest history, is accounted for: the chain of stores and reloads through the pool's cursor that both loops carry costs those two processors an amount that depends on timing, and was measured by itself (section 5). The two rows whose cause inside the processor was open are traced to the groups in which a core takes instructions in, five a cycle on the Xeon 8370C and six on the EPYC 7763, by tests that hold every address and vary only the number of instructions, and what a place in its group does to an instruction was then read from both processors with a loop of nothing but additions and no-ops: on the Xeon 8370C additions that are ready wait while a unit is idle, by an amount that follows their place in the groups of five, and on the EPYC 7763 a pass is a third or a half of a cycle slower or faster by the place with a period of exactly six. Which instructions of the float writer and of the number reader wait in that way was not read, because the hosted runners expose no counters (sections 5 and 7). A mistake of this work is corrected in section 5: the development container's build has every function 16 bytes above the runners', addresses were read from it, and three conclusions drawn from them or beside them, that the EPYC 7763 answers to address bits above the offset within a line, are withdrawn; the last, on the `build` loop, was measured again at the head with addresses read on the runners, and the loop's time follows its offset within a line at every address tried. |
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
Tests/TJSONTests/             Swift Testing, 7 suites, 94 tests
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
| `read` | `<json-dir> 300` | 1,077,934 |
| `write` | `<json-dir> 1500` | 949,064 |
| `mutwrite` | `<json-dir>` | 1,401,400 |
| `numbers` | `<num-dir> 200000` | 115,186,986 |
| `incr` | `<json-dir>` | 2,435,356 |
| `misc` | `<json-dir> <num-dir> <tmp-dir>` | 5,636,528 (5,633,504 on Windows) |
| `mut` | `<json-dir>` | 539,167 |
| `ptr` | `<json-dir>` | 323,045 |
| `patch` | `<json-dir>` | 1,335,220 |

`<json-dir>` is `Benchmarks/Upstream/yyjson/test/data/json`, `<num-dir>` is
`Benchmarks/Upstream/yyjson/test/data/num`. Each run prints `files: N` and ends with
`checks: N, bytes: N, failures: N`; the first 40 mismatches are printed as `MISMATCH ...` lines.
`misc` prints a line per section (`section name: N checks`). A run that finds no input files
prints `no files under <dir>` and exits with status 2.

Every read of a whole document in `read`, and the ones `numbers` makes, is checked twice: once as
the library would read it, and once with `spiReadsWithLongStringReaders` set, which sends the
document to the second pair of readers whatever its size and strings (section 6, the entry on
documents of long strings). That is why the two counts are about twice what they were before
9acce1e (538,967 and 59,953,082). Every case of `incr` is read twice in the same way since
47f332c, the second time by `incrReadLongStrings` (1,217,683 checks before). Every write of a
document in `write` and `mutwrite`, and the ones `numbers` makes, is checked twice in the same
way since 5586d0d, the second time with `spiWritesWithLongStringWriters` set, which sends the
document to the second set of writers (section 6); `write` and `mutwrite` also write twenty-two
generated documents of long strings. Before that the three counts were 471,812, 689,820 and
88,016,030.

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
swift test          # 96 tests in 7 suites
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

Latest result: run 48252752698 on `main` at 4dcb224 (2026-12-09), all nine jobs passed
(the lines in `ci-*.txt` are from that run). ddbcb9d is the last commit that changes the
library and cffe7ac the last that changes the differential harness; the commits after
them are results and this file. Its Windows x86_64 job took 80 minutes where the run
before took 12: the steps that install or build were seven to eleven times slower on
that machine (the toolchain's installation 9 minutes for 1, the unit tests 9.5 for 1,
the differential suites 56 for 5), and the benchmark step, whose length is set in
seconds, took 5 for 4. The run before it, 48179637565 at 6ccf61c
(2026-12-08), passed all nine with d237e14 as the library. Before that, 48164885568 at f95f3c2 was the first
after the sixteen commits that followed 4f3ed7b, among them the second writers, the hints
and their two forms: eight jobs passed, and wasm32 passed its unit tests and eight
suites and trapped in the ninth, in the harness's byte counter (the list below). Before
those, runs 47997657886 at 4f3ed7b and 47990140442 at 8cb1e95 passed all nine on `main`,
and run 47956969000 at 47f332c, dispatched on the development branch. Before it, run
47932919961 at 9acce1e passed all nine with 93 tests, run 47852697062 on `main` at f8d9f9e
passed all nine, and so did 47815211881 on 86279de, 47813784747 on 7f1bfea, 47743773624 on
764386d, 47724302673 on 2f84692 and 47707329145 on fc89772. The
seven jobs that run the unit tests each report `Test run with 96 tests in 7 suites passed`, and those seven and the sanitizer job each print nine `failures: 0`
lines with the check counts of the table above (wasm32 and the sanitizer run with smaller
counts). The sanitizer job printed no report. The lines are in `Benchmarks/Scratch/results/ci-*.txt`
(`tools/ci_results.sh <run> <dir>` writes them).
The wasm32 job takes an hour to an hour and three quarters with the same counts (33 minutes to
an hour before the suites wrote every document twice): it runs in an interpreter and its speed is
the runner's.

Things that were learned getting CI green:

- Windows: `fseek` takes a 32-bit offset; the harness needs the large-stack thread above.
- wasm32: WASI resolves a relative path only against a preopened `.`, so the job passes absolute
  data paths. Before that fix the file-driven suites ran on zero files and still printed
  `failures: 0`; that is why `tjson-diff` now refuses to run on an empty directory and the job
  prints the `files:` lines. The suites are interpreted and the job takes about 40 minutes.
  The suites' counters are another place where 32 bits show: since 5586d0d `write` and
  `mutwrite` send every document through both sets of writers, `mutwrite` writes 5.9 GB
  in all, and the byte counter, an `Int`, overflowed and trapped under wasm32 in the
  harness's own `compareWritten` (run 48164885568 at f95f3c2, the first run of CI after
  the sixteen commits that followed 4f3ed7b; the eight other jobs and the eight other
  suites of this one passed). The counter is an `Int64` since cffe7ac. The job hides a
  suite's output but for its last line, so a trap shows as a line of a backtrace where
  the counts should be; to see the message, run the one suite under `wasmkit` and print
  the tail of its output.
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
"$(swift build -c release --show-bin-path)/tjson-bench" Data 1 read=      # the group "read" and no other
```

Usage is `tjson-bench <data-dir> [seconds-per-case] [group-prefix]`. A prefix that ends in `=`
selects the one group of that name, which is what a profile of `read` needs: the plain prefix also
runs `read-minified`, `read-pretty` and `read-in-place`. The two implementations
alternate inside `race(budget:_:_:)` in `Sources/tjson-bench/main.swift`, so both run the same
number of iterations in one process. Each row prints C speed, Swift speed and two ratios: `mean`
(ratio of mean iteration times) and `best` (ratio of best iteration times). Each group ends with
the geometric mean, minimum and maximum of `best`. The prefix `mutable` selects every group defined
in `MutableBench.swift`.

### The control groups

`control-read`, `control-read-minified`, `control-read-pretty`, `control-write-minify`,
`control-write-pretty`, `control-write-float`, `control-write-escape`,
`control-mut-write-minify`, `control-mut-write-pretty`, `control-imut-mut-copy`,
`control-mut-mut-copy`, `control-merge-patch` and `control-mut-merge` race C yyjson against
`CYYJSONControl`, a second build of the same `yyjson.c` under renamed symbols, each on a document
it read itself. The two builds are instruction-identical (checked by
diffing their disassembly); only their addresses and the addresses of their data differ. The groups
run only when the prefix selects them.

`control-build` and `control-obj-iter` are a different kind of control. The loops of the `build`
and `obj-iter` groups are not library code: they are yyjson's `static inline` functions and
TJSON's `@inlinable` ones, compiled into the benchmark's closures, and they come out as the same
instructions (for `mut_obj_iter` the same seven instructions with the same registers; for
`array append` and `prepend+remove_first` the same instructions with the blocks in a different
order). Counted with callgrind on x86-64 Linux at 106ed83 over the same passes
(`valgrind --tool=callgrind tjson-bench <dir> 0.02 build=`): `array append 1M uint` 210,001,748
instructions in the C closure and 210,001,062 in the Swift one, `prepend+remove_first 200k`
58,801,678 and 58,801,008, `object add 200k strn/uint` 72,602,289 and 72,001,512. These two
control groups run the C closure in both slots.

They exist because the question "is this row slower, or is that placement?" kept coming up and
could not be answered by argument. They answer it by measurement: on every platform, two builds of
identical code differ by several percent on individual rows, the same rows in the same direction
on every round.

Control runs at commit fe02803 (`control-fe02803-*.txt`; three rounds, 148 document rows each; "every
row" is the lowest and highest `best` ratio of any row in any round, the family columns are the
range of the per-row medians, with the mutable writers under "write"):

| Runner | CPU | every row, every round | rows outside 98–102% in all three rounds | read | write | mutable |
| --- | --- | --- | --- | --- | --- | --- |
| `ubuntu-24.04` | EPYC 7763 | 86.8–115.9% | 45 of 148 | 97.7–104.0 | 88.2–107.0 | 94.0–110.8 |
| `ubuntu-24.04` | EPYC 9V74 | 89.4–115.4% | 52 of 148 | 95.1–102.5 | 89.5–111.9 | 89.9–115.1 |
| `ubuntu-24.04` | Xeon 6975P-C | 74.7–114.8% | 37 of 148 | 95.7–102.7 | 92.4–114.3 | 76.4–110.8 |
| `ubuntu-24.04` | Xeon 6975P-C (five more machines) | 73.7–122.7% | 33 to 37 of 148 | 94.8–103.5 | 92.5–114.1 | 74.4–111.4 |
| `ubuntu-24.04-arm` | Neoverse-N2 (two machines) | 97.4–108.7% | 1 of 148 | 99.4–101.1 | 98.6–103.4 | 97.7–108.7 |
| `macos-26` | Apple M1 | 95.9–106.8% | 3 of 148 | 98.4–100.9 | 99.0–103.6 | 99.7–102.3 |
| `macos-15-intel` | i7-8700B | 88.2–115.8% | 42 of 148 | 88.4–109.3 | 93.6–110.5 | 97.8–113.2 |
| `windows-2025` | EPYC 7763 (two machines) | 96.2–105.8% | 1 of 148 | 99.0–101.8 | 97.7–104.2 | 97.9–101.5 |
| `windows-2025` | EPYC 9V74 (two machines) | 95.4–105.7% | 2, 3 of 148 | 98.7–101.6 | 96.9–103.3 | 98.5–102.1 |
| `windows-11-arm` | Cobalt 100 (two machines) | 82.3–111.8% | 5 of 148 | 99.4–102.1 | 90.1–110.6 | 96.5–100.6 |

The same table at commit 6dfd601 (124 rows, before the mutable writers had controls) is in the
history of this file, and its runs are `control-6dfd601-*.txt`; `control-c40e2aa-*.txt` is a
third set. The three agree on the picture and not on the rows: a control row belongs to one
build, and moves when the benchmark is relinked.

Read it as follows. On the x86-64 Linux runners and on the Intel Mac a quarter to a third of the
rows of identical code sit outside 98–102% on every round: `control-write-pretty twitter.json`
is 87–93% on the EPYC 7763 and nine of the twelve `control-write-pretty` rows are under 98% on
both AMD machines, `control-merge-patch gsoc-2018.json` is 74–77% on six Xeon 6975P-C machines,
`control-read mesh.json` is 88–90% on the Intel Mac (at 6dfd601, with the same instructions at
other addresses, it was 115%). The Xeon machines agree row for row, so this is a property of
the placement on that CPU and not noise. On Neoverse-N2, the M1 and the Windows AMD machines
the two builds agree far more closely: at most three rows are consistently outside. The
Cobalt 100 has five, four of them in the write groups.

The `build` and `obj-iter` rows show the same thing in its plainest form. On an EPYC 7763, at
commit 6dfd601, `build array append 1M uint` read 93–96%, `build prepend+remove_first 200k` 93–94%
and `obj-iter mut_obj_iter 64 keys` 97.2–97.3% of C on every machine and in every round, with
timings that repeated to the hundredth of a nanosecond (1.49 against 1.59 ns per operation, 2.10
against 2.16). Shifting all of TJSON's code changed nothing, because none of that code is
TJSON's. Adding the control closures to the benchmark moved the benchmark's own loops, and on
the next run (three EPYC 7763 machines under Linux, five rounds each) the three rows read
99.8–100.4% while two of the controls took over the same timings: `control-build
prepend+remove_first 200k` 94.3–95.2% (1.51 against 1.59), `control-obj-iter mut_obj_iter 64
keys` 97.1–97.3% (2.10 against 2.16), C against C. On an EPYC 7763 under Windows the row itself
stayed at 96.9–97.0% and its control read 96.1%. On Zen 4, Zen 5 and the Xeon 6975P-C the rows and
their controls read 99–101.5% apart from single noisy rounds. Pinning glibc's `MALLOC_TRIM_THRESHOLD_` and `MALLOC_MMAP_THRESHOLD_`
changed none of this (it made `array append 1M strncpy` two to three times faster on both sides,
so that row is mostly page faults by default). So on Zen 3 a loop of seven instructions runs 3%
slower at one address than at another, and a loop of thirty 6%.

What follows from this:

- A single row a few percent under 100% is not evidence that the port is slower on that row. Ask
  whether the row falls outside what the control shows for that platform, and whether it does so on
  every round and on more than one microarchitecture.
- The earlier noise floor of 99.3–100.2% was measured with the same function in both slots. That
  measures the timer, not placement, and it understates what a row can show.
- The rule from section 1 still stands for anything outside the control spread: find the cause.
  Every such row found in this stretch had one (section 6).

**The phase diagnostic.** The filters `phases` and `phases-swift-first` (no other filter
runs it) time the parts of `build array append 1M uint` apart on both sides: the creation
of the document, the million appends, the free, and the three together. A second set of
rows, `kept …`, does the same with an allocator that keeps the blocks freed to it and
hands them out again, so that the appends write to memory the process already holds. It
is how the time of the loop is told from the time of the kernel on a system where fresh
memory is dear (section 5, "Latest numbers", the row under Windows). The two filters
differ in which side is timed first.

### The groups behind `TJSON_BENCH_EXTRA`

`ExtraBench.swift` is compiled only with `-Xswiftc -DTJSON_BENCH_EXTRA` (the `build_flags`
input of the Bench workflow). It is behind a flag because adding code to the benchmark moves
the library in the executable: with these groups compiled in unconditionally every function
of TJSON sat 4,576 bytes further on, which is 32 bytes off a 64-byte boundary, and the
benchmark was no longer the one the numbers of this section were measured with. Without the
flag the benchmark's code is what it was without the file (`tools/samecode.py` on the two
executables). The groups run only when the filter selects them, like the controls, and each
answers one question about a row of the reading groups:

- `reuse-read`, `reuse-read-pretty`, `reuse-incr-64k`, `reuse-incr-whole`: the same reads
  with an allocator that hands the large blocks of one read to the next, so that no read
  waits for fresh pages. On
  Windows a block of a megabyte or more comes from the system and goes back to it on every
  read: on the Xeon 6973P-C `incr-whole gsoc-2018.json` reads at 1.2–1.3 GB/s on both sides
  and `reuse-incr-whole` at 2.0–2.1.
- `swap-read`, `swap-read-minified`, `swap-read-pretty`, `swap-read-in-place`,
  `swap-incr-whole`: TJSON runs first in the race and yyjson second. A row that turns over
  with the order is a property of the race on that machine and not of either library.
- `probe-alloc`: prints, for `canada.json` and `gsoc-2018.json` as they are and indented,
  every call of a megabyte-sized block that one read makes on each side, in order
  (`malloc 8111377 -> #1, malloc 8111488 -> #2, free #1, free #2`). The two sides make the
  same calls with the same sizes.
- `probe-read`: the same two documents, as they are and indented, through three readers,
  yyjson, its second copy and TJSON, in rotation, in three modes: in place on a buffer just
  filled by `memcpy`, in place on such a buffer after every line of it was read once, and
  the ordinary read that allocates and copies. It prints the median and best pass of each.
- `probe-pretty`: indented `canada.json` taken apart, each part read in place with reused
  blocks by the same three readers, on a fresh copy and on a buffer read once first:
  the document, the document with every number replaced by `1`, its numbers in one array,
  and as many ones in one array at depth 5.
- `control-incr-whole`: yyjson's incremental reader against its second copy.
- `phase-incr`: three rows per document, `phase-incr-new`, `phase-incr-read` and
  `phase-incr-free`, which time the copy of the input, the parse and the frees of the
  incremental reader apart.
- `faults-read` (not on Windows): prints the minor page faults of one read on each side.
  With every block freshly mapped (`MALLOC_MMAP_THRESHOLD_=65536 MALLOC_TRIM_THRESHOLD_=0`)
  both sides take the same number for every document, 962 for `gsoc-2018.json`.

The `probe-` groups time the parse of the incremental readers alone: every pass copies the
document into one working buffer with `memcpy`, creates the reader in place on it and times
`incr_read` and nothing else, with both sides' large blocks at one fixed address. Each row is
followed by a line with the median pass of each side, because on a shared machine the best
pass and the typical pass can tell different stories (section 5, the full run at 86279de,
the Xeon 6973P-C).

- `probe-incr`: three documents, `gsoc-2018.json` without its escapes or its non-ASCII
  bytes, the two sides in the other order, and the stack, the buffer and the values moved by
  16 to 4,080 bytes; `probe-dist` lines give the 0, 10, 50 and 90% pass.
- `probe-size`: `gsoc buffer reread` reads every line of the buffer between the copy and
  the parse; `gsoc first NK` feeds a prefix; `twitter x5`, `update-center x6` and `gsoc x2`
  are copies of one document in an array; `probe-chunks` lines time the document in feeds of
  64 KB.
- `probe-smt` (Linux and Windows): the main thread pinned to processor 0 while a second
  thread spins, writes memory or parses on its hyperthread sibling or on another core.
- `probe-synth`: arrays of strings of one length (3 MB in one string, then 4,000, 1,000,
  250, 60 and 16 bytes), `gsoc-2018.json` and the same without escapes, each on a fresh
  copy and with the buffer read first. `probe-control` after each row is yyjson against its
  second copy on the same input.
- `probe-replica` (x86-64, and `-Xswiftc -DTJSON_BENCH_REPLICA -Xcc -DTJSON_BENCH_REPLICA` as
  well): the sixteen-byte skip loop of the string readers in four hand-written encodings
  under one small parser (`Sources/CYYJSONControl/replica_loops.c`, written by
  `tools/replica.py`): the string pointer in `rbp` or in `rbx`, an element of 14 or 16
  bytes. It prints the median and best pass of each on the inputs of `probe-synth`.

Two groups are about `obj-iter` (the full run at 86279de, the Xeon 8573C):

- `probe-objiter`: yyjson's loop over an object's keys and TJSON's, each in a function of
  its own that is not inlined, over yyjson's object and over TJSON's, for 8 and 64 keys and
  four pairs of objects, in rotation; it prints the median and best pass of the four
  combinations.
- `probe-order`: the closures of the row `mut_obj_iter 8 keys` raced in four orders, yyjson
  then TJSON, TJSON then yyjson, TJSON then TJSON and yyjson then yyjson, each pair its own
  closure literals. The percentage on a line is the first closure's time over the second's.
- `TJSON_BENCH_OBJECTS` in the environment (the `placements` input takes `NAME=value`
  entries and runs the benchmark once for each) changes which object the two closures of
  the `obj-iter` rows walk in a build with the flag: `swap` gives each side the other's,
  `c` gives both yyjson's and `swift` both TJSON's. A `probe-objects` line prints the
  addresses for 8 keys.
- `TJSON_BENCH_LONG_STRINGS` in the environment makes a build with the flag read every
  document with the second pair of readers and, since 47f332c, with the second
  incremental reader (section 6, the entries on documents of long strings), so the
  reading rows of the other documents show what those do on them.
  A build without the flag ignores it, and its code is the same with and without the
  switch in the source (`tools/samecode.py`: 1,358 functions, 241,389 instructions, none
  different).

Two settings go with them. Under Linux
`GLIBC_TUNABLES=glibc.cpu.x86_non_temporal_threshold=0x10000` (the `environment` input) makes
glibc copy anything over 64 KB with non-temporal stores, which is what the Windows `memcpy`
does to a block of a few megabytes and what leaves the buffer outside the cache. And `-Xcc
-fno-omit-frame-pointer` (in `build_flags` or a variant) makes clang keep `rbp` as the frame
pointer in yyjson on Windows, as SwiftPM already has it do on Linux.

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
| `filters` | space-separated group prefixes; empty runs every group except the controls; `all` stands for the same, so `all control` runs every group and every control in one job |
| `seconds` | seconds per case, default 1 |
| `repeat` | number of rounds, default 1 |
| `profile` | jobs for `Benchmarks/Scratch/tools/ci-prof.sh` separated by `;`; replaces the benchmark. Sampling and counting jobs run on Linux and macOS, the `fuse` and `dump` jobs on Windows too |
| `build_flags` | extra arguments for `swift build`, for example `-Xswiftc -Xllvm -Xswiftc -align-all-blocks=4` to move every block of the Swift code without changing an instruction |
| `synthetic` | `1` adds the datasets of `Benchmarks/Scratch/tools/synth.py` (strings of one fixed length each, mixed lengths, integers, objects) to `Benchmarks/Data` |
| `environment` | space-separated `NAME=value` pairs for the benchmark process: `TJSON_BENCH_ADDR=1` prints the addresses of the documents and output buffers of the write groups; `TJSON_BENCH_SOURCE=c` or `swift` makes both sides of `mut-mut-copy` copy that side's document; `TJSON_BENCH_SITES=1` prints under each row the best time of each side from each of the two places that time it (a `sites` line), which shows whether a side is one copy of its loop or two |
| `placements` | space-separated values of `TJSON_BENCH_PLACE`, each benchmarked in turn with the default build: `4096` (the default) puts every document the timed code walks on a page boundary on both sides, `4096+16` sixteen bytes after one, `malloc` leaves it to malloc. An entry of the form `NAME=value` sets that variable instead (`TJSON_BENCH_OBJECTS=swap`, with a build that has `TJSON_BENCH_EXTRA`) |
| `variants` | sets of extra `swift build` arguments separated by `;`. Each set is built in its own scratch directory and benchmarked after the default build, on the same machine; the log marks each with `==== variant ...` |
| `hand_build` | variants for `Benchmarks/Scratch/tools/hand-build.sh`: `plain`, or `pad-swift`, `pad-c`, `swap-base`, `table-base`, `phaseN`, `benchphaseN`, `shiftN`, `baseN`, `defineNAME`, `blocksF-LO-HI`, `cblocks-LO-HI`, `insertF-B-HEX`, `cinsert-B-HEX`, `placeSUFFIX@BYTES`, `editNAME`, `teditNAME`, `ceditNAME` and `benchfalignN` joined by `+` (Linux and macOS; `plain` and `place` on arm64 too, the others on x86_64). Replaces the SwiftPM build with one that goes through assembly and LLVM 18's assembler, so that a script can edit the assembly between compiler and assembler. The plain variant has the same instructions at the same addresses as the SwiftPM build (section 9). Every variant of one dispatch runs on the same machine, which is what makes them comparable. With it, the filter `all` stands for every group, and `environment` reaches the script too |
| `require_cpu` | an extended regular expression for the processor's name, for example `EPYC 9V45`. A job whose `Environment` step does not match it builds and measures nothing and ends green within a minute, so a hundred jobs can be dispatched to find the few that land on a scarce processor |

Runner CPUs seen: `ubuntu-24.04` is a lottery between AMD EPYC 7763 (Zen 3), EPYC 9V74 (Zen 4,
family 25 model 17), EPYC 9V45 (Zen 5, family 26) and Intel Xeon 6975P-C, 6973P-C (Granite Rapids)
and Platinum 8573C (Emerald Rapids), with the Xeon 6975P-C about two jobs in three;
`ubuntu-24.04-arm` is Neoverse-N2 or Neoverse-V3; `macos-26` is a virtual Apple M1;
`macos-15-intel` is an i7-8700B (Coffee Lake); `windows-2025` is a lottery between EPYC 7763, EPYC
9V74, EPYC 9V45, Xeon Platinum 8370C and 8573C and, for none to three jobs in a hundred, Xeon
6973P-C; `windows-11-arm` is Azure Cobalt 100 or Cobalt
200. All are shared virtual machines. Results repeat well within a run and less well between runs, so
compare rounds of one run and check a finding on a second run. To reach one particular CPU of a
lottery, give the run that many runner labels and `require_cpu`: of 120 `ubuntu-24.04` jobs
dispatched at once, eight landed on an EPYC 9V45, and of 40 dispatched an hour earlier, none. A workflow
file that is not on the default branch cannot be dispatched, so new experiments go in as inputs of
`bench.yml`.

`python3 Benchmarks/Scratch/tools/rounds.py <log> [threshold]` reads a log with several rounds and
prints the group means of each round, the rows under the threshold (98) in every round and the
control rows over 102 in every round.

### Profiling on a runner

None of the runners, and not the development container either, expose hardware counters. Two
tools stand in:

- `ci-prof.sh` with a job `<dataset.json|all> <seconds> <group>` runs that group on one dataset
  under a sampler (`linuxprof/prof.c`) and prints the hottest functions, source lines and
  instructions, then every sampled instruction of the two hottest functions. C and Swift alternate
  in one process, so their sample counts compare directly. On Linux the sampler is a 100
  microsecond `CLOCK_MONOTONIC` timer that raises `SIGPROF`; on macOS that signal is only delivered
  when the thread enters the kernel, so there a second thread spins, suspends the main thread every
  100 microseconds and reads its program counter. Either way a job of a few seconds yields tens of
  thousands of samples. A sample outside `tjson-bench` (malloc, memcpy, the kernel) is also counted
  against the `tjson-bench` function whose return address is nearest on the stack, so the cost of
  library calls can be compared between the two sides.
- A job that starts with `count` (Linux only) runs under callgrind instead and prints how often
  every instruction of the hottest yyjson function and the hottest TJSON function ran. Both run the
  same number of iterations, so equal work shows as equal counts and an extra instruction per
  element shows as one more line at the loop's count.
- A job `jcc <name> ...` runs nothing and lists, for the functions whose symbol contains one of the
  names, the conditional jumps that cross or end on a 32-byte boundary (section 10, the Skylake
  jump erratum).
- A job `fuse <name> ...` runs nothing either. From the object files of TJSON and yyjson it counts,
  for each matching function, the compares of memory with an immediate that sit before a
  conditional jump, and how many of them carry a displacement or have r13 or rbp as their base
  (section 10, fusion on AMD). A job `dump <name> ...` prints the disassembly of the matching
  functions from the same object files, from those of yyjson's second copy and from the
  benchmark's own, which is where the loops of the `build` and `obj-iter` groups are. A job `object <file>` prints the whole
  disassembly of the object file of that name with its relocations; on Windows the
  benchmark's private functions have no symbols and whole-module compilation puts their
  code in `Placement.o`, so its loops are found by the calls they make. All three work on
  Windows, where nothing else here does; they are how the code the Windows compiler
  generated was read. `dump` reads object files, so its addresses are offsets within one;
  a job `addr <name> ...` prints the addresses of the matching symbols in the linked
  benchmark, which is what an instruction's place in a cache line has to be worked out from.
  Run it on a runner: the development container's build has every function 16 bytes
  above the runners' (section 5, the correction).
- When a dispatch names both `hand_build` and `profile`, the jobs run on each hand build
  after its rounds (`PROF_BIN` in `ci-prof.sh`), so a sampling profile can be taken of a
  build that has one function moved.

### Latest numbers

All numbers are the `best` column unless a mean or a median is named. The files named are in
`Benchmarks/Scratch/results/` (section 9).

**The rule a row is held to.** A row counts as under 100% on a machine only if it is under in
every round of the default build there. Such a row then needs one of three things: 100% or
more in another build of the same sources on the same machine, which shows that these
instructions run at C's speed there and that what the default build lost it lost to where
they sit; the same instructions on both sides; or a cause. `tools/evidence.py` applies the
first test to a set of job logs and lists what is left.

**The head of the development branch, 8dd91e4. Not measured in full.** Three commits
since ce4c30a change code (section 6): 4b21981 and 12aa1d3 (the incremental reader takes
indentation in pairs) and 8dd91e4 (the float writers compute nothing twice). They are on
`claude/gallant-cori-hewy51` only: `main` is at e12efe6, whose library is c4a36a5's, and
the CI workflow has not run on any of the three. Locally at 8dd91e4 the 96 unit tests
pass and the nine suites report 0 failures.

The matrix of every group on every kind was started at 8dd91e4 and the work was stopped
before it finished: runs 48575925337 (Linux arm64, macOS, Windows) and 48575951878 (Linux
on x86-64, any processor) were left to complete and were not read; the six runs gated on
a processor were cancelled. So there is no table for this head, `evidence.py` has not
been run over it, and which rows a machine holds under 100% at this head is not known.
What was measured:

- The incremental reader at 12aa1d3, `incr` groups only (runs 48564427014 and
  48564462780): section 6 has the numbers. The two rows of `citm_catalog.json` that the
  Xeon 6973P-C under Windows held at ce4c30a read 101.1–108.2% there in forty-seven
  rounds of forty-eight.
- The writers at 8dd91e4, `write` groups only, three rounds a build (run 48575895006,
  read when fifteen of its jobs had finished: two EPYC 9V45, two EPYC 9V74, one Xeon
  6973P-C and eight Xeon 6975P-C under Linux, two Cobalt 100 under Windows).
  `write-minify canada.json` on the two EPYC 9V45, the row ce4c30a had at 99.5–99.9%
  there, reads at least 100.4% in every round of the four builds (medians 100.7–101.0%).
  On the two EPYC 9V74 `write-float canada.json` is under 100% in every round of three
  builds (95.7–99.9%) and 100.8–101.0% in the fourth; it was not looked at further.
- `write-float canada.json` on the Xeon 8370C, the other row ce4c30a held, was not
  measured at this head. 8dd91e4 takes one instruction off the 32-bit writer, and that
  row answers to the count of instructions, so its reading there may have moved either
  way.

The next step is the matrix as section 5 describes it for ce4c30a, then `evidence.py`.

### Earlier runs

**At ce4c30a, the head before 4b21981.** Written when 4b21981 already existed, from the runs of ce4c30a alone; "the head" in it is
ce4c30a, and the incremental reader it describes is the one before 4b21981.

**The head, ce4c30a.** One commit since c4a36a5 changes code (section 6): `mutObjIterInit`
and `mutArrIterInit` test their arguments under the hint that yyjson's
`yyjson_mut_obj_iter_init` and `yyjson_mut_arr_iter_init` carry as `yyjson_likely`. That
was the cause of the `obj-iter` rows, and it was in the port: without the hint the
compiler had no weights on the set-up's branches where yyjson's closure has them, and so
it aligned one block of the walk in the closure that calls yyjson and not in the one that
calls TJSON (`obj-iter-loop-alone-c4a36a5-linux-x86_64.txt`, section 7). With it the two
closures of `obj-iter` are the same 89 instructions at the same offsets. Of the 1,602
functions that the benchmark binary has at both commits 1,576 are the same instructions
(`tools/fndiff.py` on hand builds of the two), the readers, the writers, the incremental
reader and `unsafePtrGetx` among them; the 26 that differ are the two `obj-iter` closures
and functions of the mutable API that walk an array or an object (`mutEqualsImpl`,
`mutPatch`, `mutObjPut`, `unsafeMutPtrReplacex`, `unsafeMutPtrRemovex`, and the `Sequence`
conformances of the four mutable array and object types with the standard library's
specializations over them).

**The runs.** Eighty-eight machines of eighteen kinds, four builds of the same sources and
two rounds of every group and control on each (three builds under Windows arm64):
48508071547 (Linux arm64, macOS and Windows), 48508090253 (Linux on x86-64, any
processor), 48508108044 (gated on the EPYC 7763 and 9V74: fifteen), 48508126480 (gated on
the EPYC 9V45: six), 48508144839 (gated on the Xeon 8573C and the Xeon 8370C: seven and
three of a hundred jobs), 48523067715 (Neoverse-V3 under Linux: four of twenty jobs),
48523088552 (Cobalt 200: two of ten) and 48523110033 (EPYC 9V45, Xeon 6973P-C and Xeon
8370C under Windows: two, four and one of thirty). `bench-ce4c30a-*.txt` has one machine
of each kind and `bench-ce4c30a-under-100.txt` is `evidence.py -v` over all eighty-eight.

| System | CPU (machines) | lowest group, default build | rows under 100% in every round of the default build | of those under 100% in every build |
| --- | --- | --- | --- | --- |
| Linux arm64 | Neoverse-N2 (8) | `obj-iter` 99.4–100.4% on seven, `build` 101.3% on one | 0 to 3 | 0 |
| Linux arm64 | Neoverse-V3 (4) | `obj-iter` 100.1–100.2% on two, `build` 100.0–100.2% on two | 1 to 2 | 0 |
| Linux x86_64 | EPYC 7763, Zen 3 (16) | `obj-iter` 99.9–101.9% on fifteen, `build` 101.6% on one | 9 to 14 | 0 |
| Linux x86_64 | EPYC 9V45, Zen 5 (7) | `obj-iter` 99.9–100.2% on six, `build` 101.8% on one | 7 to 13 | 1 on two |
| Linux x86_64 | EPYC 9V74, Zen 4 (6) | `obj-iter` 99.9–101.2% on five, `write-float` 104.0% on one | 7 to 8 | 0 |
| Linux x86_64 | Xeon 8573C (7) | `obj-iter` 99.9–100.3% on six, `build` 94.8% on one | 7 to 9 | 0 |
| Linux x86_64 | Xeon 6975P-C (4) | `obj-iter` 100.1–100.5% | 5 to 9 | 0 |
| Linux x86_64 | Xeon 8370C (3) | `obj-iter` 99.9–100.2% on two, `write-float` 99.3% on one | 9 to 13 | 1 on two |
| Windows arm64 | Cobalt 100, Neoverse-N2 (5) | `build` 100.2–100.3% on three, `obj-iter` 99.7–100.1% on two | 0 to 2 | 0 |
| Windows arm64 | Cobalt 200, Neoverse-V3 (3) | `obj-iter` 100.2% on two, `build` 100.8% on one | 1 | 0 |
| Windows x86_64 | EPYC 7763, Zen 3 (5) | `obj-iter` 99.9–100.2% | 0 to 2 | 0 |
| Windows x86_64 | EPYC 9V45, Zen 5 (3) | `obj-iter` 100.1% on one, `write-float` 101.8–102.8% on two | 0 | 0 |
| Windows x86_64 | EPYC 9V74, Zen 4 (2) | `obj-iter` 100.2–100.3% | 0 to 1 | 0 |
| Windows x86_64 | Xeon 8573C (1) | `obj-iter` 99.9% | 1 | 0 |
| Windows x86_64 | Xeon 6973P-C (4) | `obj-iter` 100.0–100.3% | 0 to 6 | 1 on one, 2 on one |
| Windows x86_64 | Xeon 8370C (2) | `obj-iter` 100.1–100.2% | 0 | 0 |
| macOS arm64 | Apple M1 (4) | `obj-iter` 97.5–103.6% | 0 to 2 | 0 |
| macOS x86_64 | i7-8700B (4) | `obj-iter` 100.0–103.0% | 1 to 2 | 0 |

The `build` group at 94.8% on one Xeon 8573C is `object add 200k strn/uint` at 70.0% in
both rounds of the default build there and 121.7% in another build; the six other
machines of the kind read 99.4–136.9% in the default build. That row's swing on this
processor is accounted for below ("Earlier runs", the chain of stores and reloads through
the pool's cursor). `obj-iter` at 97.5% on one Apple M1 is `mut_obj_iter 1024 keys` at
91.1% in the default build and 100.9% in another; the three other machines read 110.0–110.7%.

**What the hint did to `obj-iter`.** No `obj-iter` row is under 100% in every build on
any of the eighty-eight machines. Where c4a36a5 had the group at 97.2–98.4% on six EPYC
7763 of six, it reads 99.9% or more on sixteen of sixteen. Run 48506158972 measured the
group alone with six rounds a build on the three kinds that had held it: in the default
build `mut_obj_iter 64 keys` reads 100.0% in forty-two rounds of forty-two on seven EPYC
7763, both loops at 2.10 ns a key (2.10 and 2.16 before); a median of 100.0% on three
EPYC 9V74, both at 1.82 ns (1.82 and 1.88 before); and `mut_obj_iter 8 keys` a median of
100.0% on twenty-one Xeon 6975P-C, 103 rounds of 126 at 100% or more.

**Rows under 100% in every build on some machine at the head.** Four rows, on six
machines of the eighty-eight; none on fifteen of the eighteen kinds. Among the 179 rows
that have a control, yyjson's second copy set against yyjson is under 100% in every build
in 1,027 cases of a row on a machine where TJSON is in 4 (`tools/ctlrate.py -q` over the
same logs); the incremental reader's rows have no control. Each of the four was measured
again by itself (`rows-under-100-ce4c30a.txt`):

- **`write-float canada.json`** on two Xeon 8370C of three under Linux (at most 98.3–99.0% in
  each of the four builds). The float writer is the same instructions as at c4a36a5, and the account
  there holds ("Earlier runs"): the row answers to the number of instructions that run,
  with a period of five, the number the core takes in a cycle, in yyjson's writer as in
  TJSON's. It was measured again at the head on five machines (run 48536836079): as
  compiled, under 100% in thirty rounds of thirty (98.7–99.3%); with one no-op of four
  bytes executed at the top of one block of the writer, 100.0–100.9% in thirty rounds of
  thirty; with two no-ops of two bytes there, 100.7–101.5% in twenty-nine of thirty. So
  on each of the five machines these instructions run at yyjson's speed or above it once
  the count before them is one or two more. Nothing in the source can add an instruction
  for one processor, and no change was made.
- **`write-minify canada.json`** on two EPYC 9V45 of seven under Linux (at most 99.5–99.9% in
  each of the four builds). This one is not at 100%: with eight rounds a build on four machines (run
  48530864591) no machine holds it, each having a round at 100.0% or more in three or
  four of five builds, but the medians of the five builds are 99.5–99.9% where the
  control's are 100.0–100.3%. On this processor under Linux the minifying writer is 0.1
  to 0.5% slower than yyjson's on this document. It is the only kind where it is: the
  default build reads a median of 100.7% or more on every other kind, 101.2% on the same
  processor under Windows. What is known: the writer is the same instructions as at
  c4a36a5, where the same five builds read medians of 100.0, 100.0, 99.7, 99.8 and 100.0%
  on five machines of the kind (`three-rows-eight-rounds-c4a36a5.txt`), and between the
  heads only addresses differ (`writeRootMinify` 128 bytes later, `writeF64Raw` 112,
  yyjson's writer 48); hand builds that move `writeRootMinify` alone read medians of
  99.7–100.0% at four starts within a line, 100.0% with two to four rounds of five at
  100% or more on each of three machines at one of them (run 48531016616), and moving
  `writeF64Raw` alone 99.5–99.8% (run 48531036962); TJSON executes 99.0% of yyjson's
  instructions on the row and keeps the value pointer in a register across the float
  writer's call as yyjson does. What is not known: why the two main loops are this close
  on Zen 5 under Linux and nowhere else. The row is level with yyjson at one place of the
  loop and 0.3 to 0.5% short at the others measured.
- **`incr-64k citm_catalog.json`** on two Xeon 6973P-C of four under Windows (at most
  94.1–99.2% in each of the four builds) and **`incr-whole citm_catalog.json`** on one of
  the two (95.8–99.6%). Measured again on one machine of the kind with six rounds a build
  (run 48542048842): the medians of five builds are 94.2–99.1%, and a round at 100% or
  more turns up in six builds of ten, never more than twice in six. No build answers for
  these rows: `-align-all-blocks=4`, which read 102–104.5% on this kind at d237e14, reads
  95.9–98.4% and 94.2–99.0%. The eleven other documents of the two groups read a median
  of 100.3% or more in the default build there. This was a gap in the port and not a
  place in memory: 71% of the document is white space, and the incremental reader stepped
  over it a byte at a time, as `yyjson_incr_read` does, where the readers of whole
  documents take indentation two spaces at a time. 4b21981 has the incremental reader do
  the same (section 6).

**Rows that only the default build has under 100%.** The default build is one place for
every function, and the commit moved them: the two closures and the 24 functions it
changed have other lengths, so in the plain build all but two of TJSON's functions stand
32 to 1,616 bytes later and half of yyjson's 48 (`nm` on the two). The same instructions therefore read differently in the default build of the
two heads, in both directions, and three such rows were taken apart
(`rows-under-100-ce4c30a.txt`, sections 4 and 5):

- **`ptr-get`** under Linux on the three Intel kinds: on the Xeon 6975P-C `marine_ik.json`
  87.1–88.9% (128.3–132.7% in c4a36a5's default build), `nested depth 48` 92.4–93.9%,
  `canada.json` 96.5–97.4% and `apache_builds.json` 96.7–97.9%; `marine_ik.json` 91.8–95.6%
  on the Xeon 8573C, and 93.7–94.3% with `nested depth 48` at 87.5–95.4% on the Xeon
  8370C. The three other builds read
  101.6–137.0% on these rows in every round on every machine. The cause is where one loop
  falls. `unsafePtrGetx`, the same instructions at both heads, scans a token for `/` and
  `~` in a loop of 22 bytes that begins 64 bytes after the function's start; at the head
  the function starts 48 bytes into a 64-byte line and the loop lies across two lines,
  where c4a36a5 had it within one. Run 48542780790 started the function at each of four
  offsets on nine Xeon 6975P-C, one Xeon 8573C and one Xeon 8370C: on the first,
  `marine_ik.json` takes 19.2–19.6 ns with the loop within a line at 0 or 16 bytes,
  20.3–20.5 at 32 and 24.3–25.1 across two lines at 48, which is the 24.2–24.8 of the
  build as compiled; the two other kinds agree. yyjson's `unsafe_yyjson_ptr_getx` has the
  same loop in 23 bytes and does the same: 21.3–21.8 ns with it within a line and
  24.8–25.7 with it across two. So the row is 86–90% when only TJSON's loop is across two
  lines, 101–105% when both are and 123–133% when only yyjson's is, and yyjson's second
  copy against yyjson moves from 90–94% to 110–115% with it.
- **`read-pretty numbers.json`** on the EPYC 7763 under Linux: a median of 93.2% in the
  default build on sixteen machines, 97.3% at c4a36a5, and 99.8–101.5% with
  `-align-all-nofallthru-blocks=5` (thirty-one rounds of thirty-two at 100% or more).
  TJSON's reader runs at 1.42 GB/s in the default build of both heads, the same
  instructions started on a line's first byte in both. What moved is yyjson's reader, the
  same C 48 bytes later, which reads the document at 1.53 GB/s where it read 1.46. Over
  the eight builds of the two heads yyjson's reader spans 1.46–1.53 GB/s and TJSON's
  1.42–1.54.
- **The incremental reader on `citm_catalog.json`** on the EPYC 7763 under Linux:
  95.2–97.3% in the default build and 108.2–111.6% in another on sixteen machines, the
  account of c4a36a5 ("Earlier runs": one white-space loop of `incrRead` across two
  lines). On the Xeon 6975P-C under Linux `incr-64k citm_catalog.json` reads
  102.7–103.7% in the default build at this head, for 96.7–98.4% at c4a36a5.

Other rows that the default build has under 100% on every machine of a kind and under
99% on one of them, each at 101.3% or more in another build there: on the EPYC 7763 `write-pretty numbers.json`
(96.7–97.9%, 103.4–104.4% in another), `write-escape canada.json` (98.7–99.3%,
101.3–102.2%) and `ptr-get apache_builds.json` (95.7–99.8%, 107.7–112.8%); on the EPYC
9V74 `read random.json` and `read-in-place random.json` (97.9–99.4%, 103.1–105.1%) and
`ptr-get` of `marine_ik.json` and `nested depth 48` (96.2–99.1%, 124.9–147.2%); on the
EPYC 9V45 `read-in-place random.json` (97.9–99.8%, 101.7–104.1%); on the Xeon 8573C
`read-in-place random.json` (98.9–99.9%, 106.3–107.6%) and `ptr-get` of `canada.json` and
`numbers.json` (96.5–99.7%, 112.5–131.3%); on the Xeon 8370C `build object add 200k
strn/uint` (98.2–99.7%, 101.3–105.4%) and `ptr-get` of `apache_builds.json`,
`canada.json` and `github_events.json` (97.5–99.4%, 105.8–111.3%). These were not taken
apart one by one; `bench-ce4c30a-under-100.txt` lists every one with its best other
build.

**What is known and what is not, at ce4c30a.** Known: the `obj-iter` rows had a cause in
the port and it is removed. Of the four rows that a machine still holds,
`write-float canada.json` reaches 100% or more on the same machines in a build of the
same sources with one no-op added; `write-minify canada.json` on Zen 5 under Linux
reaches a median of exactly 100.0% at one place of its main loop and is 0.3 to 0.5% short
at the others; and the two incremental rows on the Xeon 6973P-C under Windows reach 100%
in no build, which 4b21981 answers with a change to the reader. Not known: what inside
the Xeon 8370C makes the float writer answer to one instruction more (the tests that hold
every address show the period of five and stop there, because the hosted runners expose
no counters); why the two minifying loops are within half a percent of each other on Zen
5 under Linux only; and, as before, why a loop across two lines costs what it does on
each processor. The default build at ce4c30a is a worse draw for TJSON than c4a36a5's
was for `ptr-get` on the Intel machines under Linux, and a better one for the incremental
reader on `citm_catalog.json` on the Xeon 6975P-C (a median of 103.2% for 97.5%); neither
is a property of the sources.

**At c4a36a5, the head before ce4c30a.** Kept as it was written then; "the head" in it is c4a36a5, and what it says of `obj-iter` (an alignment directive in the benchmark) was superseded by the cause found at ce4c30a.

**The head, c4a36a5.** Four commits since 1a1680c change code, all of them in the mutable
API (section 6): 0d2ac2a and f5bea5f take hints off checks whose branches carry no weight
in yyjson's compiled code, dcef592 gives `valPoolGrow` yyjson's parameters, and c4a36a5
keeps f5bea5f's form of `mutObjAdd` for Linux and Windows on x86-64 and the earlier one
elsewhere. Of the 1,604 functions of the benchmark binary 1,571 are the same
instructions at 1a1680c and at c4a36a5 (`tools/fndiff.py` on hand builds of the two), the
readers, the writers and the incremental reader among them; the 32 that differ are the
`build` closures and the mutable API.

**The runs.** Seventy-eight machines of sixteen kinds, four builds of the same sources and
two rounds of every group and control on each (three builds under Windows arm64):
48427242509 (Linux arm64, macOS and Windows), 48427259394 (Linux on x86-64, any
processor), 48427307257 (gated on the EPYC 7763 and 9V74: thirteen), 48427276888 and
48447916059 (gated on the Xeon 8573C and the Xeon 8370C: three and two of a hundred jobs),
48427292744 and 48447919526 (gated on the EPYC 9V45: seven), and three runs gated on the
kinds the first ones had not drawn: 48457329091 (Neoverse-V3 under Linux: one of twenty
jobs), 48457335043 (Cobalt 200: two) and 48457332097 (EPYC 9V45, Xeon 6973P-C and Xeon
8370C under Windows: five EPYC 9V45 of thirty jobs and neither Xeon).
`bench-c4a36a5-*.txt` has one machine of each kind and `bench-c4a36a5-under-100.txt` is
`evidence.py -v` over all seventy-eight. The runners handed out no Xeon 6973P-C and no
Xeon 8370C under Windows at the head; `bench-f5bea5f-under-100.txt` and
`bench-0d2ac2a-under-100.txt` have those two kinds at the two commits before, with no row
under 100% in every build on either.

| System | CPU (machines) | lowest group, default build | rows under 100% in every round of the default build | of those under 100% in every build |
| --- | --- | --- | --- | --- |
| Linux arm64 | Neoverse-N2 (8) | `obj-iter` 100.0–100.7% | 0 to 2 | 0 |
| Linux arm64 | Neoverse-V3 (1) | `obj-iter` 99.9% | 3 | 0 |
| Linux x86_64 | EPYC 7763, Zen 3 (6) | `obj-iter` 97.2–98.4% | 10 to 11 | 2 on five, 1 on one |
| Linux x86_64 | EPYC 9V45, Zen 5 (9) | `obj-iter` 99.9–100.2% on six, `build` 101.8–102.0% on two, `write-float` 102.0% on one | 1 to 5 | 1 on one |
| Linux x86_64 | EPYC 9V74, Zen 4 (10) | `obj-iter` 98.7–102.8% | 4 to 7 | 1 on five |
| Linux x86_64 | Xeon 8573C (3) | `obj-iter` 100.3–100.4% | 4 to 6 | 0 |
| Linux x86_64 | Xeon 6975P-C (7) | `obj-iter` 99.9–100.5% | 3 to 5 | 1 on one |
| Linux x86_64 | Xeon 8370C (2) | `obj-iter` 99.6–99.7% | 4 | 1 on each |
| Windows arm64 | Cobalt 100, Neoverse-N2 (5) | `obj-iter` 99.3–99.9% on two, `build` 98.6–100.7% on three | 2 to 4 | 1 on two |
| Windows arm64 | Cobalt 200, Neoverse-V3 (3) | `obj-iter` 100.0–100.2% | 0 | 0 |
| Windows x86_64 | EPYC 7763, Zen 3 (4) | `obj-iter` 100.2–100.6% | 0 to 1 | 0 |
| Windows x86_64 | EPYC 9V45, Zen 5 (5) | `obj-iter` 100.0–100.9% | 2 to 4 | 1 on one |
| Windows x86_64 | EPYC 9V74, Zen 4 (4) | `obj-iter` 99.0–104.1% | 2 to 3 | 0 |
| Windows x86_64 | Xeon 8573C (2) | `obj-iter` 100.0–100.1% | 5 to 7 | 0 |
| macOS arm64 | Apple M1 (4) | `obj-iter` 100.1–103.6% on three, `write-float` 106.8% on one | 1 to 2 | 0 |
| macOS x86_64 | i7-8700B (5) | `obj-iter` 99.5–100.6% | 0 to 3 | 0 |

**Rows under 100% in every build on some machine at the head.** Six rows, on eighteen
machines of the seventy-eight; none on nine of the sixteen kinds. For comparison, yyjson's
second copy set against yyjson is under 100% in every build in 846 cases of a row on a
machine where TJSON is in 23 (`tools/ctlrate.py -q` over the same logs). Each of the six
has been taken apart since the runs, and for each the instructions are shown to run at
C's speed or better on that processor once they stand elsewhere, or yyjson's own code is
shown to move as far, or the row is shown level on that kind of machine with eight
rounds a build where the head's runs had two.

- **`obj-iter mut_obj_iter 64 keys`** on six EPYC 7763 of six under Linux (97.2–97.3% in
  the default build, 98.8–99.1% at best in the others, control 100.0–100.2%) and on five
  EPYC 9V74 of ten (96.7–98.1% and 99.8–99.9%). The cause is one alignment directive in
  the benchmark, not the iterator. The two closures are the same instructions with the
  same registers from the top of the loop to its end, but the compiler aligned one block
  of the loop to sixteen bytes in the closure that calls yyjson (`.p2align 4` before the
  load of the object's first key) and not in the closure that calls TJSON: thirteen
  bytes of padding that never run put yyjson's inner loop 96 bytes after the top of its
  outer loop and leave TJSON's 80 after. Hand builds give either closure the other's
  form (`benchalign`, `benchunalign`) and start the two so that both loops lie at the
  same offsets within their lines. In each of four such builds the row reads a median
  of 100.0% on both processors, where the build as the compiler made it reads 97.2% on
  the same machines in the same jobs: on four EPYC 7763, 100.0% in twelve rounds of
  twelve with TJSON's block aligned at yyjson's offset (both loops 2.10 ns a key, for
  2.10 and 2.16 as built) and 99.7–100.2% in the three others; on eleven EPYC 9V74, 17
  to 22 rounds of 33 at 100% or more in the four (2 of 33 as built), TJSON's loop taking
  yyjson's 1.82 ns a key with the directive and yyjson's taking TJSON's 1.88 without
  it. On the EPYC 7763 the rows for 8 and 1024 keys go the same way (96.6–98.2% and
  96.5–97.4% as built, medians of 99.9–100.0% and 99.7–99.9% in the four). Before the
  directive was seen the loops had been timed by themselves at each of the 64 starts
  within a line: on the EPYC 7763 both follow one map, 438 to 469 cycles a walk, which
  gives the row at the runners' starts (96.1–96.9%) and, to within 1.7 points, at five
  pairs of places tried in the benchmark, where TJSON reads 102.9–103.8% in twenty-four
  rounds of twenty-four with its loop at the faster place and yyjson's at the slower.
  On the EPYC 9V74 the copies did not show the gap and no start of TJSON's closure, to
  four bytes, closed it (medians of 96.8–97.7% at sixteen starts on five machines),
  which is what led to reading the two closures' directives
  (`obj-iter-loop-alone-c4a36a5-linux-x86_64.txt`, sections 1 to 6). The directive had
  been exchanged once before, at 764386d on one Xeon 8573C for the row of 8 keys, with
  the closures left where the exchange put them, and the row had not moved (below,
  "Earlier runs"); what levels the row here is the directive together with the same
  offsets for the two loops.
- **`read-pretty numbers.json`** on five EPYC 7763 of six under Linux: 96.8–97.9% in the
  default build and 99.1–99.8% at best in the others; the sixth reads 100.5% in one. Its
  control reads 104.6–105.5% in the default build: yyjson's second copy is five points
  ahead of yyjson there. `readRootPretty` is the same instructions as at 1a1680c, where
  the row read 102.9–105.9% in the default build on four machines of four; TJSON's side
  was at 1.54–1.57 GB/s then and is at 1.41–1.43 now. The row follows how far into a
  64-byte line that one function starts. The head's build starts it on a line's first
  byte (0xced80 on the runners), and so does a hand build that has it 128 bytes
  further on: 96.6–97.7% and 94.8–96.7%. Started 16 bytes into a line the row reads
  104.2–110.7% in fifteen rounds of fifteen on five machines, at 32 bytes 99.1–102.2%
  and at 48 bytes 96.4–99.5%; `-align-all-functions=6`, which starts every function of
  TJSON on a line, reads 92.9–94.6% at both commits. Under a sampler, on three
  machines, 49.4–54.4 of the 69.7–73.9 samples in a thousand that the function gains at
  0 bytes over 16 are on the instructions after `cvtsi2sd` and `divsd` of the number
  reader, which yyjson's reader has in the same order. Sixteen starts four bytes apart
  give four flat levels, 1.42, 1.58, 1.51 and 1.45 GB/s (the number reader moves in
  sixteens: a block near the function's top is aligned). And with every address held,
  the row answers to the number of instructions that run before a number's digits:
  twelve bytes there as one to twelve no-ops read 96.5% to 99.3% on four machines, and
  forty-eight bytes as four to sixteen read 93.8% to 97.0% on five, the machines
  agreeing on the order both times. In both tests the one period that fits is six
  (correlations of 0.73 and 0.89 between k and k+6, none above 0.55 for any other
  period), which is the number of instructions the Zen 3 core dispatches a cycle, and
  six or twelve more no-ops a number cost 0.2 to 0.4 points, so the reader is not short
  of instructions a cycle. What the row answers to is how its instructions fall into
  the groups of six, which the start within a line sets for the whole function (by
  AMD's description the cache of decoded instructions ends its entries at line ends)
  and a no-op for what follows it. The Intel processors do not move on this row with
  the build (TJSON 5 to 9% ahead in all four on each), and on the EPYC 7763 yyjson's
  reader moves too, 1.46 GB/s in the default build and 1.51–1.54 in the others
  (`read-pretty-numbers-phase-c4a36a5-linux-x86_64-epyc-7763.txt`). That a place in a
  group of six changes when an instruction runs on this processor was read from it with
  a loop of nothing but additions: at 45 instructions a pass, three chains of additions
  take 9.00 or 9.33 cycles and two chains 9.00 or 8.50 by the number of no-ops before
  them, with a period of exactly six, on three machines
  (`groups-alone-linux-x86_64.txt`).
- **`write-float canada.json`** on two Xeon 8370C of two under Linux: 98.6–99.0% in the
  default build and 98.3–99.1% in the others (one round of 91.9% aside). TJSON's writer executes fewer instructions
  and jumps on the row than yyjson's (callgrind,
  `write-float-c-placement-1900be5-linux-x86_64-xeon-8370c.txt`). The row answers to
  the instructions that run and not only to their addresses: four bytes at the top of
  one block read 101.1–101.4% as one no-op, 100.4–100.9% as two and 99.5–99.7% as four,
  against 98.9–99.3% with nothing. yyjson's writer does the same against its own
  unedited self, 97.4–101.1% with one to five no-ops added, so the 1.0–1.4 points the
  row is short lie inside what one C function spans against itself on this processor
  (`write-float-noops-c4a36a5-linux-x86_64-xeon-8370c.txt`). What counts them is the
  core's allocation of five instructions a cycle. With ten bytes at one place on the
  path made of one to ten no-ops, so that no address differs between the ten builds,
  the row has a period of five in the number of no-ops on two machines: k and k+5 read
  within 0.2 points of each other (97.4 and 97.5, 97.7 and 97.5, 98.1 and 98.1, 96.8
  and 96.9, 96.1 and 96.2) while the five classes span 2.0, and no period of 3, 4 or 6
  fits within 1.2. yyjson's writer against its own unedited self does the same, pairs
  within 0.4 and classes from 99.9% to 101.0%
  (`write-float-noop-count-c4a36a5-linux-x86_64-xeon-8370c.txt`). So each instruction
  that runs shifts the place of every later one within its group of five, and the
  row's 0.7 to 1.4 points are one grouping of five on a processor where the grouping is
  worth 2.0 points to this code and 1.1 to C's. What a place in the group does to an
  instruction was then read from the processor with a loop of nothing but additions
  (`groups-alone-linux-x86_64.txt`, four Xeon 8370C): the core takes exactly five
  instructions a cycle; additions that are ready wait while an arithmetic unit is idle
  (three chains of eight additions take 9.1 to 9.6 cycles a pass where 8 would do, one
  chain 8.00), so the unit is settled before the addition is ready; and the wait moves
  by 0.25 to 0.88 of a cycle with the additions' places within the groups when a pass
  is 30, 35, 40 or 45 instructions and by 0.04 to 0.08 at ten other lengths, where the
  places rotate.
- **`obj-iter mut_obj_iter 8 keys`** on one Xeon 6975P-C of seven under Linux (99.8% in
  the default build and 99.9% at best in the others; the six others reach 100.1–100.6%
  in a build) and on two Cobalt 100 of five under Windows (97.8–99.8% in every round of
  three builds; two others read 100.0–101.0% in the default build and the fifth 98.0%
  and 101.5%). On the Xeon 6975P-C it is the directive of the row above: on nine
  machines the build as the compiler made it reads 98.7–99.9% in twenty-seven rounds
  of twenty-seven, and the four builds that give both loops one layout read medians of
  100.0%, with 16 to 25 rounds of 27 at 100% or more
  (`obj-iter-loop-alone-c4a36a5-linux-x86_64.txt`, section 6). Under Windows on arm64
  the loops are the same twenty-eight instructions with the same registers
  (`obj-iter-loops-c4a36a5-windows-arm64.txt`), and no hand build exists there, so the
  row was measured again with eight rounds a build on eleven Cobalt 100: in the default
  build every machine reads 100.0% or more in three to seven rounds of eight, and the
  eighty-eight rounds have a median of 100.0% with both loops at 1.00 ns a key. The two
  builds that align every function read medians of 99.6% and 99.5% (TJSON's loop 1.01
  ns), which is where those builds put the closures
  (`three-rows-eight-rounds-c4a36a5.txt`).
- **`write-minify canada.json`** on one EPYC 9V45 of nine under Linux: 99.9% in the
  default build and 99.9% at best in the others, with the control at 100.1%. The eight
  other machines read 99.6–100.6% in the default build, each of them 100.0% or more in
  one of its two rounds, and 100.1–100.3% in the best of the others: the row is level
  to within a few tenths on every machine, and that one did not reach 100.0% in eight
  rounds. Measured again on five EPYC 9V45 with eight rounds a build, every machine
  reads 100.0% or more in the default build (in 1 to 8 rounds of 8), the forty rounds
  have a median of 100.0%, and of the four other builds two read medians of 100.0% and
  two 99.7% and 99.8%, the control reading 99.9% in the lowest
  (`three-rows-eight-rounds-c4a36a5.txt`). On the machine that held the row at the head
  the same test holds three rows of yyjson's second copy against yyjson
  (`control-per-machine-c4a36a5.txt`).
- **`build array append 1M uint`** on one EPYC 9V45 of five under Windows: 99.8% in the
  default build and 99.8% at best in the others, and on that machine yyjson's second
  copy of the loop reads 99.1% of yyjson. The four other machines read 98.5–102.9% in
  the default build and 100.4–109.2% in the best of the others. Measured again on two
  EPYC 9V45 under Windows with eight rounds a build, both machines read 100.0% or more
  in every one of five builds (in 2 to 6 rounds of 8); the builds' medians are 99.6% to
  100.3%, the control's 100.0% to 100.3%, and the rounds of one build on one machine
  span 1.2 to 5.9 points (`three-rows-eight-rounds-c4a36a5.txt`).

Every machine that holds a row of TJSON's at the head holds more rows of yyjson's second
copy against yyjson by the same test: 3 to 19 of 179, for 1 or 2 of TJSON's
(`control-per-machine-c4a36a5.txt`, `tools/ctlrate.py -m`).

**Rows under 100% in the default build that another build of the same sources clears.**
The rule does not hold these against parity. The larger ones:

- **`incr-64k` and `incr-whole` of `citm_catalog.json`** under Linux on the EPYC 7763
  (95.0–97.4%), the EPYC 9V74 (96.2–97.8%), the Xeon 8573C (96.0–97.7%) and the Xeon
  6975P-C (97.5–99.1%), on every machine of each: 107–114% in the best of the other builds. `incrRead` is the same
  instructions as at 1a1680c, where the default build read 124–150% on the four kinds.
  The cause is where two functions lie in that build
  (`incr-citm-catalog-loops-c4a36a5-linux-x86_64.txt`):
  - The hottest places of both readers on this document are the loops that skip white
    space, four instructions in 16 or 18 bytes. In the default build yyjson's lies
    within one 64-byte line of code, and TJSON's loop for the white space before an
    object's closing brace lies across two (a sampling profile on three machines).
  - With only the start of `incrRead` moved, TJSON reads the document at 1.92–1.96 GB/s
    on the EPYC 7763 started 0 bytes into a line and at 1.76–1.79 started 48 bytes in,
    which is where the default build starts it and how fast it reads there (1.74–1.81 in
    eleven rounds of twelve);
    on the EPYC 9V74 2.42–2.43 and 2.27–2.28 on one machine, on the Xeon 6975P-C
    2.30–2.34 and 2.17–2.26 (fourteen machines, three rounds a build).
  - By itself the loop takes two cycles for a byte of white space on the EPYC 7763 and
    9V74 when it lies across two lines and 1.0 to 1.4 when it lies in one, yyjson's loop
    and TJSON's alike; on the Xeon 6975P-C 1.7 to 2.7 for 1.0 to 1.1 at runs of 8 and 32
    spaces; on an Emerald Rapids Xeon 2.1 to 2.3 for 1.4 at runs of 8 (`micro wsloop`,
    sixteen machines and the development container).
  - yyjson's reader, whose bytes no build changes, reads the document at 1.82–1.89 GB/s
    on the EPYC 7763 in the default build, with that loop in one line, and at 1.45–1.49
    in hand builds that have all of it 16 bytes further on, with that loop and a second
    across two. Its reader has three such loops, and its three speeds are none, one or
    two of them across a line: the function's start within its line, read on the
    runners in each of the four builds, gives none in the default build and with
    aligned blocks (1.82–1.93), one with aligned functions (1.73–1.80) and two in the
    hand builds.
  So in the default build TJSON's reader is at the slowest of four places and yyjson's at
  the faster of its levels, by the linker's arithmetic and not by either's code.
- **`ptr-get numbers.json`** (92.9–97.1%; 101.0–101.5% in the best of the others, control
  96.9–98.1%), **`write-pretty numbers.json`** (95.2–97.5%; 103.9–104.4%) and
  **`obj-iter mut_obj_iter 8 keys`** (97.6–98.0%; 100.3–101.0%) on six EPYC 7763 of six
  under Linux. The last is the closures' place again: 99.5–100.3% in the four builds
  that move them.
- **`build object add 200k strn/uint`** on the Cobalt 100 under Windows (92.5–101.8% in
  the default build on five machines, 100.6–109.0% in the best of the others, control
  99.6–109.1%) and on the Xeon 8370C under Linux (98.0% and 100.6%; 103.7–104.2%).
- **`read` of `github_events.json` and `random.json`** on the EPYC 9V45 under Linux
  (97.4–109.0% and 97.9–99.9% in the default build on nine machines; 103.6–112.1% in the
  best of the others) and **`read marine_ik.json`** on two Xeon 8573C under Windows
  (98.3–99.2%; 106.9–107.6%).

**What was learnt about `build object add 200k strn/uint` on the two Xeons.** The row is
no longer under 100% in every build on either (the Xeon 8370C reads 98.0% and 100.6% in
the default build and 103.7–104.2% in another; the Xeon 8573C 99.4–127.3% and
125.9–142.0%), but it had been the row with the longest history and its behaviour is now
accounted for. A pass of the loop, yyjson's or TJSON's, loads the pool's cursor, adds to
it and stores it twice, and each load waits for the store before it.
- On the Xeon 8370C the two loops by themselves take from 10 to 18 cycles a pass
  according to where they start within a 64-byte line, the same start giving the same
  time on every machine, and yyjson's loop does what TJSON's does. Ten cycles is what
  the processor's width allows for the forty-eight instructions of a pass. A store and
  its reload by themselves take 7.54 cycles there when the load is ready early and 6.46
  when its address arrives a cycle late: the wait is not a fixed number on this
  processor but depends on when the load is ready to run, and in the loop it comes to 5
  to 9 cycles a pair by how the instructions fall around the loads. Averaged over the 64
  starts TJSON's loop takes 2.9–5.6% more time than yyjson's (twelve rounds of twelve on
  six machines) and 1.9–5.1% less with one four-byte no-op added to its pass (twelve of
  twelve): yyjson's pass has one instruction more than TJSON's, a reload of a flag from
  the stack that TJSON's code does not need, and on this processor a pass of this shape
  is faster on average for being one instruction longer. In the benchmark the no-op
  takes the row from 97.4–98.6% to 100.0–100.1%. Giving TJSON's load yyjson's form of
  addressing, which an earlier edit had seemed to show was the cause, changes nothing
  (97.5–98.2%).
- On the Xeon 8573C the processor hands a stored value to the load that reads it back
  without waiting, in one cycle, when a pass has one such pair, and mostly fails to when
  it has two on the same address (2.8 to 5.3 cycles each, median 5.24). The object-add
  loop has two, and its two speeds there are that short cut taken or not, for yyjson's
  loop as for TJSON's.
- On the Xeon 6975P-C and on the EPYC 7763, 9V74 and 9V45 the pair costs about a cycle
  in every form and the loops do not move with their start.
(`build-object-add-loop-alone-c4a36a5-linux-x86_64.txt`,
`store-reload-alone-3a500d3-linux-x86_64.txt`,
`build-object-add-cursor-linux-x86_64-xeon-8370c.txt`.) No instruction was added to
`mutObjAdd` for the Xeon 8370C: the row passes the rule there, on the EPYC 9V74 yyjson's
extra reload costs its loop a cycle and a half a pass that TJSON's does not pay (11
cycles against 9 to 9.5), and an instruction that does nothing is not something to
write into a library for one processor.

**What the head does not have.** No source is tuned to a placement. Where padding one
block lifts a row, padding its neighbours lowers the same row by more (the float writer
above), and where two forms of one piece of code were set against each other one form's
lead on a row became the other's with a different alignment of the same sources (the
nil checks under Linux on x86-64, `nil-check-forms-9e6e9fa-linux-x86_64.txt`, section 6).

**What is known and not known at the head.** The two rows that were open are traced to
one thing, the groups in which a core takes instructions into its out-of-order engine:
five a cycle on the Xeon 8370C, where the float writer's row repeats exactly with a
period of five no-ops in TJSON's writer and in yyjson's, and six on the EPYC 7763, where
the number reader's row follows a period of six less exactly and follows the start
within a line, which sets the groups for the whole function. Both were found by holding
every address and varying only how many instructions run
(`write-float-noop-count-c4a36a5-linux-x86_64-xeon-8370c.txt`, sections 6 to 8 of
`read-pretty-numbers-phase-c4a36a5-linux-x86_64-epyc-7763.txt`). The step after, what a
place in its group does to an instruction, was read from both processors by timing a
loop in which nothing else can vary, chains of register additions padded with no-ops
(`groups-alone-linux-x86_64.txt`; four Xeon 8370C, three EPYC 7763, three Xeon 6975P-C,
six EPYC 9V74, two EPYC 9V45): on the Xeon 8370C an addition that is ready waits while
an arithmetic unit is idle, and how long follows its place within the groups of five
(the pass moves with the place only at lengths that are multiples of five); on the EPYC
7763 the same loop is a third or a half of a cycle a pass slower or faster by the place,
with a period of exactly six; the Xeon 6975P-C does it with a period of six over as
much as 8.0 to 12.9 cycles, and the EPYC 9V45 not at all. The `obj-iter` rows, whose
case on the EPYC 9V74 the copies of the loops had not reproduced, are one alignment
directive that the compiler gives one of the benchmark's two closures: with one layout
for both loops the row is level on the EPYC 7763, the EPYC 9V74 and the Xeon 6975P-C
(above). What stays unread, because the
hosted runners expose no counters (section 7), is which instructions of the float
writer and of the number reader wait in that way; the rows are held to parity by what
is measured on them: for the reader the same instructions reading 104–111% started
sixteen bytes on, and for the writer yyjson's writer moving as far against itself as
the row is short, and one no-op that puts TJSON's at 101.1–101.4%. Also open: eight byte tests of the incremental reader
keep a form AMD processors do not fuse, which costs nothing on the row they were looked
at for and one to three points on rows that are ahead (section 10).

**A correction to what this section said before.** The development container's build of
the benchmark has every function 16 bytes above the runners' build of the same sources
(`readRootPretty` at 0xced90 for 0xced80, the two `obj-iter` closures at 0x2b490 and
0x2b5d0 for 0x2b480 and 0x2b5c0; job `addr`, runs 48461858177 and 48461870037, default
build and plain hand build alike). Addresses had been read from the container. Two
conclusions rested on that and are withdrawn: that the compiler's place of
`readRootPretty` and the `phase16` hand build put the function at the same offset within
a line 128 bytes apart, and that yyjson's `obj-iter` loop kept its time at its own
offset on another page. In both cases the builds compared differ by 16 bytes within the
line, and the offset within the line accounts for the rows (above). The same passage
said that the `build` loop on the EPYC 7763 at 1a1680c follows address bits above the
offset within a line (`build-places-1a1680c-linux-x86_64.txt`). That was asked again at
the head with addresses read on the runners, and it is withdrawn too: yyjson's loop of
`array append 1M uint` takes 2.13–2.15 ns an append started 0 or 48 bytes into a line,
at three addresses in three pages, and 2.03–2.04 started 16 or 32 bytes in, at three
addresses, on five machines; and the older file's own builds fit that map once its
plain build is put the 16 bytes lower (`build-places-c4a36a5-linux-x86_64-epyc-7763.txt`).
The 16 bytes arise before the code: `_init` is already 16 bytes lower on a runner
(0xc5a0 for 0xc5b0, run 48494044082), so they come from the tables the two systems
write for their own libraries and not from these sources. Also: on the runners a hand
build with `phase`, `benchphase` or `place` starts its whole text 16 bytes later than
the plain build, because those options raise the text's alignment, so yyjson and the
benchmark move by 16 bytes in every such build. The builds of one such family differ
from each other only in the function named, and that is the comparison that holds;
comparing them with the plain build compares two things at once.

**At 1a1680c, the head before c4a36a5.** Kept as it was written then; "the head" in it is 1a1680c.

**The head, 1a1680c.** One commit since 9d133ea changes code, and only what Linux on x86-64
compiles (section 6): the nil checks of `mutValOne`, `mutValOneStr`, `mutArrAppend`,
`mutArrPrepend`, `mutArrRemoveFirst` and `mutObjAdd` have one form on every platform. The
form Linux on x86-64 had compiled until then laid the paths for `nil` inside the
benchmark's loops: a pass of `array append 1M uint` took two taken jumps where yyjson's
takes one, and a pass of `object add 200k strn/uint` three
(`build-places-28cc8b4-linux-x86_64.txt`, counted by callgrind). The second row had read
99.2–99.8% on the EPYC 9V45 at each of eight places of its closure on three machines, which
is what a row does when the loop is the cause and its place is not. With one form the
loops execute yyjson's instructions with yyjson's taken jumps, and that row reads a
median of 100.3% in the default build on six EPYC 9V45, with seven rounds of twelve at 100% or
more, and 100.0–101.2% in the best build of each machine.

**The runs.** Linux on x86-64 was measured at 1a1680c on thirty-four machines of six
kinds: a run on every runner label (48297048141: four EPYC 7763, seven EPYC 9V74, one Xeon
8573C, four Xeon 6975P-C), a run gated on the Xeon 8573C and the Xeon 8370C (48297068347: ten
and two) and a run gated on the EPYC 9V45 (48308765992: six). Every other platform was
measured at ddbcb9d, and compiles at 1a1680c the sources it compiled then; those runs are
described under "Earlier runs". Four builds of the same sources and two rounds of every
group and control on ninety-nine machines of eighteen kinds
(`bench-1a1680c-linux-x86_64-*.txt` and `bench-ddbcb9d-*.txt`, one file per kind of
machine; `bench-1a1680c-under-100.txt` and `bench-ddbcb9d-under-100.txt`, which are
`evidence.py -v` over the logs). Under Windows arm64 a machine has three builds, not four
(the compiler stops on `-align-all-nofallthru-blocks=5` there).

| System | CPU (machines) | lowest group, default build | rows under 100% in the default build | of those under 100% in every build |
| --- | --- | --- | --- | --- |
| Linux arm64 | Neoverse-N2 (7) | `obj-iter` 98.4–100.3% | 2 to 4 | 1 on one |
| Linux arm64 | Neoverse-V3 (17) | `build` 99.5–100.6% on seven, `obj-iter` 99.9–100.0% on ten | 1 to 4 | 0 |
| Linux x86_64 | EPYC 7763, Zen 3 (4) | `obj-iter` 100.1–100.7% | 2 to 4 | 2 on one |
| Linux x86_64 | EPYC 9V45, Zen 5 (6) | `obj-iter` 99.9–102.1% | 5 to 8 | 1 on one |
| Linux x86_64 | EPYC 9V74, Zen 4 (7) | `obj-iter` 100.0–100.5% on six, `write-float` 101.9% on one | 2 to 4 | 0 |
| Linux x86_64 | Xeon 8573C (11) | `obj-iter` 100.0–103.2% on ten, `build` 97.9% on one | 0 to 4 | 1 on one |
| Linux x86_64 | Xeon 6975P-C (4) | `obj-iter` 100.1–100.4% | 0 to 1 | 0 |
| Linux x86_64 | Xeon 8370C (2) | `write-float` 100.0%, `obj-iter` 100.1% | 2 to 4 | 1 on each |
| Windows arm64 | Cobalt 100, Neoverse-N2 (8) | `obj-iter` 99.2–100.2% on six, `build` 99.8–100.3% on two | 1 to 3 | 0 |
| Windows arm64 | Cobalt 200, Neoverse-V3 (6) | `obj-iter` 100.0–100.5% | 0 to 1 | 0 |
| Windows x86_64 | EPYC 7763, Zen 3 (4) | `obj-iter` 99.9–100.1% | 1 to 3 | 0 |
| Windows x86_64 | EPYC 9V45, Zen 5 (1) | `obj-iter` 100.7% | 1 | 0 |
| Windows x86_64 | EPYC 9V74, Zen 4 (2) | `write-float` 100.1–100.2% | 3 to 5 | 0 |
| Windows x86_64 | Xeon 8573C (9) | `obj-iter` 99.9–100.9% | 0 to 3 | 0 |
| Windows x86_64 | Xeon 6973P-C (1) | `obj-iter` 100.2% | 4 | 0 |
| Windows x86_64 | Xeon 8370C (1) | `obj-iter` 100.1% | 0 | 0 |
| macOS arm64 | Apple M1 (4) | `obj-iter` 99.8–104.2% on three, `write-float` 106.9% on one | 0 to 3 | 0 |
| macOS x86_64 | i7-8700B (5) | `obj-iter` 100.0–103.0% | 5 to 9 | 1 on each |

**Rows under 100% in every build on some machine at the head.** Five rows, on eleven
machines of the ninety-nine. Two that were on this list at 9d133ea are off it: `build
object add 200k strn/uint` on the EPYC 9V45 (above) and `build array append 1M uint` on the
Xeon 8370C (99.3% and 103.2% in the default build on the two machines, 102.7% and 102.5% in
the best of the others).

- **`write-float canada.json`** on two Xeon 8370C of two under Linux: 98.7% and 98.6% in
  the default build and 99.0% and 99.2% at best in the three others. Three things are
  measured about it. TJSON does less work on the row than yyjson: its float writer and
  root writer together execute 98.9% of the instructions yyjson's execute and take 90.9%
  of the jumps (callgrind, `write-float-c-placement-1900be5-linux-x86_64-xeon-8370c.txt`).
  The row answers to four bytes: with the sixth basic block of `writeF32Raw` started on
  a 16-byte boundary it reads 100.3–100.8% in twelve rounds of twelve on four machines,
  and with the twelfth 95.1–95.5%
  (`write-float-placement-c5bf57c-linux-x86_64-xeon-8370c.txt` and the file above). And
  yyjson's own writer answers to the same treatment: its control copy, set against
  yyjson as built, reads 100.5–101.6% with any one of blocks 5 to 14 padded and
  97.1–97.8% with two instructions put before its `tzcnt`, so one C function against
  itself spans 97.1–101.6% on this processor through four bytes in one block. The
  writers run from the decoded cache, not the legacy decoder (a length-changing prefix
  on the path of every number costs nothing). What in that cache or after it answers to
  four bytes is not known.
- **`build prepend+remove_first 200k`** on one EPYC 7763 of four (99.5% in the default
  build, 99.3% at best in the others) and one Xeon 8573C of eleven (99.8% and 99.8%)
  under Linux. The two sides execute the same forty-nine instructions a pass in the same
  order with the same three taken jumps, one store differing in how it addresses the
  pool cursor (callgrind and `linuxprof/looporder.py`), which is not what the EPYC 7763
  answers to (below). The other three EPYC 7763 read 100.0–100.4% in the default build
  and each of the other ten Xeon 8573C reads 100.1% or more in one build. With the two
  loops' places exchanged the row reads 103.2–108.5% in eighteen rounds of eighteen on
  six Xeon 8370C, and on three EPYC 7763 it is yyjson's loop that has a place where it
  takes 95.2% of its time elsewhere (`build-places-1a1680c-linux-x86_64.txt`).
- **`obj-iter mut_obj_iter 1024 keys`** on one EPYC 7763 of four (99.8% and 99.9%) and
  one EPYC 9V45 of six (99.5% and 99.6%) under Linux. The two closures are the same
  instructions with the same registers; yyjson's has a stack protector outside the
  loop. The other machines of the two kinds read 100.1–106.0% in the default build.
- **`obj-iter mut_obj_iter 8 keys`** on one Neoverse-N2 of seven: 99.1% in the default
  build and 99.9% at best in the others. The two loops are the same twenty-eight
  instructions; with their places exchanged the row reads 102.2–104.3%; and two starts
  of sixteen within a 64-byte line are slow for either library, by a fixed 0.2 to 0.4 ns
  for each entry of the loop (`obj-iter-places-28cc8b4-linux-aarch64-neoverse-n2.txt`).
  The default build has TJSON's loop at one of the two.
- **`read-pretty numbers.json`** on five Intel Macs of five: 96.0–96.3% in the default
  build and 98.8% at best in the others. Its control reads 96.4–97.0% in the default
  build: yyjson's own second copy is as far behind yyjson there as TJSON is. On three
  machines given eight builds of the sources
  (`read-pretty-numbers-builds-9d133ea-macos-x86_64-i7-8700b.txt`) the row reads
  101.7–102.1% in nine rounds of nine with `-align-all-nofallthru-blocks=6` and
  103.8–104.3% in nine of nine with `-align-all-blocks=4`. This is the jump erratum of
  section 10, which the toolchain mitigates for ELF and not for Mach-O.

**Rows under 100% in the default build that another build of the same sources clears.**
The rule does not hold these against parity. The larger ones, and what is measured about
each:

- **`build array append 1M uint`** on four EPYC 7763 of four under Linux: 92.7–95.4% in
  eight rounds of eight in the default build, a median of 100.1% with
  `-align-all-nofallthru-blocks=5` (six rounds of eight at 100% or more). The loop has
  two speeds on this processor about 5% apart, and its place decides which
  (`build-places-1a1680c-linux-x86_64.txt`, fifteen machines in three runs). The two
  loops are the same thirty-five instructions with one taken jump. yyjson's runs at the
  faster speed where the default build has it and at the slower one in a build that
  puts the same bytes at the same offset of another page; moved by 8 to 24 bytes it is
  slow, by 32 to 56 fast. yyjson against itself does the same: the control row's two
  sides are one merged function that holds this loop byte for byte, and it takes 94.4–
  95.3% of the reference time in the builds that leave it in place and 98.2–101.1% in
  those that move it. The two loops differ in two details, and each was exchanged in
  the assembly. The store's addressing is not the cause: yyjson's loop with TJSON's
  store stays fast, TJSON's with yyjson's stays slow. The order of the blocks is: in its
  own order TJSON's loop was slow at each of the eleven places it was put, and in
  yyjson's order it runs at the faster speed at one of the places tried, where the row
  reads 105.5–106.2% (twenty rounds of twenty-one on seven machines). The order is the
  compiler's for the benchmark's closure. No change to TJSON's source that changes it
  was found, and none is kept that only moves code.
- **`build object add 200k strn/uint`** on two Xeon 8370C of two under Linux: 89.2% and
  97.0% in the default build, 102.7% and 102.0% in the best of the others. On six
  machines given hand builds, yyjson's loop keeps its time wherever TJSON's is put, and
  TJSON's takes 96.4–97.1% of yyjson's time at two places of six and 103.5–105.8% at
  the other four; the row reads 102.4% and 102.9% at the two (the same file).
- **`write-minify numbers.json` and `write-escape numbers.json`** on seven EPYC 9V74 of
  seven under Linux: 97.7–98.7% in the default build, 102.1–104.4% in the best of the
  others on every machine.
- **`read` and `read-in-place` of `apache_builds.json` and `github_events.json`** on six
  EPYC 9V45 under Linux: 91.5–101.2% in the default build, 104.4–114.7% in the best of
  the others, and the control of `read`, yyjson against its own copy, 94.4–102.2%.

**What the head does not have.** No source is tuned to a placement. Where padding one
block lifts a row, padding its neighbours lowers the same row by more (the float writer
above), and where two forms of one piece of code were set against each other one form's
lead on a row became the other's with a different alignment of the same sources (the
nil checks under Linux on x86-64, `nil-check-forms-9e6e9fa-linux-x86_64.txt`, section 6).

**What is not known at the head.** Which part of each processor answers to the place of
this code. For the `build` loop on the EPYC 7763 the bits of the address above the
offset within a page decide, which points away from the instruction cache and the cache
of decoded instructions and toward what takes higher bits, the branch predictor's tables
among them; that is an inference, not a reading. For the float writer on the Xeon 8370C
the legacy decoder is ruled out and nothing is ruled in. For `mut_obj_iter` on the
Neoverse-N2 the cost is a fixed time for each entry of the loop at two starts of
sixteen. The hosted runners expose no counters (section 7), so none of the three was
read from the processor.

**At 9d133ea, the head before 1a1680c.** Kept as it was written then; "the head" in it is 9d133ea.

**The head, 9d133ea.** Two commits since d237e14 change what the numbers mean, and both
came out of rows that were under 100% in every build.

The timing function (2466e86, section 8). Until then `race` was compiled once for each
pair of closures, and where the timed work is inline code (`build`, `obj-get`,
`obj-iter`) yyjson's loop was in it twice, once at each of the two places that time it,
while TJSON's was one function called from both. A row was the better of two copies of
yyjson's loop against one copy of TJSON's, and the controls did not show it because
both of their sides were inlined. Two copies of one loop are not the same speed
(`race-copies-2466e86-linux-x86_64.txt`, six builds on four EPYC 7763, one Xeon 8573C
and one Xeon 8370C): yyjson's second copy of `array append 1M uint` takes 104.8–106.7%
of the first's time on the EPYC 7763 in one build, in twelve rounds of twelve, and
93.3–95.1% in another, in eleven of twelve; on the Xeon 8370C the second copy of
`object add 200k strn/uint` takes 78.0–91.4% of the first's. One copy called from two
places reads 99.0–101.1% in 1,250 of 1,260 readings on the EPYC 7763.
With one copy a side, `prepend+remove_first 200k` on the Xeon 8370C, which the run at
d237e14 had at 89.5–91.8% in three builds of four on four machines of five, reads
99.2–101.8% in all three builds measured.

`mutValOneStr` (ddbcb9d, section 6). With the timing function repaired, `build object
add 200k strn/uint` read a median of 96.6–99.1% on nine Neoverse-V3 in each of eight
builds, and 96.5–96.6% in twenty-seven rounds of twenty-seven in the one build where
both loops run at a fixed rate. The loops were listed: fifty instructions for TJSON, forty-
eight for yyjson, the two being a test of the string pointer that the optimizer could
not drop and a load that it split because of the test. Without the test the loops are
forty-eight instructions each and the row reads 100.0% in twelve rounds of twelve in
that build (`object-add-arm64-ddbcb9d.txt`). The change is in code that Linux on x86-64
does not compile, and that platform's benchmark binary is the same byte for byte in
`.text`, `.rodata` and `.data` before and after.

**The runs.** Linux on x86-64 was measured at 2466e86 and, its code being unchanged,
not again; every other platform was measured at ddbcb9d, whose sources 9d133ea has.
Four builds of the same sources and two rounds of every group and control on
eighty-five machines of eighteen kinds (`bench-2466e86-linux-x86_64-*.txt` and
`bench-ddbcb9d-*.txt`, one file per kind of machine; `bench-2466e86-under-100.txt` and
`bench-ddbcb9d-under-100.txt`, which are `evidence.py -v` over the logs). Twenty under
Linux on x86-64: eight from a run on every runner label (48203780613) and twelve from
a run gated on the Xeon 8573C and the Xeon 8370C (48215294026). Thirty-three from a
run on every label but `ubuntu-24.04` (48228569104); sixteen Neoverse-V3 (48229714811);
ten under Windows from a run gated on the Xeon 8573C and the Xeon 6973P-C
(48229718583); six Cobalt 200 (48245523660). Under Windows arm64 a machine has
three builds, not four: the compiler stops on `-align-all-nofallthru-blocks=5` there,
as it has in every run with that build, and GitHub shows those jobs as failed after
their three builds have run. The files `bench-2466e86-*.txt` for the other platforms
are the run before ddbcb9d.

| System | CPU (machines) | lowest group, default build | rows under 100% in the default build | of those under 100% in every build |
| --- | --- | --- | --- | --- |
| Linux arm64 | Neoverse-N2 (7) | `obj-iter` 98.4–100.3% | 2 to 4 | 1 on one |
| Linux arm64 | Neoverse-V3 (17) | `build` 99.5–100.6% on seven, `obj-iter` 99.9–100.0% on ten | 1 to 4 | 0 |
| Linux x86_64 | EPYC 7763, Zen 3 (2) | `build` 99.7–100.1% | 5 | 0 |
| Linux x86_64 | EPYC 9V45, Zen 5 (2) | `obj-iter` 100.1–100.4% | 3 to 5 | 1 on one |
| Linux x86_64 | EPYC 9V74, Zen 4 (2) | `obj-iter` 100.2–102.8% | 4 | 0 |
| Linux x86_64 | Xeon 8573C (10) | `obj-iter` 99.9–100.3% | 3 to 6 | 1 on two |
| Linux x86_64 | Xeon 6975P-C (2) | `obj-iter` 100.3% | 3 | 0 |
| Linux x86_64 | Xeon 8370C (2) | `obj-iter` 100.0–100.1% | 1 to 3 | 1 to 2 on each |
| Windows arm64 | Cobalt 100, Neoverse-N2 (8) | `obj-iter` 99.2–100.2% on six, `build` 99.8–100.3% on two | 1 to 3 | 0 |
| Windows arm64 | Cobalt 200, Neoverse-V3 (6) | `obj-iter` 100.0–100.5% | 0 to 1 | 0 |
| Windows x86_64 | EPYC 7763, Zen 3 (4) | `obj-iter` 99.9–100.1% | 1 to 3 | 0 |
| Windows x86_64 | EPYC 9V45, Zen 5 (1) | `obj-iter` 100.7% | 1 | 0 |
| Windows x86_64 | EPYC 9V74, Zen 4 (2) | `write-float` 100.1–100.2% | 3 to 5 | 0 |
| Windows x86_64 | Xeon 8573C (9) | `obj-iter` 99.9–100.9% | 0 to 3 | 0 |
| Windows x86_64 | Xeon 6973P-C (1) | `obj-iter` 100.2% | 4 | 0 |
| Windows x86_64 | Xeon 8370C (1) | `obj-iter` 100.1% | 0 | 0 |
| macOS arm64 | Apple M1 (4) | `obj-iter` 99.8–104.2% on three, `write-float` 106.9% on one | 0 to 3 | 0 |
| macOS x86_64 | i7-8700B (5) | `obj-iter` 100.0–103.0% | 5 to 9 | 1 on each |

**Rows under 100% in every build on some machine at the head.** Six rows, on eleven
machines of the eighty-five. Each was given more builds of the same sources on machines of its
kind, and each reads 100% or more in one of them; `rowsum.py` over those runs is in the
files named.

- **`write-float canada.json`** on two Xeon 8370C of two under Linux: 97.7% and 98.3%
  in the default build and 99.4% at best in the three others. The row does not answer
  to where the float writer starts and does answer to where one block of it starts
  (`write-float-placement-c5bf57c-linux-x86_64-xeon-8370c.txt`, five machines): with
  `writeF32Raw` and `writeRootMinify` moved as a whole it reads 97.9–99.4% in
  twenty-three rounds of twenty-four; with the sixth basic block of `writeF32Raw`
  started on a 16-byte boundary, which is four bytes of padding, it reads 100.3–100.8%
  in six rounds of six on two machines and every round of the three other rows of the
  group reads 100.1% or more; with the fifth, five bytes, 100.2% or more in six of
  six; with the twelfth or the thirteenth, 94.6–96.1% in eleven rounds of twelve; and
  the blocks after the sixteenth and every block of `writeRootMinify` change nothing.
  So the instructions run above yyjson's speed on that processor and the default build
  has them four bytes from where they do. Which instruction of the block it is was
  looked for and not found: no single instruction's position against a 16-byte
  boundary, and no pair's, accounts for the twenty-seven layouts measured.
- **`build array append 1M uint`** on one Xeon 8370C of two under Linux: 99.7% in the
  default build and 98.7% at best in the others. On the two machines of a later run it
  reads 104.5–106.3% in six rounds of six with `-align-all-blocks=5` and 87.2–91.3% with
  `-align-all-functions=7` (`build-follow-ups-2466e86.txt`).
- **`build prepend+remove_first 200k`** on two Xeon 8573C of ten under Linux: 97.9%
  and 99.1% in the default build, 99.7% and 99.9% at best in the others. On the five
  machines of a later run it reads 95.4–99.7% in the default build, 99.7–100.3% with
  `-align-all-nofallthru-blocks=6`, 99.3–100.3% with `-align-all-blocks=5` and a median
  of 100.7% with `-align-all-blocks=4`, with eleven rounds of fifteen at 100% or more
  and at least one on each machine (the same file). `array append 1M uint`, at a median
  of 98.6% in the default build there, reads 101.9–103.6% in fifteen rounds of fifteen
  with `-align-all-blocks=5`.
- **`build object add 200k strn/uint`** on one EPYC 9V45 of two under Linux: 99.7% in
  the default build and 99.8% at best in the others. On the two machines of a later run
  it reads 99.0–101.1% in six builds and 111.0–111.8% in twelve rounds of twelve with
  `-align-all-blocks=4` and `=5` (the same file).
- **`obj-iter mut_obj_iter 8 keys`** on one Neoverse-N2 of seven: 99.1% in the default
  build and 99.9% at best in the others. On the five of a later run it reads 95.0–99.0% in
  the default build and 99.6–103.2% with `-align-all-nofallthru-blocks=4` (twelve
  rounds of fifteen at 100% or more, at least one on each machine), and `mut_obj_iter
  64 keys` reads 99.5–99.8% in the default build and 100.0–100.1% in fifteen rounds of
  fifteen in each of four others (`obj-iter-builds-9d133ea-linux-aarch64.txt`). Over
  the fourteen Neoverse-N2 of the two full runs the second row is 98.6–100.0% in the
  default build and 100.0–100.1% in all twenty-eight rounds of each of the three other
  builds: the default build, which starts functions on 4-byte boundaries, loses 0.3%
  and 3% to where this loop starts.
- **`read-pretty numbers.json`** on five Intel Macs of five: 96.0–96.3% in the default
  build and 98.8% at best in the others, where the run at 2466e86 read 107.9–108.1%
  with `-align-all-nofallthru-blocks=5` on its five; no commit between changes the
  reader. Its control reads 96.4–97.0% in the default build: yyjson's own second copy
  is as far behind yyjson there as TJSON is. Three machines were given eight builds of the head's sources
  (`read-pretty-numbers-builds-9d133ea-macos-x86_64-i7-8700b.txt`): the row reads
  101.7–102.1% in nine rounds of nine with `-align-all-nofallthru-blocks=6`,
  103.8–104.3% in nine of nine with `-align-all-blocks=4` and 101.9–102.0% in eight of
  nine with `-align-all-nofallthru-blocks=4`, and the control reads 95.1–97.4% in four
  builds of the eight and 101.1–107.4% in every round of three. This is the jump
  erratum of section 10, as it was at d237e14.

**What the head does not have.** No source is tuned to a placement. Where padding one
block lifts a row, padding its neighbours lowers the same row by more (the float writer
above), and where two forms of one piece of code were set against each other one form's
lead on a row became the other's with a different alignment of the same sources (the
nil checks under Linux on x86-64, `nil-check-forms-9e6e9fa-linux-x86_64.txt`, section 6).

**What is not known at the head.** The mechanism inside the processor in each of the
placement cases: which instruction of the float writer's fifth and sixth blocks the
Xeon 8370C answers to, why two copies of one `build` loop differ on the EPYC 7763 and the two
Xeons, and why the `mut_obj_iter` loop answers to its start on the Neoverse-N2. The
runners have no counters (section 7).

**The run at d237e14** (`bench-d237e14-*.txt`, one file per kind of machine, and
`bench-d237e14-under-100.txt`, which is `evidence.py -v` over all the logs): four builds
of the same sources and two rounds of every group and control on ninety-seven machines of
eighteen kinds. Forty-one are from one run on every runner label (48105069600; seven of
its macOS jobs were cancelled unfinished to free those runners for the experiment
below); twenty-two under Linux from a run gated on the EPYC 7763 and the EPYC 9V45
(48105101245); thirteen under Linux from two runs gated on the Xeon 8573C and the Xeon
8370C (48105137152, 48122643414); fourteen under Windows from two runs gated on the Xeon
6973P-C, the Xeon 8573C and the Xeon 8370C (48105171209, 48144609960); seven Neoverse-V3
(48105204440). A run gated on the Cobalt 200 drew none. The runs after the first six
were dispatched at 00e1de4, which adds results and notes to d237e14 and no source. Under
Windows arm64 a machine has three builds, not four: the compiler stops on
`-align-all-nofallthru-blocks=5` there ("Failed to evaluate function length in SEH unwind
info"), as it has in every run with that build, and GitHub shows those jobs as failed
after their three builds have run.

| System | CPU (machines) | lowest group, default build | rows under 100% in the default build | of those under 100% in every build |
| --- | --- | --- | --- | --- |
| Linux x86_64 | EPYC 7763, Zen 3 (10) | `build` 98.8–100.0% | 8 to 11 | 1 on six |
| Linux x86_64 | EPYC 9V74, Zen 4 (1) | `obj-iter` 100.1% | 3 | 0 |
| Linux x86_64 | EPYC 9V45, Zen 5 (14) | `obj-iter` 99.6–100.7% on twelve, `build` 101.9–102.0% | 2 to 5 | 0 |
| Linux x86_64 | Xeon 6975P-C (5) | `obj-iter` 99.9–100.1% | 4 to 8 | 1 on one |
| Linux x86_64 | Xeon 8573C (8) | `obj-iter` 99.8–99.9% on seven, `build` 95.8% | 5 to 9 | 1 on seven |
| Linux x86_64 | Xeon 8370C (5) | `obj-iter` 99.9–100.1% | 2 to 5 | 1 to 2 on each |
| Linux arm64 | Neoverse-N2 (5) | `obj-iter` 99.2–101.1% | 2 to 3 | 0 |
| Linux arm64 | Neoverse-V3 (10) | `obj-iter` 99.9–100.4% on eight, `build` 100.0–100.1% | 0 to 2 | 0 |
| macOS arm64 | Apple M1 (4) | `obj-iter` 100.3–105.6% on three, `write-float` 107.6% | 0 to 1 | 0 |
| macOS x86_64 | i7-8700B (5) | `obj-iter` 100.1–101.0% | 2 to 3 | 1 on each |
| Windows x86_64 | EPYC 7763, Zen 3 (3) | `obj-iter` 102.9–103.6% | 0 to 1 | 0 |
| Windows x86_64 | EPYC 9V74, Zen 4 (2) | `obj-iter` 99.9%, `write-float` 105.7% | 2 | 0 |
| Windows x86_64 | EPYC 9V45, Zen 5 (1) | `write-float` 101.6% | 1 | 0 |
| Windows x86_64 | Xeon 8573C (11) | `obj-iter` 99.8–100.2% | 1 to 3 | 1 on one |
| Windows x86_64 | Xeon 8370C (4) | `obj-iter` 100.2–100.4% | 4 to 6 | 0 |
| Windows x86_64 | Xeon 6973P-C (1) | `obj-iter` 100.4% | 2 | 1 |
| Windows arm64 | Cobalt 100, Neoverse-N2 (6) | `obj-iter` 99.3–101.7% on four, `build` 100.0–100.1% | 0 to 2 | 0 |
| Windows arm64 | Cobalt 200, Neoverse-V3 (2) | `obj-iter` 99.8–100.3% | 2 to 4 | 0 |

The one group mean under 98.8% is `build` on one Xeon 8573C under Linux, where `object
add 200k strn/uint` reads 71.9–144.6% from one round to the next on the eight machines
and its control 69.3–123.4%.

**What the commits since 47f332c did to the rows they were for.** Three rows or sets of
rows were under 100% in every build somewhere at 47f332c or in a run since, and each had
a cause in the source.

The five rows of `gsoc-2018.json` that write (`write-minify`, `write-pretty`,
`write-escape`, `mut-write-minify`, `mut-write-pretty`), lowest and highest round of any
build on any machine, with the rounds at 100% or more, before and after the second set of
writers (5586d0d):

| System | CPU | at 47f332c | at d237e14 |
| --- | --- | --- | --- |
| Linux x86_64 | EPYC 7763 | 99.8–115.0% (39 of 40) | 120.2–150.5% (400 of 400) |
| Linux x86_64 | EPYC 9V74 | 94.8–115.8% (156 of 160) | 125.4–146.9% (40 of 40) |
| Linux x86_64 | EPYC 9V45 | 91.1–124.2% (152 of 160) | 115.5–143.2% (560 of 560) |
| Linux x86_64 | Xeon 6975P-C | 100.6–115.4% (440 of 440) | 143.1–166.6% (200 of 200) |
| Linux x86_64 | Xeon 8573C | 102.2–115.9% (360 of 360) | 135.0–162.8% (320 of 320) |
| Linux x86_64 | Xeon 8370C | 102.8–122.0% (160 of 160) | 120.6–157.3% (200 of 200) |
| Linux arm64 | Neoverse-N2 | 100.5–108.1% (280 of 280) | 123.8–135.6% (200 of 200) |
| Linux arm64 | Neoverse-V3 | 97.0–106.2% (288 of 320) | 135.3–156.6% (400 of 400) |
| macOS arm64 | Apple M1 | 100.8–105.1% (40 of 40) | 121.7–141.4% (160 of 160) |
| macOS x86_64 | i7-8700B | 94.2–143.6% (77 of 80) | 101.6–150.8% (200 of 200) |
| Windows x86_64 | EPYC 7763 | not drawn | 107.2–119.3% (120 of 120) |
| Windows x86_64 | EPYC 9V74 | 100.1–111.7% (240 of 240) | 108.2–120.4% (80 of 80) |
| Windows x86_64 | EPYC 9V45 | not drawn | 102.8–110.4% (40 of 40) |
| Windows x86_64 | Xeon 8573C | 96.0–104.1% (461 of 600) | 107.4–115.1% (440 of 440) |
| Windows x86_64 | Xeon 8370C | 99.7–106.9% (198 of 200) | 105.3–113.7% (160 of 160) |
| Windows x86_64 | Xeon 6973P-C | 98.4–104.1% (97 of 120) | 105.3–111.3% (40 of 40) |
| Windows arm64 | Cobalt 100 | 91.5–122.8% (51 of 60) | 81.0–142.7% (178 of 180) |
| Windows arm64 | Cobalt 200 | 77.8–122.3% (129 of 150) | 100.7–142.5% (60 of 60) |

`write-escape gsoc-2018.json` on the Xeon 8573C under Windows, the one row of the library
that was under 100% in every build on a machine at 47f332c, reads 108.4–114.1% in
eighty-eight rounds of eighty-eight on eleven machines. The two rounds under 100% in
the table are single rounds on the Cobalt 100 (81.0% and 95.9%).

`build array append 1M uint` under Windows x86_64, which was half a point behind on three
kinds at 47f332c and under 100% in every build on five machines of twenty-nine. The
listing that was missing then was obtained (`build-append-windows-loops.txt`): the Swift
closure took one more taken jump for each value, because the likelihood hint on the
checks for nil did not reach the branch (section 6, 46b32d1). With the hints the two
loops are thirty-five instructions each with one taken jump, and at the head the row
reads a median of 99.7–100.8% on the six kinds, against 99.5–100.2% for its control, with
96 of 176 rounds at 100% or more and a round at 100% or more in some build on each of
the twenty-two machines. The row is not mostly the loop under Windows: timed apart, the
million appends take 5.85 ns a value on fresh memory and 2.38 ns on blocks that were
handed back and given out again (`phases-2de5e1e.txt`, the EPYC 7763; the other kinds
are in the file), on both sides.

The same hints were a loss under Linux x86_64, which the run at 5586d0d showed on every
EPYC 9V45, EPYC 7763 and Xeon 8370C drawn (section 6), and since 5c0a1d1 that platform
compiles the earlier form. The three rows of `build` that the loops of the mutable API
decide, median of all rounds of all builds with the rounds at 100% or more, at 5586d0d
(the hinted form everywhere) and at the head (the earlier form under Linux x86_64):

| CPU under Linux | `array append 1M uint` | `object add 200k strn/uint` | `prepend+remove_first 200k` |
| --- | --- | --- | --- |
| EPYC 9V45 (15, then 14) | 97.3% (0 of 120) → 100.7% (81 of 112) | 96.7% (0 of 120) → 100.0% (85 of 112) | 100.9% (118 of 120) → 100.9% (107 of 112) |
| EPYC 7763 (14, then 10) | 94.8% (12 of 112) → 99.9% (39 of 80) | 100.1% (73 of 112) → 96.4% (13 of 80) | 94.0% (0 of 112) → 99.1% (12 of 80) |
| Xeon 8370C (1, then 5) | 97.3% (1 of 8) → 101.8% (27 of 40) | 81.3% (0 of 8) → 100.2% (23 of 40) | 99.0% (1 of 8) → 91.0% (2 of 40) |
| Xeon 8573C (4, then 8) | 99.4% (14 of 32) → 99.9% (30 of 64) | 100.2% (19 of 32) → 99.8% (30 of 64) | 99.9% (13 of 32) → 100.1% (45 of 64) |
| Xeon 6975P-C (4, then 5) | 100.1% (25 of 32) → 100.1% (36 of 40) | 100.5% (26 of 32) → 100.5% (34 of 40) | 99.9% (10 of 32) → 99.9% (10 of 40) |

Neither form is the best on every row of every kind: the earlier form gives back
`object add` on the EPYC 7763 in the default build (91.5–92.2% on all ten machines, and
99.8–102.6% in the best other build) and `prepend+remove_first` on the Xeon 8370C in
three builds of four, which is where both stood at 47f332c, and takes the two rows of the
EPYC 9V45 and `object add` on the Xeon 8370C from every round under 100% to the level of
yyjson. Why the order of blocks that matches yyjson's is the slower one on these
processors under Linux is not known (section 7).

`write-float numbers.json` on the EPYC 9V45 under Linux read 99.2–99.8% in every build
on twenty-five machines at 5586d0d and 5c0a1d1 and did not move with the place of the
code; the function executed one instruction more for each number than yyjson's, two of
them for nothing (section 6, d237e14). At the head it reads 100.4–101.8% in a hundred
and twelve rounds of a hundred and twelve on fourteen machines.

**Rows under 100% in every build on some machine at d237e14.** Six rows, on twenty-six
machines of the ninety-seven. Three are rows of the library, and each was then given
more builds of the head's sources on machines of its kind, one of which reads it above
100% in every round; three are rows of the benchmark's own loops (section 5, the control
groups).

- **`read-pretty numbers.json`** on five Intel Macs of five: 98.4–99.5% in the default
  build, 97.2–98.1% with the functions aligned to 32 and to 64 bytes and 98.8–99.2% with
  `-align-all-nofallthru-blocks=5`. The row read 101.8–102.9% in the default build at
  5586d0d in sixteen rounds of sixteen on eight machines, and no commit since changes the
  reader. Three machines were given seven builds of the head's sources
  (`read-pretty-numbers-builds-d237e14-macos-x86_64-i7-8700b.txt`, run 48134808012): the
  row reads 107.4–107.8% in six rounds of six with `-align-all-nofallthru-blocks=4` and
  101.5–101.8% with `=6`, and yyjson's second copy reads 96.5–103.2% of yyjson over the
  same seven builds. So the reader's instructions run above yyjson's speed on that
  processor, and the four builds of the head run happen to place them where they do not.
- **`write-float canada.json`** on four Xeon 8370C of five under Linux: 98.1–99.8% in
  thirty-nine rounds of forty, where the run at 47f332c read 99.9–101.1% in twenty-three
  rounds of twenty-four of three builds of four on four machines. d237e14 is the commit between, and it took two instructions
  out of the path of every number of this document as well (185.9 for 187.9 a call, with
  yyjson's at 186.9; `tools/instrhist.py` on a directory that holds only `canada.json`),
  so the function does less than it did and less than yyjson's and the row fell by a
  point on this one processor. Three machines were given nine builds
  (`write-float-builds-d237e14-linux-x86_64-xeon-8370c.txt`, run 48147446873): the row
  reads 100.7–100.9% in nine rounds of nine with `-align-all-blocks=5` and 100.6–100.9%
  in eight of nine with `=4`. Those two builds take `numbers.json` and `mesh.json` of the
  same group to 96.6–99.7%, and no build of the nine has all four rows at 100% in every
  round; the group's rows trade places with the builds on the Ice Lake, and its mean in
  the default build is 99.7–102.3% in the ten rounds of the five machines of the head
  run. The other seventeen kinds read the row at a median of 101.7–109.4%.
- **`incr-whole citm_catalog.json`** on the one Xeon 6973P-C under Windows: 95.7–99.9% in
  its eight rounds. Two machines of the kind were given five builds
  (`incr-builds-d237e14-windows-x86_64-xeon-6973p.txt`, run 48159965745): the row reads
  94.6–99.8% in the default build and 102.2–104.5% in six rounds of six with
  `-align-all-blocks=4`, and `incr-64k citm_catalog.json` beside it 102.1–104.7%. With
  `-align-all-blocks=5` the same instructions read 91.2–92.9%, so on that processor the
  row moves by thirteen points with the place of the reader's blocks. It did the same at
  5586d0d (`incr-variants-5586d0d-windows-x86_64-xeon-6973p.txt`), and on the Intel
  machines under Linux since 9acce1e (the end of the run at 47f332c below).
- **`obj-iter mut_obj_iter 8 keys`** on seven Xeon 8573C of eight under Linux (99.2–99.5%
  in the best build, the control at 100.0–100.5%) and on one of eleven under Windows
  (99.8%, the control at 100.0%; the other ten reach 100.0–100.5% in a build). The
  account is the one of the full run at 86279de below: the two loops are the same seven
  instructions with the same registers, each runs at C's time as a function of its own,
  and copies of the C loop differ from each other by as much on that processor.
- **`build prepend+remove_first 200k`** on four Xeon 8370C of five, four EPYC 7763 of ten
  and one Xeon 6975P-C of five, all under Linux. The closures are the same instructions
  in a different order of blocks and execute 58,801,008 (Swift) and 58,801,678 (C). On
  the Xeon 8370C the row reads 89.5–91.8% in three builds, but for one round, and
  97.8–100.3% in the fourth; that one round is 100.3% in the default build on a machine
  whose other round there is 90.8%. Its control, yyjson's loop against the copy of
  yyjson's loop, reads 93.8–98.7%, 100.3–108.0%, 100.7–107.9% and 90.4–94.7% in the same
  four builds, so on that processor the C loop is 5 to 9% faster or slower than itself
  by where a build puts it, which is the size of the row's gap. On the EPYC 7763 the row reads 97.9–100.6% over eighty
  rounds, 99.6–99.8% in the best build on the four machines and 100.0–100.6% on the six
  others, and the control reads 104.5–106.0% in the default build. On the Xeon 6975P-C
  the one machine reads 99.9% in the default and in its best build with the control at
  99.9%, and the four others 100.0–100.1%.
- **`build object add 200k strn/uint`** on two EPYC 7763 of ten under Linux: 91.5–92.2%
  in the default build on all ten, 99.8% and 99.9% in the best other build on the two
  and 100.0–102.6% on the eight. The Swift closure executes fewer instructions than the C
  one (72,001,512 for 72,602,289), and where it starts decides the row: the account,
  with the closure moved and nothing else, is under the full run at 86279de below
  (`build-phase-*.txt`).

No row is under 100% in every build on any machine of the other eleven kinds: the EPYC
9V74 and the EPYC 9V45 under Linux, the two Neoverse under Linux, the Apple M1, and
under Windows the three EPYC, the Xeon 8370C and the two Cobalt.

**What was not known at d237e14.** Why the float writer's rows trade places with the
builds on the Ice Lake and nowhere else, and what a build that suits all four would
have in common; why the block order of yyjson's own loops is the slower one for TJSON's
closures under Linux x86_64; and what distinguishes a fast copy of the `mut_obj_iter`
loop from a slow one on the Xeon 8573C. Each is in section 7.

**The run at 47f332c** (`bench-47f332c-*.txt`, one file per kind of machine, and
`bench-47f332c-under-100.txt`, which is `evidence.py -v` over all the logs): the same four
builds and two rounds on eighty-seven machines of sixteen kinds, all at 47f332c. Forty-eight
are from one run on every runner label; twenty-one under Windows from a run of a hundred
and twenty `windows-2025` jobs gated on the Xeon 6973P-C, the Xeon 8573C and the Xeon
8370C (three, thirteen and five); nine under Linux from a run of a hundred jobs gated on
the last two; seven Neoverse-V3 and two Cobalt 200 from runs of twenty-four jobs gated on
those names. No EPYC 7763 and no EPYC 9V45 was drawn under Windows. The commits after
47f332c leave the sources as they are: two of them try a loop behind a flag and take it
out again (section 6), and the rest are results and this file.

| System | CPU (machines) | lowest group, default build | rows under 100% in the default build | of those under 100% in every build |
| --- | --- | --- | --- | --- |
| Linux x86_64 | EPYC 7763, Zen 3 (1) | `build` 99.4% | 6 | 1 |
| Linux x86_64 | EPYC 9V74, Zen 4 (4) | `obj-iter` 99.9–100.7% | 4 to 7 | 0 |
| Linux x86_64 | EPYC 9V45, Zen 5 (4) | `obj-iter` 99.7–100.2% | 4 to 7 | 0 |
| Linux x86_64 | Xeon 6975P-C (11) | `obj-iter` 99.9–100.2% | 2 to 5 | 0 |
| Linux x86_64 | Xeon 8573C (9) | `obj-iter` 99.6–100.0% on eight, `build` 98.7% | 4 to 6 | 1 on each |
| Linux x86_64 | Xeon 8370C (4) | `obj-iter` 99.9–100.2% | 1 to 2 | 1 on two, 0 on two |
| Linux arm64 | Neoverse-N2 (7) | `obj-iter` 99.6–100.8%, `build` 100.7–101.1% | 0 to 3 | 0 |
| Linux arm64 | Neoverse-V3 (8) | `obj-iter` 99.9–100.1% | 1 to 2 | 0 |
| macOS arm64 | Apple M1 (1) | `obj-iter` 104.0% | 0 | 0 |
| macOS x86_64 | i7-8700B (2) | `obj-iter` 100.6%, 100.6% | 3, 1 | 0 |
| Windows x86_64 | EPYC 9V74, Zen 4 (6) | `obj-iter` 100.1–100.6% on five, `write-float` 104.7% | 1 to 2 | 1 on two, 0 on four |
| Windows x86_64 | Xeon 8573C (15) | `obj-iter` 99.8–101.2% | 4 to 7 | 1 on five, 0 on ten |
| Windows x86_64 | Xeon 8370C (5) | `obj-iter` 99.9–100.2% | 0 to 3 | 0 |
| Windows x86_64 | Xeon 6973P-C (3) | `obj-iter` 99.8–100.3% | 3 to 4 | 0 |
| Windows arm64 | Cobalt 100, Neoverse-N2 (2) | `obj-iter` 100.0%, `build` 100.6% | 2, 0 | 0 |
| Windows arm64 | Cobalt 200, Neoverse-V3 (5) | `build` 99.6–99.8% on two, `obj-iter` 100.0–100.2% | 0 to 2 | 0 |

What the second incremental reader did to `incr-whole` and `incr-64k gsoc-2018.json`,
lowest and highest round of any build on any machine, with the number of rounds at 100% or
more. The column before is the run at 9acce1e below:

| System | CPU | at 9acce1e | at 47f332c |
| --- | --- | --- | --- |
| Linux x86_64 | EPYC 7763 | 99.6–104.9% (100 of 112) | 132.7–140.6% (16 of 16) |
| Linux x86_64 | EPYC 9V74 | 99.2–106.0% (47 of 64) | 140.4–148.4% (64 of 64) |
| Linux x86_64 | EPYC 9V45 | 90.9–107.8% (29 of 48) | 124.1–136.9% (64 of 64) |
| Linux x86_64 | Xeon 6975P-C | 100.6–101.9% (144 of 144) | 140.1–147.0% (176 of 176) |
| Linux x86_64 | Xeon 8573C | 97.2–102.2% (68 of 80) | 140.0–145.9% (144 of 144) |
| Linux x86_64 | Xeon 8370C | 100.2–103.1% (64 of 64) | 138.2–145.0% (64 of 64) |
| Linux arm64 | Neoverse-N2 | 103.5–105.3% (128 of 128) | 139.2–142.7% (112 of 112) |
| Linux arm64 | Neoverse-V3 | not drawn | 143.8–153.2% (128 of 128) |
| macOS arm64 | Apple M1 | 100.5–102.7% (16 of 16) | 141.5–145.2% (16 of 16) |
| macOS x86_64 | i7-8700B | 99.4–107.2% (31 of 32) | 117.6–130.7% (32 of 32) |
| Windows x86_64 | EPYC 9V74 | 100.5–106.8% (32 of 32) | 111.5–128.9% (96 of 96) |
| Windows x86_64 | Xeon 8573C | 98.9–104.5% (93 of 96) | 118.6–125.3% (240 of 240) |
| Windows x86_64 | Xeon 8370C | 99.9–102.5% (47 of 48) | 114.6–122.9% (80 of 80) |
| Windows x86_64 | Xeon 6973P-C | 85.5–98.8% (0 of 32) | 113.7–120.8% (48 of 48) |
| Windows arm64 | Cobalt 100 | 102.1–106.4% (60 of 60) | 134.1–136.9% (24 of 24) |
| Windows arm64 | Cobalt 200 | not drawn | 138.8–144.5% (60 of 60) |

So the two rows that were under 100% in every build on both Xeon 6973P-C under Windows
are at 113.7% or more in every round on the three drawn here, and with the four rows that
read a whole document (122.2–139.9% there, 102.2–177.5% over the 2,728 rounds of all
eighty-seven machines) no row of `gsoc-2018.json` that reads is under 100% in any round of
any build on any machine. The other twenty-two rows of the two incremental groups are where they
were: in the median of the default build none fell by more than 2.0 points on any of the
fourteen kinds that both runs drew and none rose by more than 3.9, and the median over
the rows is within 0.3 on every kind. Of the other forty-four reading rows none fell by
more than 2.2 points on nine of the fourteen. On the other five, single rows are 4 to 11
points lower and others 4 to 17 higher than in the run before: `marine_ik.json` on the
three EPYC under Linux (down on two, up on the third), `mesh.json` on the Cobalt 100,
`numbers.json` and `instruments.json` on the EPYC 9V74 under Windows, and half the rows
of the two Intel Macs in both directions. Those are rows that read at one of two levels
from machine to machine and from round to round in both runs. Three reading rows have a
median under 100% in the default build, as they had at 9acce1e: `read` and
`read-in-place random.json` on the EPYC 9V45 under Linux (98.4% and 99.0%; 99.5% and
99.9% before) and `read-pretty mesh.json` on the Intel Macs (99.8%; 98.7% before); each
reaches 100% in another build on every machine.

**What moved in the default build without a change to its instructions.** Everything
after the incremental reader starts 26,896 bytes later than at 9acce1e (under Linux
x86_64 `writeRootMinify` went from 48 bytes past a 64-byte boundary to 0), and rows far
above 100% moved with it in both directions in the default build and stayed where they
were in the builds that align every function. On the eleven Xeon 6975P-C `write-minify
apache_builds.json` reads 115.7–119.2% in the default build where it read 142.8–146.0%,
with TJSON at 5.6 GB/s for 6.7 and yyjson at 4.7 for 4.6, and 147.7–155.7% for
149.8–156.6% with `-align-all-functions=6`; on the same machines `mut-imut-copy apache_builds.json`
went from 162.8% to 182.6% and `merge-patch instruments.json` from 140.4% to 158.8%. The
functions are the same instructions (section 6: 1,356 of 1,358). No row went under 100%
in every build through it.

**Rows under 100% in every build on some machine in that run.** One is a row of the
library and had a cause (the second writers of 5586d0d have since taken it to 104% or
more there); four are rows of the benchmark's own loops (section 5, the control groups),
and three of the four have their account in the full run at 86279de below.

- **`write-escape gsoc-2018.json`** on two of the fifteen Xeon 8573C under Windows: 99.7%
  and 97.9% at most in their eight rounds. Over all fifteen the row reads 96.0–101.4%
  with a median of 99.2% and 24 of 120 rounds at 100% or more, and its control, yyjson
  against its second copy, 98.0–101.8% with a median of 99.9% and 58 of 120; on the three
  Xeon 6973P-C 98.4–102.7% (11 of 24). Under Linux the same processor reads the row at
  102.2–106.4% in all seventy-two rounds of nine machines, and under Windows the EPYC 9V74
  reads it at 102.6–111.7% and the Xeon 8370C at 99.7–102.5% (38 of 40). At 622a504 one
  of six Xeon 8573C under Windows had it at 99.7% at most; no commit since 86279de changes a
  line of the writers.
  The cause is the register the string is read through. Under Windows the Swift code is
  compiled without a frame pointer, and three of the four minifying writers keep the
  pointer into the string in `rbp`: `Writer.o` of a `windows-2025` build has the eight
  writers in the order of the source, and the first, third and fifth, by that order
  `writeRootMinify`, `mutWriteRootMinify` and `writeRootMinifyEscaping`, test the sixteen
  bytes as `movzx eax, byte ptr [rbp + k]`, where the four indented writers and the
  seventh use `r13` or `r14` (`write-escape-windows-loops.txt` has the loop beside
  yyjson's, which reads through `rsi + rdx` and stores through `rbp`). Loads through `rbp`
  are slower on these two processors, the Emerald Rapids Xeon 8573C and the Granite
  Rapids Xeon 6973P-C, and on no other kind here (the full run at 86279de, the Xeon
  6973P-C, where it was yyjson that kept its pointer there; section 10). The measurement:
  eight machines, six Xeon 8573C and two Xeon 6973P-C, each with the default build, the
  build aligned to 64 and the same two builds with `-Xcc -fno-omit-frame-pointer` passed
  to the Swift compiler, which keeps `rbp` as the frame pointer of every Swift function
  and leaves yyjson as it is (`frame-pointer-*.txt`, the write groups, two rounds each,
  at 59b17e0, which without its flag is 47f332c):

  | row of `gsoc-2018.json` | pointer under Windows | Xeon 8573C, as built | with the frame pointer | Xeon 6973P-C, as built | with the frame pointer |
  | --- | --- | --- | --- | --- | --- |
  | `write-escape` | `rbp` | 96.4–103.7%, median 99.3% (6 of 24) | 99.2–104.3%, median 100.6% (22 of 24) | 98.9–103.5%, median 99.9% (3 of 8) | 100.5–102.9%, median 101.7% (8 of 8) |
  | `write-minify` | `rbp` | 99.9–102.9%, median 101.2% (23 of 24) | 99.0–104.8%, median 101.8% (22 of 24) | 99.2–100.6%, median 100.2% (6 of 8) | 100.6–102.6%, median 101.4% (8 of 8) |
  | `mut-write-minify` | `rbp` | 99.0–102.3%, median 100.8% (17 of 24) | 98.1–104.4%, median 101.5% (21 of 24) | 99.4–101.4%, median 100.5% (7 of 8) | 98.7–102.1%, median 101.1% (6 of 8) |
  | `write-pretty` | `r13` | 100.6–105.3%, median 102.8% (24 of 24) | 100.0–105.1%, median 102.8% (24 of 24) | 101.8–103.5%, median 102.4% (8 of 8) | 101.2–104.0%, median 102.5% (8 of 8) |

  The three machines that had `write-escape gsoc-2018.json` under 100% in all four rounds
  as built (99.2%, 99.5%, 99.7% at most) read it at 101.3%, 100.7% and 100.8% with the
  frame pointer, and the control beside it reads 13 of 24 rounds at 100% or more as built
  and 18 of 24 with it. The row that reads through `r13` did not move. No listing of the
  build with the frame pointer was taken; that `rbp` cannot hold the pointer there follows
  from the flag. It is not a remedy: over all datasets the same flag costs `write-float`
  0.8 and 1.5 points in the median on the two processors, `write-pretty` 1.3 and 2.4 and
  `mut-write-minify` 2.8 and 2.2 (`frame-pointer-summary.txt`), a library cannot set it
  for the program that uses it, and which register the compiler picks is not something
  the source decides (section 7). A shorter loop does not answer the row either (section
  6, the bottom-tested loop).
- **`build array append 1M uint`** on two of six EPYC 9V74 and three of fifteen Xeon
  8573C under Windows, 99.8% and 99.9% at most on those five. Over all rounds the row
  reads 95.7–101.4% on the EPYC 9V74 (median 99.5%, 9 of 48 at 100% or more, the control
  at a median of 100.0% and 24 of 48), 98.5–101.7% on the Xeon 8573C (99.6%, 41 of 120;
  the control 100.0%, 63 of 120), 97.7–102.1% on the Xeon 8370C (99.2%, 12 of 40; 100.1%,
  23 of 40) and 99.3–101.6% on the Xeon 6973P-C (100.2%, 17 of 24). It read the same at
  9acce1e (3 of 16, 15 of 48 and 6 of 24 on the first three). So under Windows x86_64 the
  Swift closure is about half a point behind the C closure on three kinds, and on five
  machines of twenty-nine no round of eight happened to reach 100%. The account this row
  has is the one of the Cobalt 200 below: under Linux x86_64 the two closures are the
  same instructions with the blocks in a different order. Whether that holds under
  Windows was not established: the closures are private, a COFF object carries no name
  for them, and three listings by name and by object (`dump benchBuild`, `object
  MutableBench`, `object ControlBench`) did not show the loop. (It was established
  afterwards, with the listing, and the half point is gone under Windows: section 6,
  46b32d1, and the head run above.)
- **`build object add 200k strn/uint`** on the one EPYC 7763 under Linux: 92.0% in the
  default build and 99.1% in the best other, the control at 102.6%.
- **`build prepend+remove_first 200k`** on two of the four Xeon 8370C under Linux: 98.3%
  and 99.9% in the best build with the control at 95.0% and 94.5%; the other two reach
  100.0% and 101.0%.
- **`obj-iter mut_obj_iter 8 keys`** on all nine Xeon 8573C under Linux: 99.1–99.5% in the
  best build, the control at 100.0–100.5%.

The rest of what the default build loses another build of the same sources gives back
on the same machine: `incr-whole` and `incr-64k citm_catalog.json` on the Intel machines
under Linux, for one (95.4–98.9% in the default build on the Xeon 6975P-C and the Xeon
8573C and 99.3–116.9% in the three others, with 100% or more in one of them on every
machine, as at 9acce1e); the file with the rows
under 100% lists each beside its best other build and its control.

**The run at 9acce1e** (`bench-9acce1e-*.txt`, one file per kind of machine, and
`bench-9acce1e-under-100.txt`), after the second pair of readers and before the second
incremental reader: the same four builds and two rounds on seventy-two machines of sixteen
kinds. Forty-eight are from one run on every runner label and one more Xeon 6973P-C from a
run of a hundred and twenty `windows-2025` jobs gated on that name, at 9acce1e; eight
under Linux are from a run of a hundred jobs gated on the Xeon 8573C and the Xeon 8370C
and fifteen under Windows from a run gated on those two and the EPYC 9V45, at 622a504,
which adds a switch to the benchmark and nothing to its default build (`tools/samecode.py`:
1,358 functions, none different). No Neoverse-V3 and no Cobalt 200 was drawn. Between
86279de and 9acce1e the first pair of readers, `readRootSingle` and the incremental reader
are the same instructions under Linux x86_64 (section 6).

| System | CPU (machines) | lowest group, default build | rows under 100% in the default build | of those under 100% in every build |
| --- | --- | --- | --- | --- |
| Linux x86_64 | EPYC 7763, Zen 3 (7) | `build` 99.1–99.8% on six, `obj-iter` 99.6% | 6 to 8 | 2 on one, 0 on six |
| Linux x86_64 | EPYC 9V74, Zen 4 (4) | `obj-iter` 100.2–100.6% | 5 to 8 | 0 |
| Linux x86_64 | EPYC 9V45, Zen 5 (3) | `obj-iter` 99.9–100.0% | 3, 4, 5 | 0 |
| Linux x86_64 | Xeon 6975P-C (9) | `obj-iter` 99.8–100.4% | 2 to 6 | 0 |
| Linux x86_64 | Xeon 8573C (5) | `obj-iter` 99.7–99.8% on four, `build` 97.6% | 4 to 7 | 1 on four, 0 on one |
| Linux x86_64 | Xeon 8370C (4) | `obj-iter` 100.0–100.1%, `build` 100.1% | 1 on each | 1 on three, 0 on one |
| Linux arm64 | Neoverse-N2 (8) | `obj-iter` 100.5–101.3%, `build` 100.7–101.3% | 0 to 2 | 0 |
| macOS arm64 | Apple M1 (1) | `obj-iter` 100.1% | 2 | 0 |
| macOS x86_64 | i7-8700B (2) | `obj-iter` 100.8%, 101.0% | 6, 6 | 0 |
| Windows x86_64 | EPYC 7763, Zen 3 (3) | `obj-iter` 100.0–101.9% | 3, 3, 5 | 0 |
| Windows x86_64 | EPYC 9V74, Zen 4 (2) | `write-float` 100.7%, 100.7% | 2, 2 | 0 |
| Windows x86_64 | EPYC 9V45, Zen 5 (8) | `obj-iter` 99.0–100.4% | 0 to 3 | 0 |
| Windows x86_64 | Xeon 8573C (6) | `obj-iter` 100.0–100.1% on five, `build` 102.7% | 3 to 7 | 1 on one, 0 on five |
| Windows x86_64 | Xeon 8370C (3) | `obj-iter` 100.0–100.2% | 1, 1, 0 | 0 |
| Windows x86_64 | Xeon 6973P-C (2) | `obj-iter` 100.1%, 100.3% | 7, 5 | 2, 2 |
| Windows arm64 | Cobalt 100, Neoverse-N2 (5) | `obj-iter` 100.4–100.5%, `build` 100.2–100.8% | 0 to 2 | 0 |

What the second pair did to the four rows of `gsoc-2018.json` that read a whole document
(`read`, `read-minified`, `read-pretty`, `read-in-place`), lowest and highest round of any
build on any machine, with the number of rounds at 100% or more:

| System | CPU | at 86279de | at 9acce1e |
| --- | --- | --- | --- |
| Linux x86_64 | EPYC 7763 | 101.7–109.1% (192 of 192) | 136.6–145.2% (224 of 224) |
| Linux x86_64 | EPYC 9V74 | 100.5–104.8% (64 of 64) | 137.2–147.6% (128 of 128) |
| Linux x86_64 | EPYC 9V45 | 87.6–111.2% (188 of 288) | 124.2–134.1% (96 of 96) |
| Linux x86_64 | Xeon 6975P-C | 100.2–103.0% (416 of 416) | 143.3–149.6% (288 of 288) |
| Linux x86_64 | Xeon 8573C | 98.2–103.1% (125 of 128) | 134.2–156.9% (160 of 160) |
| Linux x86_64 | Xeon 8370C | 103.0–105.0% (64 of 64) | 138.9–146.3% (128 of 128) |
| Linux arm64 | Neoverse-N2 | 104.0–108.0% (192 of 192) | 152.2–159.8% (256 of 256) |
| macOS arm64 | Apple M1 | 98.9–107.8% (31 of 32) | 149.5–155.0% (32 of 32) |
| macOS x86_64 | i7-8700B | 96.5–106.2% (61 of 64) | 111.7–127.2% (64 of 64) |
| Windows x86_64 | EPYC 7763 | 96.7–103.1% (63 of 96) | 115.4–138.5% (96 of 96) |
| Windows x86_64 | EPYC 9V74 | 98.7–103.4% (27 of 32) | 116.5–139.7% (64 of 64) |
| Windows x86_64 | EPYC 9V45 | 97.6–106.0% (55 of 64) | 113.1–133.1% (256 of 256) |
| Windows x86_64 | Xeon 8573C | 100.5–103.5% (32 of 32) | 120.3–145.5% (192 of 192) |
| Windows x86_64 | Xeon 8370C | 101.7–105.2% (32 of 32) | 122.1–141.0% (96 of 96) |
| Windows x86_64 | Xeon 6973P-C | 87.0–118.6% (69 of 224) | 120.2–139.7% (64 of 64) |
| Windows arm64 | Cobalt 100 | 102.8–108.2% (120 of 120) | 141.5–160.1% (120 of 120) |

So the four rows that were under 100% in every build on one or two of seven Xeon 6973P-C
are at 120.2% or more in every round there, and the control beside them, yyjson against
its second copy, still reads 90.6–107.0% with one round of forty-eight at 100% or more.
The other reading rows moved by two points or less in the median of the default build on
every kind, but for `read` and `read-in-place marine_ik.json` on the EPYC machines under
Linux, which read at one of two levels from round to round in both runs (104.4–124.9% on
the four EPYC 9V74 here, 105.5–125.0% on the two before).

Rows under 100% in every build on some machine in this run. Of the benchmark's own loops,
the ones of the run below: `build object add 200k strn/uint` on one of seven EPYC 7763
under Linux (99.7% in the best other build), `build prepend+remove_first 200k` on the same
machine (99.6%) and on three of four Xeon 8370C under Linux (98.5–99.7%, the control at
94.8–98.6%), and `obj-iter mut_obj_iter 8 keys` on four of five Xeon 8573C under Linux
(99.2–99.6%). Of the library, `incr-whole` and `incr-64k gsoc-2018.json` on both Xeon
6973P-C under Windows (85.5–98.8% over thirty-two rounds), which 47f332c is for, and
`write-escape gsoc-2018.json` on one of the six Xeon 8573C under Windows (99.7% at most in
its eight rounds; 96.0–101.3% over the forty-eight rounds of the six), whose account is
in "Latest numbers".

**The full run at 86279de** (`bench-86279de-*.txt`; `bench-86279de-under-100.txt` lists every
row that is under 100% in the default build on some machine, with the best other build and
the control beside it), the run before the second pair of readers of 9acce1e, and the run
in which each row that is still under 100% in every build somewhere got its account: the
SwiftPM build and three more builds of the same sources
(`-align-all-functions=5`, `=6` and `-align-all-nofallthru-blocks=5` through the `variants`
input; the last does not compile on Windows arm64), each with two rounds of one second per
case, 238 rows and their controls, on sixty-nine machines of eighteen kinds: forty-eight
from one run on every runner label, twelve more under Linux from a run gated on the names
of the EPYC 9V45, the Xeon 8573C and the Xeon 8370C, the seven Xeon 6973P-C from two
runs of a hundred and twenty `windows-2025` jobs each, gated on that name, and two Cobalt
200 from a run of twenty-four `windows-11-arm` jobs gated on theirs (at f8d9f9e, which adds
results and this file to 86279de). 86279de changes one function: between the SwiftPM
builds before and after it under Linux, `tools/samecode.py` finds 1,354 of the benchmark's
1,355 functions the same instructions and the indented reader, `readRootPretty`, 182
instructions longer.

| System | CPU (machines) | lowest group, default build | rows under 100% in the default build | of those under 100% in every build |
| --- | --- | --- | --- | --- |
| Linux x86_64 | EPYC 7763, Zen 3 (6) | `build` 98.7–99.6% | 6 to 8 | 1 on two, 0 on four |
| Linux x86_64 | EPYC 9V74, Zen 4 (2) | `obj-iter` 100.4%, 100.8% | 5, 8 | 0 |
| Linux x86_64 | EPYC 9V45, Zen 5 (9) | `obj-iter` 99.8–100.3% | 3 to 7 | 0 |
| Linux x86_64 | Xeon 6975P-C (13) | `obj-iter` 99.8–100.2% | 2 to 7 | 1 on two, 0 on eleven |
| Linux x86_64 | Xeon 8573C (4) | `obj-iter` 99.5–99.8% | 4, 5, 6, 5 | 1 on each |
| Linux x86_64 | Xeon 8370C (2) | `obj-iter` 100.0%, 100.1% | 1, 1 | 1, 1 |
| Linux arm64 | Neoverse-N2 (6) | `obj-iter` 100.5–100.9%, `build` 101.1–101.2% | 0 to 2 | 0 |
| Linux arm64 | Neoverse-V3 (2) | `obj-iter` 100.0%, 100.2% | 1, 1 | 0 |
| macOS arm64 | Apple M1 (1) | `incr-64k` 105.4% | 0 | 0 |
| macOS x86_64 | i7-8700B (2) | `obj-iter` 100.7%, 100.7% | 4, 3 | 0 |
| Windows x86_64 | EPYC 7763, Zen 3 (3) | `obj-iter` 100.0–100.4% | 5, 5, 5 | 0 |
| Windows x86_64 | EPYC 9V74, Zen 4 (1) | `obj-iter` 104.8% | 0 | 0 |
| Windows x86_64 | EPYC 9V45, Zen 5 (2) | `obj-iter` 100.0%, 100.9% | 4, 1 | 0 |
| Windows x86_64 | Xeon 8573C (1) | `obj-iter` 100.4% | 3 | 0 |
| Windows x86_64 | Xeon 8370C (1) | `obj-iter` 100.0% | 0 | 0 |
| Windows x86_64 | Xeon 6973P-C (7) | `obj-iter` 100.0–100.5% | 3 to 10 | 1 to 5 |
| Windows arm64 | Cobalt 100, Neoverse-N2 (5) | `build` 100.1–100.7%, `obj-iter` 100.2–100.7% | 0 to 2 | 1 on one, 0 on four |
| Windows arm64 | Cobalt 200, Neoverse-V3 (2) | `build` 99.0%, `obj-iter` 99.8% | 4, 3 | 1, 0 |

The lowest group of any machine is `build` on the EPYC 7763 under Linux, 98.7–99.6%, which
is the first row of the list below; after it comes `obj-iter` on the Xeon 8573C under Linux
at 99.5–99.8% and `build` on one Cobalt 200 at 99.0%, and every other group on every
machine is at 99.8% or more. Eleven of the eighteen kinds have no row under 100% in every build on any machine: the two EPYC 9V under
Linux, the Neoverse-N2 and the Neoverse-V3 under Linux, the two Macs, and the EPYC 7763,
EPYC 9V74, EPYC 9V45, Xeon 8573C and Xeon 8370C under Windows. On seventeen kinds no row of
the library is under 100% in every build on any machine. The eighteenth is the Xeon
6973P-C under Windows, where six rows of one document, `gsoc-2018.json`, are, and they have
their own account below. Four rows of the benchmark's own loops are under 100% in every
build somewhere (section 5, the control groups: yyjson's inline functions and TJSON's
inlinable ones, compiled into the benchmark): the three of this list, and `obj-iter
mut_obj_iter 8 keys`, which follows it.

- **`build object add 200k strn/uint`** on Zen 3 under Linux: 89.5–92.4% in both rounds of
  the default build on all six machines; another build of the same sources reads
  100.0–103.8% in a round on five of them and 99.8% on the sixth, whose control reads
  102.2%. That sixth machine is the one the table counts. The cause
  is where the Swift closure starts, and it was shown by moving the closure and nothing else. Both loops are bound by the same chain,
  two loads, adds and stores of the pool's cursor in every iteration, and the Swift closure
  executes 72,001,512 instructions where the C one executes 72,602,289. On five EPYC 7763,
  in one job each, the benchmark was assembled with that closure starting 0, 16, 32 and 48
  bytes after a 64-byte boundary (`benchphaseN`, section 9), three rounds each beside the
  plain build, whose closure starts on a boundary (`build-phase-*.txt`; measured before the
  reader's marks went in, and the closure is the same instructions since):

  | start of the Swift closure | Swift closure, ns per pair | yyjson, ns per pair | row |
  | --- | --- | --- | --- |
  | on a boundary (`plain`) | 3.44–3.46 | 3.13–3.17 | 90.7–92.1% |
  | on a boundary (`benchphase0`) | 3.44–3.46 | 2.99–3.19 | 86.7–92.3% |
  | 16 bytes after | 3.15–3.19 | 3.06–3.19 | 97.2–100.3% |
  | 32 bytes after | 2.97–3.31 | 3.03–3.18 | 96.1–102.4% |
  | 48 bytes after | 3.44–3.46 | 3.00–3.18 | 86.9–92.1% |

  (One round of one machine ran at half speed on both sides, 6.10 and 5.89 ns, and is left
  out.) The closure takes 3.44–3.46 ns in every round at 0 and at 48 and 3.15–3.19 ns in
  every round at 16, which is yyjson's time; the difference is one cycle of that processor
  per pair. At 16 the row reads 100.2% or more in a round on four of the five machines and
  99.4% on the fifth, at 32 it reads 101.4% or more in a round on all five. The control row,
  yyjson against its own copy, read 96.6–103.8% throughout. Under Linux in this run the
  EPYC 9V74, the EPYC 9V45, the Xeon 6975P-C and the Xeon 8370C read the row at 99.0–100.4%,
  99.3–100.9%, 95.8–105.0% and 99.1–102.0% over all rounds, with 100% or more in some build
  on every machine; on the four Xeon 8573C it moves between 70.5% and 127.0% from one round
  to the next, in every build, and its control between 79.6% and 134.5%.
- **`build prepend+remove_first 200k`**, on both Xeon 8370C under Linux, on one of six EPYC
  7763 under Linux and on two of thirteen Xeon 6975P-C. The two loops of removals are the
  same instructions, and the closures execute 58,801,008 (Swift) and 58,801,678 (C)
  instructions (callgrind, at 764386d; the commit since changes the indented reader and
  nothing these loops run). On the Xeon 8370C the row reads 89.8–91.4% in three builds and
  96.6–99.7% in the fourth, and its control, yyjson's loop against the copy of yyjson's
  loop, 93.4–94.7%, 105.8–106.9%, 105.3–107.2% and 90.8–94.7% in the same four builds on
  the same two machines: there the same C loop is 5 to 9% faster or slower than itself
  depending on where a build puts it, which is the size of the row's gap. On the EPYC 7763
  the row reads 98.6–100.2% over the forty-eight rounds, 100.0–100.2% in a round on five
  machines and 99.9% at most on the sixth, and the control 104.2–105.6%, 94.0–95.7%,
  94.7–95.8% and 99.7–100.5% in the four builds. On the Xeon 6975P-C the row reads
  99.3–100.2% over a hundred and four rounds and its control 99.8–100.4%; eleven machines
  have 100.0% or more in a round and two have 99.9%. On the Intel Macs the row reads
  96.3–97.5% in the default build and 103.8–104.6% in another.
- **`build array append 1M uint`** on one of the two Cobalt 200: 97.9–99.8% in the six
  rounds of its three builds, and its control, yyjson's loop against the copy of yyjson's
  loop, 97.1–97.7% in the default build and 100.1–101.5% in the other two on that machine.
  The other Cobalt 200 reads the row at 101.4% and 100.1% in the default build. The
  closures are the same instructions with the blocks in a different order (above, the
  control groups; 210,001,748 instructions in the C closure and 210,001,062 in the Swift
  one on x86-64), and on the five Cobalt 100 the row reads 98.5–100.9% over thirty rounds
  with the control at 93.3–101.3%.

**`obj-iter mut_obj_iter 8 keys` on the Xeon 8573C under Linux** reads 98.6–99.4% in all
thirty-two rounds of the four builds on the four machines of this run, and its control,
yyjson's loop against the copy of yyjson's loop, 99.1–100.4%. One pass over a key takes 0.93
ns there, so the row is about a hundredth of a nanosecond a key. With 64 and 1024 keys it is
at 100% or more in some build on all four machines, and the one Xeon 8573C under Windows
reads the row at 99.9–100.3%. What was measured on machines of that kind, in order (at
764386d and before; the two closures have not changed since):

- **The two closures are the same instructions** with the same registers
  (`obj-iter-linux-x86_64.txt` has both listings). The C one has a stack
  protector around the loop and one `.p2align 4` before the block its taken jump lands on.
- **As functions of their own the two loops take the same time.** `probe-objiter`
  (`TJSON_BENCH_EXTRA`) times yyjson's loop and TJSON's loop, each in a function that is not
  inlined, over yyjson's object and over TJSON's, four pairs of objects, in rotation. On
  three machines, three rounds each, the median time of the C loop is 99.87–100.01% of the
  Swift loop's, and the four combinations of loop and object agree to 0.01% in most pairs
  and to 0.51% in the worst (`probe-objiter-*`).
- **It is not the objects.** `TJSON_BENCH_OBJECTS` makes the row's two closures walk each
  other's object (`swap`), both walk yyjson's (`c`) or both TJSON's (`swift`): 98.4–98.9%
  as built, 98.4–98.8%, 98.6–98.8% and 98.6–98.9%, on two machines with three rounds each,
  the control at 99.3–100.0% (`objiter-objects-*`).
- **It is not where the closures start.** With the Swift closure assembled to start 0, 16,
  32 and 48 bytes after a 64-byte boundary (`benchphaseN`) the row reads 99.0–99.1%,
  99.0–99.1%, 98.6% and 99.0–99.3% beside 99.1–99.2% as built, on one machine
  (`objiter-phase-swift-*`); with the C closure moved instead, 99.0–99.5%, 99.1–99.7%,
  99.0–99.7% and 98.7–99.4% on three machines, beside 98.7–102.4% as built, where one round
  of nine read 102.4% (`objiter-phase-c-*`).
- **It is not the alignment directive.** `benchalign` gives the Swift closure the directive
  the C one has and `benchunalign` takes it from the C one (section 9): 98.6–98.9% and
  99.0–99.4%, with both 99.0–99.4%, beside 99.3–99.6% as built, on one machine
  (`objiter-align-*`).
- **Two copies of the C loop differ by as much.** In the build with `TJSON_BENCH_EXTRA` at
  d55618f the control row itself read 99.2–99.4% in all nine rounds on three machines, with
  the row at 96.8–99.0% beside it. `probe-order` races the row's own closures in every
  order, as four pairs of closure literals in one function: yyjson's time over TJSON's is
  99.5–99.7% with yyjson first and 99.1–100.2% with TJSON first, 100.0% or more in four of
  those eight rounds; TJSON against a second TJSON closure reads 99.6–100.1% and yyjson
  against a second yyjson closure 99.9–100.1%; and the eight copies take between 0.9283 and
  0.9407 ns a key on one machine, the four C ones 0.9283–0.9394 and the four Swift ones
  0.9343–0.9407 (`probe-order-*`, two machines, four rounds each).

So on this processor copies of one short loop differ from each other by up to 1%, C against
C as well, and the row is inside that. What makes one copy slower than
another there is not known: it is not the data, the 64-byte phase of the closure or the
alignment of the block. The Xeon 6975P-C, which is the next generation of the same line,
reads the row at 100.2% or more in some build on each of its thirteen machines.

**The same row on one of five Cobalt 100 under Windows** reads 97.8–99.9% in the six rounds
of that machine's three builds, with its control at 99.4–101.2%. The other four machines
read 100.0% or more in a round of the default build. Over the thirty rounds of the five
machines the row reads 97.8–102.7% and the control, C against C, 98.9–101.3% with twelve
rounds under 100%: on that runner two rounds of one executable differ by up to two points
(99.9% and 97.9% in the default build of the machine in question), which is more than the
row is short by. None of the three Cobalt 100 of the run at 764386d had a row under 100% in
every build. On the two Cobalt 200 of this run the row reads 100.0–102.0% in
all twelve rounds.

**The Xeon 6973P-C under Windows** is the one kind of machine on which rows of the library
are under 100% in every build. On the seven machines of this run they are six, all of
them rows of `gsoc-2018.json`: `incr-whole` and `incr-64k` on six machines each, `read` on
two, and `read-minified`, `read-pretty` and `read-in-place` on one. The two incremental
rows come first, then the other rows of that document. `read-pretty canada.json`, which was
the seventh such row at 764386d and the one without a cause, reads 107.9% or more in every
round since 86279de; its account comes last.

**`incr-whole gsoc-2018.json`** reads 85.5–101.3% over the fifty-six rounds of this
run, with 100% or more in one of them, and `incr-64k gsoc-2018.json` 84.9–103.8%, again
with one. Before that the row read 88.6% in the default build and 97.0% in the best other
on the one machine of the run at 2f84692, 87.0–98.7% over twenty rounds of five builds on
two more (`probe-align-*`), and 85.7–97.4% over the twenty-four rounds of the run at
764386d, with `incr-64k gsoc-2018.json` beside it
at 87.3–98.2%. What is unusual on that processor is yyjson's code as clang compiles it for
Windows, not TJSON's, and that was shown by changing yyjson's code and nothing else. Ten
machines of that kind were measured for it, with the groups of `TJSON_BENCH_EXTRA` (above).
In order:

- **The gap needs input that is not in the cache.** Both readers copy the document with
  `memcpy` and parse the copy. On Windows a copy of 3.3 MB leaves the destination outside the
  cache: reading the buffer once between the copy and the parse makes yyjson's parse about
  18% faster and TJSON's about 28%. With the parse timed alone on the freshly copied buffer
  (`probe-synth gsoc`, the median pass of each of twenty-six rounds on five machines) yyjson takes 1,475–1,668 µs and
  TJSON 1,636–2,073 µs, 78.0–90.2%; with the buffer read once first, 1,159–1,407 µs and
  1,161–1,626 µs, 86.6–102.3% with a median of 98.2%. `twitter.json` and `update-center.json`,
  which are under a megabyte and stay in the cache, read 99.9–106.9% and 99.9–101.3% there,
  five copies of the one in a document of 3.2 MB 90.9–98.5%, six of the other
  102.1–103.2%, and two of `gsoc-2018.json` 80.4–88.4% (`probe-size-*`, medians). The gap
  does not move with the order of the two sides or with the address of the stack, the
  buffer, the values or the state (`probe-incr-*`). With the hyperthread sibling busy both
  sides slow down and read 97–104% (`probe-smt`). The EPYC 7763 and EPYC 9V74 under Windows read 99–103% in the same probes.
- **It is not where the code sits.** On two machines the SwiftPM build and four more
  (`-align-all-functions=5`, `=6`, `-align-all-nofallthru-blocks=5`, `-align-loops=64`) read
  the same in every row of `probe-synth`, and the control beside each row, yyjson against its
  second copy, read 97–108% throughout while TJSON read 59–134%.
- **It depends on the length of the strings, in both directions.** Documents of 3 MB that are
  one array of strings of one length, the parse timed alone, medians in µs over the same
  twenty-six rounds (`probe-align-*`, `probe-fp-*`):

  | strings of | yyjson, fresh copy | TJSON, fresh copy | TJSON as % of yyjson | yyjson, buffer read first | TJSON, buffer read first | % |
  | --- | --- | --- | --- | --- | --- | --- |
  | 3 MB (one string) | 1,047–1,219 | 1,294–1,981 | 59.2–88.5 | 825–1,013 | 804–1,159 | 87.4–104.4 |
  | 4,000 bytes | 1,003–1,146 | 824–972 | 115.3–124.7 | 819–1,027 | 780–959 | 103.5–107.5 |
  | 1,000 bytes | 1,134–1,277 | 867–997 | 127.6–133.8 | 885–1,091 | 805–966 | 107.9–112.9 |
  | 250 bytes | 1,000–1,138 | 900–1,033 | 107.3–115.1 | 835–1,064 | 787–998 | 106.1–107.8 |
  | 60 bytes | 1,569–1,849 | 1,325–1,670 | 101.5–124.4 | 939–1,294 | 899–1,161 | 102.9–117.6 |
  | 16 bytes | 1,287–1,674 | 1,430–1,681 | 85.2–108.6 | 1,147–1,505 | 1,089–1,464 | 102.7–112.6 |

  yyjson pays about 250 µs for the fresh copy whatever the strings are. TJSON pays almost
  nothing when a string ends every few thousand bytes and 500 to 1,000 µs when none does.
  `gsoc-2018.json` is long runs of text between escapes, and with its escapes replaced by
  spaces it reads 67.5–81.1%.
- **It is the register that holds the string pointer.** The loop that skips sixteen plain
  bytes of a string is the same three instructions a byte on both sides, a load of the byte,
  a test of its entry in the table and a jump. In yyjson's four copies of it on Windows the
  byte is loaded through `rbp` (`movzx edx, byte ptr [rbp + k]`), in TJSON's through `rbx`;
  under Linux, where the C compiler keeps `rbp` as the frame pointer, yyjson loads it
  through `r13` and TJSON through `r15`. `replica_loops.c` (`tools/replica.py`,
  `-DTJSON_BENCH_REPLICA`, the group `probe-replica`) has that loop in four hand-written
  encodings, the pointer in `rbp` or in `rbx` and an element of 14 bytes, which is yyjson's
  on Windows, or 16, which is TJSON's, under one small parser. Medians in µs on a fresh
  copy, as ranges over the machines (`probe-fp-*` for the Xeon 6973P-C, `probe-replica-*`
  for the rest; under Linux with `GLIBC_TUNABLES=glibc.cpu.x86_non_temporal_threshold=0x10000`,
  which makes glibc copy as Windows does):

  | CPU (machines) | strings of | `rbp`, 14 | `rbp`, 16 | `rbx`, 14 | `rbx`, 16 |
  | --- | --- | --- | --- | --- | --- |
  | Xeon 6973P-C, Windows (3) | 3 MB | 1,053–1,158 | 1,058–1,165 | 1,847–2,068 | 1,854–2,066 |
  | | 4,000 | 995–1,103 | 994–1,093 | 802–924 | 802–917 |
  | | 1,000 | 1,098–1,236 | 1,111–1,232 | 825–937 | 835–955 |
  | | 250 | 968–1,098 | 966–1,088 | 861–1,012 | 870–1,013 |
  | Xeon 6975P-C, Linux (3) | 3 MB | 1,048–1,064 | 1,043–1,056 | 1,142–1,293 | 1,101–1,292 |
  | | 4,000 | 1,045–1,057 | 1,041–1,054 | 867–875 | 866–880 |
  | | 1,000 | 1,147–1,164 | 1,159–1,170 | 897–907 | 881–899 |
  | | 250 | 1,011–1,024 | 1,011–1,023 | 881–899 | 883–900 |
  | Xeon 8573C, Linux (1) | 3 MB | 1,266 | 1,264–1,274 | 1,094–1,100 | 1,094–1,096 |
  | | 1,000 | 1,321–1,326 | 1,322–1,323 | 1,148 | 1,147 |
  | EPYC 9V74, Linux and Windows (2) | 3 MB | 684–690 | 684–691 | 684–690 | 684–690 |
  | EPYC 9V45, Linux (1) | 3 MB | 454–465 | 454–465 | 454–465 | 454–465 |
  | EPYC 7763, Windows (3) | 3 MB | 783–792 | 797–805 | 782–790 | 797–804 |

  The `rbp` columns are yyjson's numbers of the table before and the `rbx` columns are
  TJSON's, to within the spread, on the Xeon 6973P-C; the length of the element changes
  nothing; and on the AMD processors the register changes nothing, which is why the row
  never showed there. With the buffer read first the `rbp` loops are 4 to 10% slower than
  the `rbx` loops on the Xeon 6975P-C and 3 to 8% on the Xeon 8573C; on the Xeon 6973P-C
  they are between 6% faster and 14% slower over ninety-six pairs. Why that core treats a load through `rbp`
  differently is not known here; it holds on Granite Rapids and Emerald Rapids and not on
  Zen 3, 4 or 5.
- **And it is so in the two libraries themselves.** Built with `-Xcc
  -fno-omit-frame-pointer`, yyjson's loops on Windows load the byte through `r12` (a `dump`
  job, section 5), and nothing else differs between the two builds; TJSON is not compiled by
  that compiler. Both builds on the same three Xeon 6973P-C, two rounds each
  (`probe-fp-*`):

  | | yyjson as built | yyjson with a frame pointer |
  | --- | --- | --- |
  | `incr-whole gsoc-2018.json`, yyjson | 1.26–1.34 GB/s | 1.14–1.19 GB/s |
  | `incr-whole gsoc-2018.json`, TJSON | 1.15–1.22 GB/s | 1.15–1.20 GB/s |
  | `incr-whole gsoc-2018.json`, the row | 87.2–92.3% | 98.6–103.2%, 100.8% or more in a round on each machine |
  | `incr-64k gsoc-2018.json`, the row | 87.8–98.2% | 100.5–107.6% |
  | `probe-synth gsoc`, yyjson, median µs | 1,476–1,668 | 1,818–1,953 |
  | `probe-synth gsoc`, TJSON, median µs | 1,636–1,965 | 1,774–2,032 |
  | `probe-synth` one string, yyjson, median µs | 1,070–1,161 | 1,636–1,796 |
  | `probe-synth` strings of 1,000, yyjson, median µs | 1,134–1,242 | 899–1,055 |

  With its pointer out of `rbp` yyjson loses 9 to 15% on the row on each machine and
  becomes the reader TJSON is: slow on one long string, fast on strings of a thousand bytes. TJSON's own speed
  is the same in both builds.

So the row measures, on this one processor family and operating system, which register clang
gave yyjson's string pointer. Nothing in TJSON is changed for it. Swift does not let the
source choose the register; TJSON's loop on Windows is the loop both libraries have under
Linux; and on documents whose strings are 250 to 4,000 bytes long the same choice costs yyjson 7
to 34% on a fresh copy and 4 to 13% on a buffer that was read first (the table of lengths).
Under Linux the thirteen Xeon 6975P-C of this run read the row at 100.6–101.8% in every
round of all four builds, because glibc copies 3.3 MB in a way that leaves it in the cache. One thing is left over from this
and is not explained: with glibc forced to copy as Windows does, by the variable above,
neither library's pointer is in `rbp` and `probe-synth gsoc` still reads 95.4–98.2% on four
Xeon 6975P-C (`probe-nt-*`; the strings of one length read 99.6–102.6% there and one long
string 92.0–108.7%). No row of the benchmark runs in that configuration.

**The other rows of `gsoc-2018.json` on that processor** are `read`, `read-minified`,
`read-pretty` and `read-in-place`. They go through the readers of the whole document, whose
loops on Windows hold the string pointer in `rcx` and `rax` in yyjson, so the account above
does not cover them. What covers them is the control beside them: on this document, on this
processor, yyjson and its own second copy differ by as much as yyjson and TJSON do, and in
whichever direction the build happens to give.

- **In the four builds of this run** (seven machines, fifty-six rounds) the rows read
  89.8–113.7% (`read`, 100% or more in fifteen rounds), 88.8–118.6% (`read-minified`,
  nineteen), 89.5–111.8% (`read-pretty`, sixteen) and 87.0–115.0% (`read-in-place`,
  nineteen), and each row has 100.9% or more in a round on every machine but the one or two
  it is listed for. The controls beside them, yyjson against its copy, read 91.4–103.2%
  (`control-read`, under 100% in fifty-three rounds), 91.1–103.6% (`control-read-minified`,
  fifty-four) and 86.1–99.4% (`control-read-pretty`, all fifty-six). On the machine where
  `read-minified`, `read-pretty` and `read-in-place` are listed (98.2%, 99.8% and 97.8% at
  most), the three controls read 91.4–97.2%, 93.5–97.5% and 93.7–96.8%; on the two where `read` is listed (99.6% at
  most on both), `control-read` reads 93.1–103.2% and 93.2–100.6%, under 100% in seven
  rounds of eight and in six. At 764386d, on three machines, the rows read 90.7–99.6%,
  91.5–103.9%, 88.0–99.7% and 90.3–107.5% and the controls 91.5–99.5%, 90.7–99.7% and
  90.4–98.1%, and the same holds in the files of the runs at 2f84692 and fc89772, where
  the control reads 91–100.5%.
- **The copy is the same instructions.** A `dump` job of `yyjson_read_opts` on that runner
  image lists the function and `control_yyjson_read_opts` as the same 17,212 instructions
  at the same offsets from their starts.
- **In the build with `TJSON_BENCH_EXTRA`**, which is the same library with more groups in
  the benchmark around it, the control turns over, and the rows with it. On two more
  machines, three rounds each (`swap-read-*`): `control-read` 105.5–111.9%,
  `control-read-minified` 104.5–109.6%, `control-read-pretty` 105.2–109.8%; `read`
  94.3–113.5% with 110.0% and 113.5% in a round on the two machines, `read-minified`
  97.8–107.3% with 105.1% and 107.3%, `read-pretty` 93.4–105.7% with 105.7% and 102.1%,
  `read-in-place` 94.8–104.9% with 104.9% and 101.0%. With TJSON first in the race the
  four rows read 96.2–118.4%, 95.7–106.9%, 100.4–106.0% and 96.9–109.3%. On four more
  machines of later runs with that build (`probe-read-*`, `reuse-pretty-*`) `read-pretty`
  reads 96.3–116.5% with 101.3% or more in a round on each, and its control 102.2–112.5%.
- **It is not the fresh pages.** With the blocks of one read handed to the next
  (`reuse-read`, `reuse-read-pretty`) both sides run at 1.7–2.2 GB/s in place of 1.1–1.2,
  and the rows spread wider still, 81.3–113.0% and 89.9–117.3% over six rounds on two
  machines.

So each of these four rows is at 100% or more in another build of the same library on
every machine that ran that build, and where it is under 100%, a second copy of yyjson's
own instructions is under 100% of yyjson by the same amount. What it is about this document
on this processor that makes two copies of one function differ by 5 to 10% is not known. On
the one Xeon 8370C under Windows of this run, the four rows read 101.7% or more in
every round of the four builds, and the controls 98.8–101.0%.

**`read-pretty canada.json` on that processor** was, up to 764386d, the one row of the
library under 100% without a cause: 86.7–101.5% over the twenty-four rounds of that run on
three machines, and a median between 92.7% and 96.2% in each of the runs below on
twenty-one more, while the same executables read it at 103.2–107.3% on the Xeon 8370C
under Windows and at 105.6–114.8% on the EPYC machines under Windows. Since 86279de it
reads 107.9–126.5% in all fifty-six rounds of the four builds on the seven machines of
this run, with its control at 93.5–102.7%. What was measured before the change, in order:

- **Not the order, the fresh pages, the allocator or the copy.** With TJSON first the row
  reads 92.8–98.5% (`swap-read-*`). Both sides make the same two allocations of the same
  sizes and free them in the same order (`probe-alloc`: 8,111,377 bytes for the copy,
  8,111,488 for the values). With the blocks of one read handed to the next
  (`reuse-read-pretty`) both sides run at 1.6–1.9 GB/s in place of 1.1–1.2, and the row
  reads 82.4–107.1% with a median of 94.6% over thirty-two rounds on eight machines, beside
  87.5–106.1% and 92.7% for the row itself in the same processes (`probe-pretty-*`,
  `reuse-pretty-*`). With TJSON's copy of the input made in pieces of 32 KB or 256 KB, in
  case the pieces stayed in the cache, the row's median is 93.1% and 89.8% beside 96.2% as
  built, on four machines, and TJSON's speed is 1.10 GB/s in all three (`copy-ab-*`; the
  flags are gone from the sources).
- **Not `rbp`.** The Windows compiler gives TJSON's indented reader `rbp` as a general
  register, the value pointer in most of it and the cursor in one number path (a `dump`
  job). Built with `-Xswiftc -Xcc -Xswiftc -fno-omit-frame-pointer`, which makes it the
  frame pointer (a second `dump`), the row reads 89.3–103.2% with a median of 96.5%, beside
  88.4–97.0% and 94.1% as built, and with yyjson built that way as well 86.7–96.0%, on
  three machines with three rounds each (`swiftfp-*`).
- **It is the indentation and the brackets, on input that is not in the cache.**
  `probe-pretty` reads four indented documents in place, with reused blocks, on a buffer
  just filled by `memcpy` and on one that was read once first. TJSON's speed as a
  percentage of yyjson's by the median pass, thirty-two rounds on eight machines
  (`probe-pretty-*`), with the number of rounds at 100% or more:

  | indented document | fresh copy | median | rounds | buffer read first | median | rounds |
  | --- | --- | --- | --- | --- | --- | --- |
  | `canada.json` | 85.1–105.3% | 96.6% | 8 | 89.6–108.0% | 102.6% | 25 |
  | the same with every number replaced by `1` | 69.1–116.2% | 82.9% | 3 | 78.6–133.3% | 95.2% | 13 |
  | its numbers in one array | 98.8–107.8% | 103.1% | 30 | 103.8–107.3% | 104.7% | 32 |
  | as many ones in one array at depth 5 | 77.8–139.9% | 87.1% | 12 | 89.8–118.2% | 103.4% | 21 |

  yyjson's second copy reads 97.0–106.8% of yyjson throughout. The numbers are read faster
  than yyjson reads them whether the buffer is in the cache or not. What is slower is the
  stepping over indentation and brackets, and mostly on a fresh copy. It also changes from
  one launch of the same executable to the next: the array of ones on a fresh copy reads
  100.4–139.9% in twelve rounds and 77.8–90.8% in the other twenty, with yyjson at
  1,159–1,540 µs in all of them and TJSON at 1,025–1,369 µs in the twelve and 1,297–1,672 µs
  in the twenty.
- **The instructions are fewer on TJSON's side.** In the Windows listings TJSON steps over
  two spaces with three instructions, a load, a compare and a jump, and over one byte of
  other white space with four. yyjson takes five for each, because clang keeps its cursor
  in memory there and stores it at every step.
- **It shows under Linux when glibc copies as Windows does.** With
  `GLIBC_TUNABLES=glibc.cpu.x86_non_temporal_threshold=0x10000` the Xeon of the development
  machine, a Granite Rapids core as the Xeon 6973P-C is, reads the document with every
  number replaced by `1` at 80.8–100.6% of yyjson on a fresh copy and indented `canada.json`
  at 94.6–100.9% (`probe-pretty`). So it is the processor and input that is not in the
  cache, and not the Windows compiler's code, and a change could be tried without waiting
  for a runner of that kind.

What the change does and what it leaves open. Before a value both readers step over
indentation two spaces at a time; before a `]` or a `}` both went one byte at a time, which
is yyjson's method, and in `canada.json` one run of indentation in four is before a `]`.
86279de takes the pairs there too (section 6, the last entry on `Core/Reader.swift`;
section 11). On the development machine, copying as Windows does, the document of ones went
to 105.4–108.0% and indented `canada.json` to 127.3–129.4%, and on the runners the row went
from a median of 93 to 96% to 107.9% or more in every round; `read-pretty` of
`citm_catalog.json` and `marine_ik.json` read 109.9–121.3% and 102.7–117.6% on the same
seven machines, and on every other kind of machine the row of `canada.json` reads 104.7% or
more in every round of every build (107.4–114.1% on the thirteen Xeon 6975P-C under Linux,
110.1–123.1% on the six EPYC machines under Windows, 104.7–107.4% on the Intel Macs).

So the row is above 100% because TJSON now steps over that white space in fewer steps than
yyjson does, not because the slow launches were understood. What `probe-pretty` showed at
764386d stands as measured and without a cause: on this processor, on input that is not in
the cache, TJSON's loops over indentation ran slower than yyjson's longer ones in most
launches and not in all, and the plainest case of it, the array of ones at depth 5, which
has five closing brackets in all, was not measured again after the change. No row of the
benchmark is that document: `read-pretty` of `mesh.json` and `numbers.json`, the two rows
that are arrays of numbers, are at 100% or more in the default build on all seven
machines. Skipping four spaces at a time before a value was tried on the development
machine before the pairs and lost on `mesh.json`, `numbers.json` and `canada.json`, and was
not kept.

**Rows under 100% in the default build that another build of the same sources lifts**, for
the record of what the default build's placement costs in this run (`bench-86279de-under-100.txt` has
all of them): `incr-64k` and `incr-whole` of `citm_catalog.json` read 95.6–99.4% in the
default build on every EPYC 7763, EPYC 9V74, Xeon 8573C and Xeon 6975P-C under Linux and
108.0–114.9% in another build on the same machine; `ptr-get numbers.json` on the EPYC 7763
under Linux 94.6–98.9% and 108.0–109.3%; `write-minify` and `write-escape` of
`numbers.json` on the EPYC 9V74 under Linux 97.7–97.9% and 102.1–102.3%; `build array
append 1M uint` on the Xeon 8573C under Linux 98.0–98.5% and 100.5–101.3%; `build
prepend+remove_first 200k` on the Intel Macs 96.3–97.5% and 103.8–104.6%. Two rows on the
Intel Macs are new with 86279de: `read-pretty numbers.json` reads 96.4–96.8% in the default
build, 97.6–98.1% in two others and 103.1–103.2% in the fourth, in both rounds on both
machines, and `read-pretty mesh.json` 98.3–98.7% and 101.4–106.6% in the other three; at
764386d neither was under 100% in the default build there. Both documents are arrays of
numbers with a handful of closing brackets, so the new code is not what they run; the
function it sits in, the indented reader, is compiled anew around it.

The rows that earlier runs listed as under 100% in every build and that are not in the list
above: `read-pretty canada.json` on the Xeon 6973P-C under Windows is at 107.9% or more
since 86279de; `write-pretty canada.json` on the EPYC 7763 (97.9–98.3% at fc89772 on ten
machines) is at 100% or above in the default build since the indentation of 2f84692;
`read-pretty numbers.json` on the EPYC 9V74 (three of six machines at 2f84692) is since the
marks of 764386d; `write-escape canada.json` on Zen 5 and the Intel Mac is since 8947cc7,
which hands the value pointer through the float writer; `read-in-place random.json` on Zen
5, 95.8–99.1% in five hand builds on one machine at 106ed83, reads 98.8–102.1% in the
default build and 102.7–105.8% in another on the nine machines of this run. `build
prepend+remove_first 200k` and `build object add 200k strn/uint` sit within a tenth of a
point of 100% on the Xeon 6975P-C and the EPYC 9V74 and come out on either side of it from
one run to the next (99.9% in every build on two of twelve Xeon 6975P-C at 2f84692, on none
of seven at 764386d, on two of thirteen here).

**The full run at 764386d** (`bench-764386d-*.txt` and `bench-764386d-under-100.txt`), the
run before the reader's change of 86279de, with the same four builds and two rounds: on
fifty-two machines of seventeen kinds, thirty-nine of twelve kinds at 764386d and the five
kinds that run did not get (the last five lines of the table) at b2e3300 through runs gated
on the processor's name, the Xeon machines under Windows with a fifth build, `-Xcc
-fno-omit-frame-pointer`, that the table does not count. The commits between the two add
benchmark groups behind flags and nothing else (`tools/samecode.py`: of 1,355 functions
1,353 are the same instructions and two, `benchPatch` and `benchDeepPointer`, differ in one
immediate each, the source line a trap would report, since lines were added above them in
`MutableBench.swift`).

| System | CPU (machines) | lowest group, default build | rows under 100% in the default build | of those under 100% in every build |
| --- | --- | --- | --- | --- |
| Linux x86_64 | EPYC 7763, Zen 3 (6) | `build` 99.2–99.7% | 6 to 8 | 0 on five, 1 on one |
| Linux x86_64 | EPYC 9V74, Zen 4 (7) | `obj-iter` 100.2–100.6% | 3 to 6 | 0 |
| Linux x86_64 | EPYC 9V45, Zen 5 (3) | `obj-iter` 99.7%, 100.1%, `build` 102.2% | 3, 6, 8 | 0 |
| Linux x86_64 | Xeon 6975P-C (7) | `obj-iter` 99.9–100.1% | 4 to 6 | 0 |
| Linux x86_64 | Xeon 8370C (1) | `obj-iter` 100.1% | 2 | 1 |
| Linux arm64 | Neoverse-N2 (4) | `obj-iter` 100.4%, 101.0%, `build` 100.8%, 101.3% | 0, 2, 1, 1 | 0 |
| macOS arm64 | Apple M1 (1) | `obj-iter` 102.5% | 0 | 0 |
| macOS x86_64 | i7-8700B (2) | `obj-iter` 100.7%, 103.0% | 1, 3 | 0 |
| Windows x86_64 | EPYC 7763, Zen 3 (2) | `obj-iter` 100.2%, 100.2% | 5, 6 | 0 |
| Windows x86_64 | EPYC 9V74, Zen 4 (1) | `obj-iter` 100.7% | 0 | 0 |
| Windows x86_64 | EPYC 9V45, Zen 5 (2) | `obj-iter` 100.5%, `write-float` 102.8% | 1, 0 | 0 |
| Windows arm64 | Cobalt 100, Neoverse-N2 (3) | `obj-iter` 100.2–100.7% | 0, 1, 0 | 0 |
| Linux x86_64 | Xeon 8573C (2) | `obj-iter` 99.7%, 99.8% | 9, 6 | 1, 1 |
| Linux arm64 | Neoverse-V3 (3) | `obj-iter` 100.1%, 99.9%, 100.1% | 2, 1, 2 | 0 |
| Windows x86_64 | Xeon 8370C (4) | `obj-iter` 100.0–100.2% | 0, 1, 0, 1 | 0 |
| Windows x86_64 | Xeon 6973P-C (3) | `obj-iter` 99.8–100.2% | 11, 13, 14 | 4, 7, 4 |
| Windows arm64 | Cobalt 200, Neoverse-V3 (1) | `obj-iter` 100.4% | 0 | 0 |

The rows under 100% in every build on some machine were `build object add 200k strn/uint`
on one of six EPYC 7763 under Linux, `build prepend+remove_first 200k` on the one Xeon
8370C under Linux, `obj-iter mut_obj_iter 8 keys` on the two Xeon 8573C, and seven rows of
the library on the three Xeon 6973P-C under Windows: the six rows of `gsoc-2018.json` that
the full run at 86279de still has, and `read-pretty canada.json` at 86.7–101.5%, which 86279de
answered.

**The full runs at 2f84692 and fc89772** (`bench-2f84692-*.txt`, `bench-fc89772-*.txt`; each has
its `-under-100.txt`), the same four builds and two rounds as the head run. At fc89772, on
thirty-eight machines, the rows under 100% in every build on some machine were `write-pretty
canada.json` on the EPYC 7763 (97.9–98.3% and at most 100.1% in another build, on ten
machines), `build object add 200k strn/uint` there, `read-pretty update-center.json` on one of
four EPYC 9V45 (99.7% and 99.6%), `read-pretty numbers.json` on two of three EPYC 9V74,
`obj-iter mut_obj_iter 8 keys` on the Xeon 8573C, and on the one Xeon 6973P-C under Windows
`read-pretty canada.json` (90.0% and 99.8%), `incr-64k gsoc-2018.json` (94.4% and 97.6%) and
`incr-whole gsoc-2018.json` (92.3% and 96.7%). `hand-fc89772-*` is the five hand builds on two
EPYC 9V45 at that commit. At 2f84692, with the indentation of section 6, on forty-three
machines: `build prepend+remove_first 200k` on two of five EPYC 7763 (99.1–99.3% and
99.5–99.9%) and two of twelve Xeon 6975P-C (99.9% in every build), `read-pretty numbers.json`
on three of six EPYC 9V74 (97.2–99.7% and 98.2–99.3%), `build object add 200k strn/uint` on
one EPYC 9V74 (99.8% and 99.9%), `obj-iter mut_obj_iter 8 keys` on the Xeon 8573C (99.2%),
and `incr-whole gsoc-2018.json` on the Xeon 6973P-C under Windows (88.6% and 97.0%). The
marks of 764386d followed for `read-pretty numbers.json`, and the full run at 86279de has what became
of each of the others.

**The full run at d2618a5** (`bench-d2618a5-*.txt`), by the rule of "Latest numbers": the SwiftPM build and three more
builds of the same sources (`-align-all-functions=5`, `=6` and `-align-all-nofallthru-blocks=5`
through the `variants` input; the last does not compile on Windows arm64), each with two
rounds of one second per case, 238 rows and their controls. The x86-64 and macOS jobs ran at
106ed83; d2618a5 changes the code of arm64 Linux and Windows only (section 6), the x86-64 Linux
benchmark of the two commits is byte for byte the same, and the arm64 Linux and Windows jobs
were run again at d2618a5.

| System | CPU (machines) | lowest group, default build | rows under 100% in the default build | of those under 100% in every build |
| --- | --- | --- | --- | --- |
| Linux x86_64 | EPYC 7763, Zen 3 (4) | `build` 99.4–99.6% | 12 to 14 | 0, 0, 1, 1 |
| Linux x86_64 | EPYC 9V74, Zen 4 (3) | `obj-iter` 99.9–100.3% | 5 to 7 | 0, 0, 1 |
| Linux x86_64 | Xeon 8573C (2) | `obj-iter` 99.7% | 5, 5 | 1, 1 |
| Linux x86_64 | Xeon 6975P-C (12) | `obj-iter` 99.8–100.1% | 2 to 5 | 0 on eleven, 1 on one |
| Linux x86_64 | Xeon 8370C (1) | `obj-iter` 100.1% | 0 | 0 |
| Linux arm64 | Neoverse-N2 (3) | `obj-iter` 100.2%, `build` 101.2%, 101.5% | 1, 0, 0 | 0 |
| Linux arm64 | Neoverse-V3 (1) | `obj-iter` 100.0% | 1 | 0 |
| macOS arm64 | Apple M1 (1) | `obj-iter` 103.5% | 2 | 0 |
| macOS x86_64 | i7-8700B (2) | `obj-iter` 100.5%, 100.6% | 2, 3 | 0, 1 |
| Windows x86_64 | EPYC 7763, Zen 3 (3) | `obj-iter` 100.1–100.4% | 2, 2, 0 | 0 |
| Windows x86_64 | EPYC 9V74, Zen 4 (1) | `obj-iter` 100.1% | 3 | 0 |
| Windows x86_64 | Xeon 8370C (1) | `write-fixed` 98.4% | 3 | 0 |
| Windows arm64 | Cobalt 100, Neoverse-N2 (3) | `obj-iter` 100.2%, 100.4%, `build` 101.0% | 1, 0, 1 | 0 |
| Windows arm64 | Cobalt 200, Neoverse-V3 (2) | `obj-iter` 100.0%, 100.0% | 0, 0 | 0 |

The one group under 99% is `write-fixed` on the Windows Xeon 8370C: `write-fixed canada.json`
read 89.4–89.6% in the default build, 87.3–87.6% with `-align-all-functions=5` and 112.1–116.1%
in the other two builds, on the same machine in the same job.

On the nine arm64 machines under Linux and Windows no row is under 100% in every build, and
four rows, each on one machine, are under it in both rounds of the default build: `obj-iter
mut_obj_iter 64 keys` at 99.9% on one Neoverse-N2 (100.0% in another build), `ptr-get
numbers.json` at 98.9% on the Neoverse-V3 (111.8% in another build), `write-minify
gsoc-2018.json` at 90.7% and 94.0% on one Cobalt 100 (104.9% in another build there, and
106.5–118.9% in the default build of the other two) and `build object add 200k strn/uint`
at 98.4% and 98.8% on another Cobalt 100 (100.6% in another build).

No job of these runs landed on an EPYC 9V45 (Zen 5): the runners gave it to none of
twenty-two x86-64 Linux jobs. It is covered by one machine of the hand builds below, by the
A/B runs of section 6 (`writers-c-*`, `remove-a-*`) and by the full run at 75e616d on two
machines (`bench-75e616d-linux-x86_64-epyc-9v45.txt`), whose code differs from the head in the
pointer lookups and in the number case of the mutable minifying writer.

**Hand builds** at 106ed83 (`shift4-*.txt`): `plain`, `shift16`, `shift32`, `shift48` and
`pad-swift+pad-c`, the same 238 rows and controls, two rounds each, on eight x86-64 Linux
machines and an Intel Mac.

| CPU (machines) | rows under 100% in the plain build | of those under 100% in all five |
| --- | --- | --- |
| EPYC 7763 (2) | 11, 11 | 1, 1 |
| EPYC 9V45, Zen 5 (1) | 6 | 2 |
| EPYC 9V74 (3) | 6, 6, 3 | 0 |
| Xeon 6975P-C (2) | 3, 3 | 0 |
| i7-8700B, macOS (1) | 7 | 2 |

**The rows under 100% in every build on some machine**, all of them, from both tables.

Rows of the library:

- **`write-escape canada.json`** on Zen 5 under Linux (97.3–99.2% in the five hand builds;
  99.1–99.4% in four SwiftPM builds on two machines at 75e616d) and on the Intel Mac
  (96.3–99.9% in fourteen of sixteen rounds of four SwiftPM builds on two machines, 101.6% and
  105.5% in the other two, both on one machine; 97.6–99.3% in the five hand builds). The cause is known and was shown by changing
  it: this writer keeps the value pointer on the stack across the call of the float writer
  and `canada.json` is arrays of two numbers (section 10, "Which value waits on a load").
  With the pointer handed through the float writer the row read 100.5% on the EPYC 9V45 and
  100.8% on two Intel Macs, and 97.3–97.6% on three EPYC 7763 that read 101.1% without it
  (`writers-c-*`), so it is not done. On every other machine of these runs the row is at
  100% or above in the default build or in another.
- **`read-in-place random.json`** on the Zen 5 machine of the hand builds: 95.8–99.1% in all
  five. The reader has not changed since 75e616d, where on two machines of that processor the
  row read 94.5–96.8% in the SwiftPM build and 98.2–104.7% in the three builds beside it
  (100% or more in at least one round of each on both machines), so it is where the reader
  sits. `read random.json`, the same loop on a copy of the document, read 101.1% in one round
  of the plain build here and 94.4–99.3% in the other nine. More than this needs a Zen 5
  machine, and none of the full-run jobs here got one.
- **`read-pretty numbers.json`** on one of three EPYC 9V74 under Linux: 99.4% and at most 99.9%
  in another build; the other two machines read 99.2% and 100.6% in the default build and
  100.7% and 102.9% in another. The reader takes 113% of yyjson's jumps on indented arrays of numbers (section 7,
  item 2).

Rows of the benchmark's own loops (section 5, the control groups: yyjson's inline functions
and TJSON's inlinable ones, compiled into the benchmark):

- **`obj-iter mut_obj_iter 8 keys`** on the Xeon 8573C: 98.6–99.4% in four builds on two
  machines, its control at 99.8–100.2%. The two closures are the same instructions with the
  same registers; the C one has a stack protector around them
  (`obj-iter-linux-x86_64.txt` has both listings). With 64 and 1024 keys the row reads
  99.2–100.9% there, 100% or more in some build on both machines.
- **`build object add 200k strn/uint`** on Zen 3 under Linux: 91.6–92.4% in the default build
  on all four machines and 99.5–102.0% in the best other build (100.2% and 102.0% on two,
  99.5% on two); in the hand builds 91.6–91.9% plain and 99.3%, 100.8% shifted. The Swift
  closure executes 72,001,512 instructions where the C one executes 72,602,289. On the EPYC 9V74,
  the Xeon 6975P-C and the Xeon 8370C the default build reads 99.5–104.2%; on the two Xeon 8573C the
  row moves between 70% and 141% from one round to the next, in every build.
- **`build prepend+remove_first 200k`**: 99.9% in every build on one of twelve Xeon 6975P-C
  (100.0–100.1% on the others); 99.3–99.4% in the hand builds on one of two EPYC 7763
  (99.0–99.2% in the SwiftPM build of four, 100.0–100.4% in another); 96.9–97.9% in the hand
  builds on the Intel Mac, where the SwiftPM build read 96.3–96.6% and another build of it
  103.8–105.0%. On x86-64 the two loops of removals are the same instructions and the
  closures execute 58,801,008 and 58,801,678 instructions. On the
  Cobalt 100 under Windows, where the row read 98.2–99.8% in every build of 106ed83 on six
  machines, the cause was found and removed (section 6, `mutArrRemoveFirst`): at d2618a5 it
  reads 99.2–101.3% over eighteen rounds of three builds on three machines, with 100% or
  more in the default build of each.

**Rows under 100% in the default build that another build of the same sources lifts**, for the
record of what the default build's placement costs: on x86-64 Linux `incr-64k` and `incr-whole`
of `citm_catalog.json` read 95.6–99.4% in the default build on every EPYC 7763, EPYC 9V74,
Xeon 8573C and Xeon 6975P-C and 108–117% in another build on the same machine (95.7–99.2% in the
plain hand build and 109–116% in another of the five); `write-pretty numbers.json` on
the EPYC 7763 95.2–95.7% and 103.6–104.2%; `write-pretty canada.json` there 97.9–99.2% and
100.0–100.2%. `evidence.py -v` prints all of them with the control of each.

What follows is the record of the runs before the changes of section 6 that begin "After the
full run at fe02803". It is kept for the experiments in it and for what they showed about
placement. The rows it lists are not the rows of the head commit: the copies into a mutable
document, the number loops of the writers, the merge patch, the pointer lookups and the
pointer exchange of the mutable minifying writer all came after it, and the row it calls
unexplained has its explanation in section 6.

**Every group on every runner.** `bench-fe02803-*.txt`: commit fe02803; three rounds of one second per case, 238 rows, eighteen machines. A row counts as under
98% only if it is under in all three rounds.

| Runner | CPU (machines) | lowest group | groups under 100% | rows under 98% |
| --- | --- | --- | --- | --- |
| `ubuntu-24.04` | EPYC 7763, Zen 3 (2) | `build` 99.9%, 100.0% | `build` on one | 2 and 2 |
| `ubuntu-24.04` | EPYC 9V74, Zen 4 (1) | `obj-iter` 100.0% | none | 4 |
| `ubuntu-24.04` | EPYC 9V45, Zen 5 (2) | `obj-iter` 99.9%, `write-fixed` 99.8% | those two | 3 and 4 |
| `ubuntu-24.04` | Xeon 6975P-C (2) | `obj-iter` 99.9%, 100.1% | `obj-iter` on one | 2 and 3 |
| `ubuntu-24.04` | Xeon 6973P-C (1) | `obj-iter` 99.9% | `obj-iter` | 2 |
| `ubuntu-24.04-arm` | Neoverse-N2 (2) | `build` 100.1%, 100.4% | none | 0 |
| `macos-26` | Apple M1 (1) | `obj-iter` 103.4% | none | 0 |
| `macos-15-intel` | i7-8700B (1) | `obj-iter` 98.0% | `obj-iter` | 4 |
| `windows-2025` | EPYC 7763, Zen 3 (2) | `obj-iter` 102.4%, 102.6% | none | 1 and 0 |
| `windows-2025` | Xeon 8370C (1) | `obj-iter` 100.2% | none | 0 |
| `windows-2025` | Xeon 8573C (1) | `obj-iter` 100.0% | none | 1 |
| `windows-11-arm` | Cobalt 100 (2) | `build` 100.0%, `obj-iter` 100.0% | none | 0 |

The rows are listed one by one at the end of this section. The three reader groups (`read`,
`read-in-place`, `read-pretty`) are at 105–113% on every x86-64 machine and at 109–123% on the
ARM machines. The `obj-iter` and `build` groups are the benchmark's own loops (see the control
groups above): their C and Swift sides are the same instructions.

Earlier full runs are kept: `bench-6dfd601-*.txt` (before the reader work of section 6; ten
machines, 0 to 18 rows under 98%) and `bench-c40e2aa-*.txt` (with the two reader edits that
section 10 says were taken back). A Neoverse-V3, a Cobalt 200, a Windows EPYC 9V45 and a
Windows EPYC 9V74 did not come up in the last run; the first two appear in `reader-*.txt`, the
last two in `control-fe02803-*.txt`, `align-c40e2aa-*.txt` and `reader-e-*.txt`.

**Moving the code without changing it.** A row under 98% means something only if it stays there
when the same instructions sit at other addresses. Four experiments ask that on the runners
themselves; each compares builds on one machine:

- `-Xllvm -align-all-blocks=4` (the `build_flags` input) pads every block of the Swift code. It
  did not lift the AMD `read` rows and cost 3 to 6 points on the Xeon 6975P-C.
- `-Xllvm -align-all-functions=5` and `=6` (the `variants` input, `align-*.txt`) move functions
  only. On a Xeon 6975P-C `read instruments.json` read 94.4%, 100.5% and 93.4% in the three
  builds, `read marine_ik.json` 98.7%, 94.3%, 97.8%, `read citm_catalog.json` 104%, 97.7%, 104%.
- `phase0` to `phase48` (`hand_build`, `phase-*.txt`) place `writeF32Raw` and `writeF64Raw` at each
  of the four 16-byte offsets within a cache line. On two EPYC 7763 machines `write-float
  numbers.json` read 93.5–95.0% in the plain build and 97.0–98.2% in all four phase builds; the
  control for that row is 97.5% there. The writers themselves start on a 64-byte boundary in the
  plain build as in `phase0`, so what the row reacts to is where other code landed.
- `shift16`, `shift32`, `shift48` (`hand_build`, `shift-*.txt`) move all of TJSON's code by that
  many bytes and leave yyjson and the benchmark in place. Together with the plain build that is
  every function at each offset, with the same distances between functions.

Results of the shift experiment, all 238 rows, two rounds, a row counted with its better round:

| CPU | machines | rows under 98% in the plain build | of those, at 98% or more in another placement | rows under 98% in all four |
| --- | --- | --- | --- | --- |
| Xeon 6975P-C | 5 | 3 to 6 | all but one | 1: `merge-patch gsoc-2018.json` (84–94%) |
| Xeon Platinum 8573C | 2 | 13, 14 | 12 | `merge-patch gsoc-2018.json` (84–87%); on one machine also `build array append 1M uint` (97.3–97.6%) |
| EPYC 7763 | 1 | 17 | 11 | 6, listed below |
| i7-8700B (macOS) | 1 | 29 | 10 | 19 (the jump erratum, section 10; five at c40e2aa, below) |

One row moves between the four placements by 2.3 to 4.4 points in the median and by 13 to 17
points at the 90th percentile (5.9 and 22 on the Intel Mac). `read instruments.json` on the Xeon 6975P-C, under 98% on every
machine in every round of the SwiftPM build (93.1–96.9%), reads 99.1–100.4% with the code 16 or 32
bytes further on, on all five machines. `control-merge-patch gsoc-2018.json`, C against C, is
75–78% on that CPU, so the one row that never recovers is no measure of the port either.

The shift experiment was repeated at commit 502ad80 to land on the two AMD processors the first
run had missed (`shift2-*.txt`, 206 rows). Rows under 98% at all four placements: on an EPYC 9V74
(Zen 4; three machines agreed row for row) `write-float numbers.json` 88.2–90.4%, `write-float
mesh.json` 92.2–93.5%, `write-pretty numbers.json` 93.0–96.9%, `read` and `read-in-place` of
`apache_builds.json` 90.8–97.5% and of `github_events.json` 95.7–97.8%, `read-pretty
update-center.json` 93.6–97.9%; on an EPYC 9V45 (Zen 5) `write-minify`, `write-escape` and
`mut-write-minify` of `numbers.json` 93.5–94.3% and of `mesh.json` 94.8–96.3%, `read
apache_builds.json` 87.1–97.7%, `read-pretty apache_builds.json` 92.4–96.6% and
`update-center.json` 96.0–96.5%. A second EPYC 7763 and a Xeon 8573C had no library row under
98% at all four.

Those rows turned out to be two different things, and telling them apart is the point of this
section.

- **The reader rows had a cause in the instructions.** They did not move with any placement,
  and a count of taken jumps explained them (section 10). They are fixed: section 6, and the
  `reader-*.txt` files, which hold the old and the new reader built side by side on one machine
  at two to four placements each.
- **The number-writing rows were placement after all**, of a kind the shift cannot show. The
  code that writes a number is the same instructions as C's with the same jumps (callgrind on
  `numbers.json`: 15.00 against 14.82 million instructions, 180,066 against 180,078 taken jumps
  in the root writer and 240,024 on both sides in the float writer). Between 502ad80 and the
  next commit the benchmark's own code grew, which moved yyjson and TJSON together by 21,216
  bytes and changed no instruction of either. On the EPYC 9V45 `write-minify numbers.json` went
  from 94.1–94.3% at all four shifts to 98.3–98.6% in all eight builds of the next run, and
  `write-minify mesh.json` from 95.7–96.3% to 98.8–99.7%. On the EPYC 9V74 `write-float
  numbers.json` went from 88.2–90.4% to 98.2–104.4% (eight builds on each of two machines,
  `reader-a-linux-x86_64-epyc-9v74.txt`). A shift keeps every distance inside TJSON and moves
  nothing by more than 48 bytes, so a row can sit still through all four and be placement all
  the same. The `baseN` variant (pad before yyjson, so that both libraries move against the
  benchmark) exists to ask that question on purpose; 1, 2 and 3 KB were not enough to move these
  rows, 21 KB was.
- **One row has not moved and has no explanation**: `mut-write-minify` of `numbers.json`
  (93.3–94.5%) and of `mesh.json` (95.3–96.4%) on the EPYC 9V45 under Linux, in twelve
  placements across two commits and again on four machines at fe02803. Its control, C against
  C, is 99.3–100.1% and 100.4–101.1% on two of those machines
  (`control-fe02803-writers-linux-x86_64-epyc-9v45.txt`), so this one is outside the control spread.
  What is known: the loop is 38 instructions a number against C's 37 with the same jumps, and
  calls the same float writer as `write-minify`, which reads 98.1–98.6% on those machines; the
  difference to C's loop is that it stores the buffer limit to the stack before the call and
  loads it and three other values back afterwards, where C keeps them in callee-saved
  registers and loads one. The same row is 104% on that processor under Windows,
  102% on Zen 4 and 100% and more on Zen 3, the Xeons and the ARM machines. Finding the cause
  needs a Zen 5 machine with performance counters.

The shift experiment was run a third time at commit c40e2aa on all 238 rows (`shift3-*.txt`).
Rows under 98% at all four placements: on five Xeon 6975P-C and one Xeon 8573C only `merge-patch
gsoc-2018.json` (84–92%; its control is 75–77% on the first); on an EPYC 7763 only `build array
append 1M uint` (94.3–96.2%, the benchmark's own loop); on an EPYC 9V74 only `write-pretty
numbers.json` (92.8–96.7%, see below). On the Intel Mac five: `imut-mut-copy` of `canada.json`,
`mesh.json` and `numbers.json` and `merge-patch` of `canada.json` and `numbers.json`, each at
94–98% in the plain build and at 32 bytes and at 87–93% at 16 and 48 bytes. A period of 32 bytes
is the signature of that processor's jump erratum, and in the padded builds of `pad-*.txt` the
same five rows read 98.4–100.3%.

**Windows has only the alignment variants** (the `variants` input; `hand_build` needs a Unix
linker). At c40e2aa on two EPYC 7763 machines that agreed to half a point
(`align-c40e2aa-windows-*.txt`), `write-minify` and `write-escape` of `numbers.json` read
95.6–95.9% in the default build and 102.4–103.7% with `-align-all-functions=5` and `=6`, and of
`mesh.json` 97.2–97.7% against 102.5–103.8%; `read-in-place twitter.json` 95.6–95.9% against
98.5–103.3%. The controls for those rows are 100.0–100.3% there in every build, so a tight
control does not make a row real either: the control compares two copies of yyjson, which sit
next to each other, and says nothing about where TJSON's copy of the same loop landed. In the
default build of the next commit the same rows read 99.8–101.8% on that CPU without any change
to the writer.

**The rows under 98% in every round of the SwiftPM build, by CPU**, and what is known about each:

- **EPYC 7763 under Linux.** `read-pretty numbers.json` 94.1–96.2% on both machines. It moves
  with placement: the same reader built by hand on one machine read 93.4% in the plain build,
  102.0% with TJSON 32 bytes further on and 100.1% with both libraries 2 KB further on
  (`reader-f-linux-x86_64-epyc-7763.txt`), and 99.4–99.8% and 101.5–101.8% on three machines
  of an earlier run (`reader-e-*`); its control is 97.4–97.9%. The reader takes 113% of C's
  jumps on this document (section 10), so there is something to gain here if it is ever
  wanted. `build array append 1M uint` 94.5–95.7% is the benchmark's own loop.
- **EPYC 9V74 under Linux.** `read-pretty numbers.json` 94.3–96.7% and `mesh.json` 97.5–97.8%:
  the same row as on Zen 3; not tried at other placements on this CPU. `mut-merge
  update-center.json` 95.8–96.1%; its control is 96.3–96.5% there. `write-pretty numbers.json`
  97.3–97.6%, see the next entry.
- **`write-pretty numbers.json` on AMD**: 97.2–97.7% on Zen 4 and Zen 5 under Linux (and
  92.8–96.7% at the four shifts of c40e2aa on a Zen 4), 98.8–99.2% on Zen 3 under Windows,
  around 100% on Zen 3 under Linux; 101–110% on every Intel and ARM machine. Its control is
  100.0–100.4% on Zen 5 and 101.8–102.8% on Zen 4, so the row is real, and it has a plain
  cause: for one number the indented writer's loop executes 72 instructions where C's executes
  68, with the same taken jumps (300,078 against 300,108 over the benchmark's passes), and the
  float writer 212 against 210; 2.2% more in all. The four are register moves around the
  computation of the indentation and around the call. `mut-write-pretty` of the same document
  is at 98.1% on Zen 5 and at 103–105% on Zen 3 and Zen 4. Left as it is: the indentation is computed once for
  strings, numbers and containers, and the string and container rows of `write-pretty` are at
  104–117%.
- **EPYC 9V45 under Linux.** `mut-write-minify` of `numbers.json` and `mesh.json`: the
  unexplained row above. `write-pretty numbers.json`: the entry above. `write-fixed
  marine_ik.json` 85.2–91.0% on one of the two machines and 103.5–104.3% on the other.
- **Xeon 6975P-C and 6973P-C.** `merge-patch gsoc-2018.json` 84.2–89.2%; its control is
  74.7–76.7%. `write-escape twitter.json` 95.6–96.4% on all three machines and `write-escape
  apache_builds.json` 97.6–97.9% on one: in the shift experiment at c40e2aa neither stayed under
  98% on any of five machines of that CPU (98.0–99.3% and 97.6–104.6% over the four hand builds
  on the two machines looked at row by row), and the control for the second is 95.7–97.2%.
- **Intel Mac.** `write-pretty mesh.json` 93.6–93.8%, `imut-mut-copy numbers.json` 96.1–97.4%
  and `merge-patch numbers.json` 96.0–97.0% alternate with a period of 32 bytes in the shift
  experiment (94.8, 99.5, 95.3, 100.5% for the first), which is the jump erratum of section
  10. `build object add 200k strn/uint` 92.7–94.0% is the benchmark's own loop and read
  114–115% in the hand builds, where that loop sits elsewhere.
- **Windows.** On one of two EPYC 7763 machines `mut-ptr-get gsoc-2018.json` 88.6–94.5% (a
  linked-list walk, section 10; 110–114% on the other). On the Xeon 8573C
  `mut-write-minify marine_ik.json` 97.2–97.4%.
- **Neoverse-N2, Apple M1, Cobalt 100, Xeon 8370C**: none.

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

- `Core/NumberWriter.swift`, `f64BinToDec`: the first two early exits of the fast path are one
  test. With the first exit on its own the carry of the 128-bit multiply-add was materialised in a
  register (section 10); number-heavy documents wrote at 91–96% of C on Zen 3 and Zen 4, and at
  102–120% after.
- `Core/NumberWriter.swift`, `writeNum`: the sign of an integer is the sign bit masked by the
  subtype bit, as in C, instead of a short-circuit of two tests that compiled to two conditional
  moves. An array of small integers takes a tenth fewer instructions to write.
- `Core/MutableDocument.swift`, `unsafeMutValMutCopy` and `imutCopy`: yyjson's copies of a mutable
  document call themselves once for every value. The copy of one value is now inlined into the
  loop over a container's children and only a container with children makes a call, so a scalar or
  a string costs no call, no return and no eight saved registers. Allocation order is unchanged.
  `imutCopy` also moves short strings with `copyBytes`. The call-per-value form was the same
  instructions as C and ran `mut-mut-copy` anywhere between 72% and 126% of C on a Xeon 6975P-C
  depending on placement (section 10); the new form runs `mut-mut-copy` at 141–147% of C on that
  CPU and 159% on an EPYC 7763, `mut-merge` at 134% and 151%, `mut-imut-copy` at 137% and 155%.
- `Core/MutableDocument.swift`, `unsafeMutValMutCopyChildren`: the value pool's cursor stays in a
  local across the loop and is written back around every call that reads it, before the pool
  grows and on every failure path. With the cursor in the document, each value loaded it right
  after the previous value's store, and on an Apple M1 that store-to-load chain set the pace of
  the whole loop for C and Swift alike (`mut-mut-copy` and `mut-merge` of `canada.json` 89–91% of
  C once the calls were gone; no row of those groups under 98% after).
- `Core/Reader.swift`, `readRoot`: three changes, all found by counting taken jumps (section 10).
  The two-byte match of `": "` after a key carries `_fastPath`. After a string value in an
  object the reader tests for the separator (`",\n"` in the indented reader, `","` in the
  minified one) where the value was read and goes straight to the next key; the minified
  reader does the same after a number in an array. And the shared body is `@_transparent`, so
  that the indented and the minified reader are optimized separately. Before: `read`, `read-in-place` and `read-pretty` of
  indented string-heavy documents at 88–97% of C on Zen 3, Zen 4 and Zen 5 under Linux and
  Windows and on the Intel Mac, at every placement. After: the three groups at 105–113% on
  every x86-64 machine of the last full run, with no row of the string-heavy documents under
  98% in all rounds; the old and the new reader side by side on one machine are in
  `reader-a-*.txt` (four placements each: `read apache_builds.json` 90–94% to 103–105% and
  `read twitter.json` 92–96% to 102–108% on Zen 3, Zen 4 and Zen 5) and `reader-d-*.txt`. Two
  further edits were tried and taken back, and a third was tried and not adopted
  (`reader-e-*.txt`, `reader-f-*.txt`; section 10).
- `Core/StringWriter.swift`, `writeStr`: on AArch64 the scan of four bytes at a time is one
  32-bit load with the bytes taken from the register, and the tail loop runs `while src < end`
  (section 10, indexed loops). `write-escape instruments.json` on an Apple M1 went from 96.5%
  to 98.7% and most `write-escape` rows on a Cobalt 100 gained 3 to 4 points. x86-64 keeps
  yyjson's four byte loads, which measured 2 to 6 points better there on Zen 4 and Zen 5.
- `Core/Primitives.swift`, `CharacterBaseTables`, used by `incrRead` only: the first character
  table is addressed with the character as the base register and the table as the index. With a
  pointer subscript the table is the base, the compiler keeps it in r13 in that function on
  x86-64 Linux and macOS, and 110 table tests there carry a displacement byte that stops an AMD
  processor from fusing them with their jumps (section 10). Six string-heavy rows of the `incr`
  groups read 93–97% of C on Zen 3 before. The string reader takes either form through the
  `CharacterTables` protocol; the other readers keep the pointer subscript.

After the full run at fe02803 the owner's check rejected "inside the control spread" as an
answer for single rows, and every row under 100% was taken up again. What came of it:

- `Core/MutableDocument.swift`, `valMutCopy` and `valMutCopyFlat`: an array of two scalars and a
  longer array without nested values are copied and linked in one pass, where yyjson's copy
  visits every value through its main loop. `imut-mut-copy` and `merge-patch` of the number
  documents were the rows that sat at 91–98% on the Intel Mac and on Zen 4 (`canada.json`,
  `mesh.json`, `numbers.json`). With the change, on eighteen machines: `numbers.json` from
  100–118% to 199–238% on x86-64 Linux, 97% to 145% on the Intel Mac, 156% to 261% on Zen 3
  under Windows, 234% to 608% on the M1; `mesh.json` 100–114% to 140–206%; `canada.json`
  100–102% to 113–137% on x86-64 Linux and 98.5–99.8% to 107–117% on the Intel Mac. The copy
  takes 52–58% of C's instructions and 21–28% of its taken jumps on the two flat documents.
- `Core/Writer.swift`, `writeNumbers` and the four `…WriteNumbers…` functions: the numbers an
  array of four or more values starts with are written in a loop of their own that has the
  float writer inside it. This is what closed the one row the last version of this file called
  unexplained: `mut-write-minify` of `numbers.json` and `mesh.json` on Zen 5 under Linux went
  from 93–96% to 103–104%, `write-pretty numbers.json` from 97–98.5% to 109% there, to 111% on
  Zen 5 under Windows and from 97% to 108% on Zen 3 under Windows. The cause was the one
  suspected: in the main loop the compiler stores and reloads four values around every call of
  the float writer where C keeps them in callee-saved registers, and Zen 5 under the System V
  calling convention is where that showed.
- `Core/Writer.swift`, the four `…Escaping` writers: the two flags that send every string
  through the escaping path (escape Unicode, escape slashes) get specializations of their own,
  chosen once where the flags are read. With one function for both string paths the
  escaping one was the cold side and took the spills after the number loop went in:
  `write-escape` of the string documents had fallen 3 to 7 points on several processors. On
  twenty machines the string rows of `write-escape` rose 3 to 20 points (Windows Zen 3 and Zen
  4 rows that had read 86–97% among them) and its taken jumps went from 95–114% of C to 78–100%.
- `Core/Writer.swift`, the four `…WriteFormattedNumbers…` and four `…WriteLeadingNumbers…`
  functions: with a floating-point format in the write flags the leading numbers of an array
  get a loop too, one that calls the float writer as yyjson does. Before, those documents
  went through the main loop, which reloads the value pointer from the stack after every call
  on x86-64 System V (C keeps it in `rbx`). `write-float` of `numbers.json`, `mesh.json` and
  `canada.json` read 94–99% on Zen 3, Zen 4, Zen 5 and Ice Lake under Linux and 99.5% on the
  Intel Mac. A/B on twenty-one machines, the mean of each kind (`writers-b-*.txt` holds one machine of each
  kind): Zen 3 under Linux `numbers.json`
  94.4% to 101.6%, `mesh.json` 96.4% to 103.3%; Zen 4 98.6% to 102.8% and 98.8% to 103.1%; Zen
  5 97.9% to 99.5% and 98.0% to 99.9%; Intel Mac 99.7% to 103.8% and 99.5% to 103.1%; Zen 3
  under Windows 100.7% to 107.9%. Three ways of reaching the new loops were measured on the
  runners; the notes in `writeLeadingNumbers` and above `numberRunThreshold` say why the one
  with a two-jump function in between stayed (section 10, "A constant can re-lay a loop").
- `Core/NumberWriter.swift`, `writeF64RawInline`: the address of the digit table is taken at
  each use. Held in a local from the first line it did not survive the conversion in the
  middle, so every number paid a store and a load that yyjson, whose table is a global, does
  not have (222 instructions a number on `canada.json` now against yyjson's 223). The same edit
  to the float32 and fixed-notation writers measured 0.5 to 3 points worse on Zen 3, Zen 4 and
  Ice Lake and was taken back there.
- `Core/Pointer.swift`, `ptrMutObjGet`, and `Core/MutableObject.swift`, `mutObjGetn` and
  `mutObjGetnFollowing`: a lookup in a mutable object of 64 or more keys takes the distance
  between its first two keys as a guess for all the others and checks each guess against the
  links (section 10, "A pointer chase is bound by cache lines"). `mut-ptr-get gsoc-2018.json`,
  85–100% on Zen 3 under Windows with a time that was bimodal between runs of one binary, reads
  204–213% there and 182–458% on every machine; `mut-merge gsoc-2018.json` (98–99% on the Xeon
  6975P-C) reads 162–346%, `mut-merge update-center.json` (96–98% on Zen 3 and Zen 4)
  135–154%.
- `Core/Pointer.swift`, `ptrMutObjGet`: `@_transparent`. It was marked `@inline(__always)` and
  the compiler left it a function of its own all the same, which both lookups called with six
  registers saved and restored for every token of a pointer (section 10, "`@inline(__always)`
  is a request"). `mut-ptr-get canada.json` read 94–95% in the default build on all nine Xeon
  6975P-C machines of two runs and 96.5–97.7% at the best of five placements on six of them,
  and 94.7–94.8% on a Xeon 8573C and a Xeon 8370C; 94.6 million instructions against yyjson's
  93.4 million and 9.49 million taken jumps against 8.44 million. `nm` on the benchmark shows no
  such symbol now.
- `Core/Pointer.swift`, `ptrMutWalk`: a walk of eight or more steps through a mutable array
  whose elements are not single values takes the distance from the first element to the second
  as a guess for the rest, as the object lookup does. The guess of `val + 1` that was there
  fails at once for an array of arrays or of objects.

- `Core/Writer.swift`, the number case of `writeRootContainer`, and `Core/NumberWriter.swift`,
  `writeNumCarrying` and `writeF64RawCarrying`: on x86-64 Linux the mutable minifying writer
  passes the value pointer to the float writer and gets it back. `canada.json` is arrays of
  two numbers, too short for the number loops, and `mut-write-minify canada.json` read
  97.1–97.9% on the EPYC 9V45 under Linux in eighteen of nineteen rounds on three machines
  (four builds of 75e616d on two of them, the default build of the A/B on the third). The cause is in section 10 ("Which value waits
  on a load"). A/B on eleven Linux machines and two Intel Macs (`writers-c-*.txt`, three rounds): on the EPYC 9V45
  99.5–100.6% with the change; on three EPYC 9V74 101.4% to 103.5%; on three EPYC 7763, two
  Xeon 8573C and two Xeon 6975P-C within a point (101.0%, 104.7%, 103.4%). The loop is laid
  out differently with it and takes 77–90% of yyjson's jumps on the string documents where it
  took 45–62% (`gsoc-2018.json` 93% where it took 77%); on the Linux machines those rows moved between 9 points down and 10 up and
  none is under 108%. On the Intel Mac (i7-8700B, two machines that agreed to a point, three rounds) the same
  change took `canada.json` from 102.1% to 103.0% and the string documents 13 to 33 points
  down, the same in every round (`apache_builds.json` 187% to 153%, `twitter.json` 136% to
  122%, TJSON itself 15–18% slower), so it is compiled for Linux only: `#if arch(x86_64) &&
  os(Linux)`. c5d7339 had it for every System V target; the Linux code of the two is the same
  instruction for instruction.
- `Core/Writer.swift`, the same number case: the escaping minifying writer (`write-escape`)
  does the same exchange on x86-64 Linux and macOS. `write-escape canada.json` was the one
  row of the library under 100% in every build on a Zen 5 machine and on an Intel Mac, with
  the cause above. In all four writers the exchange had read 100.5% on the EPYC 9V45 and
  97.1–97.3% on three EPYC 7763 (`writers-c-*`), and that is why it was first left out.
  Measured again in this writer alone, at three placements each (the SwiftPM build and
  `-align-all-functions=5` and `=6`, three rounds, `writers-d-*.txt`):

  | CPU (machines) | without, at the three placements | with |
  | --- | --- | --- |
  | EPYC 9V45, Zen 5 (2) | 98.5–98.9%, 98.4–99.1%, 98.4–98.7% | 100.7–101.0%, 99.6–100.5%, 98.8–99.6% |
  | EPYC 9V74, Zen 4 (4) | 98.5–100.3%, 100.8–101.5%, 100.5–101.6% | 101.1–102.1%, 102.1–102.7%, 101.6–102.5% |
  | EPYC 7763, Zen 3 (2) | 99.8–100.1%, 99.6–100.1%, 104.1–107.1% | 99.1–99.4%, 97.2–98.0%, 101.4–101.8% |
  | Xeon 6975P-C (8) | 102.2–103.5%, 102.3–103.4%, 101.9–103.0% | 102.5–103.6%, 102.7–103.7%, 102.0–103.0% |
  | i7-8700B, macOS (1) | 97.6–98.4%, 97.9–98.4%, 96.8–97.6% | 99.5–100.0%, 100.7–101.6%, 99.3–99.5% |

  A second Intel Mac ran at two thirds of its speed for half of the job, its control at 82%,
  and agrees with the first where it was steady (97.3–98.9% without and 99.0–99.6% with, at
  the placements it measured steadily). So the exchange is worth two points on Zen 5, Zen 4
  and Coffee Lake at every placement and costs Zen 3 one to three: there the row is now
  under 100% in the default build and above it in another, where before it was at 100% in
  the default build. No other row of `write-escape` moved by more than its spread between
  placements. The Linux code is the flagged build's, byte for byte. Not done in the mutable
  escaping writer on macOS, which was not measured, nor in the indented writers, where it
  did nothing for `write-pretty` (`writers-c-*`).
- `Core/Reader.swift`, the separator after an array value in the indented reader: five more
  forms measured, none adopted, and with them the cause of the one row of the reader that
  was under 100% in every build on a processor, `read-pretty numbers.json` on Zen 4 under
  Linux. Per number of that document the reader executes 208 instructions and takes 12
  jumps, yyjson 230 and 10 (`linuxprof/cycle.py` on a trace of each): the `",\n"` match of
  the array-value-end state is laid out as the taken side of its branch and jumps on from
  there. The forms, each under a compile flag beside the reader as it is, at two placements
  (the SwiftPM build and `-align-all-functions=5`), three rounds, on every system
  (`reader-g-*`, `reader-h-*`, and thirteen EPYC 9V74 found with `require_cpu` in
  `reader-h-zen4-*`):

  | Form | per indented number | per number of an array written on one line |
  | --- | --- | --- |
  | the reader as it is | 208 instructions, 12 taken jumps | 154, 10 |
  | A: the `",\n"` test repeated where the number was read (the edit of `reader-e` again) | 183, 11 | 153, 14 |
  | B: that test and the single comma there | 184, 12 | |
  | C: B with the first test marked likely (scored, not run) | 184, 11 | |
  | D: `_fastPath` on the `",\n"` test of the state (the hint of `reader-f` again) | 207, 11 | 154, 12 |
  | E: `_fastPath` on that test and on the single comma | 207, 11 | 151, 11 |

  A, B and C also cost every string 2 to 3.6 points of yyjson's instructions in the
  indented reader (`twitter.json` 86.9% to 89.6%, `instruments.json` 75.4% to 79.0%): with
  one more edge into the head of the loop the compiler keeps the cursor of the values on
  the stack around the string scan. D and E add no edge and leave those counts alone.

  What the runners said, as the best round of each machine in the SwiftPM build and with
  `-align-all-functions=5`:

  | Form | `read-pretty numbers.json` on Zen 4 | rows it puts under 100% at both placements |
  | --- | --- | --- |
  | as it is | 97.4–101.7% and 97.1–102.0% on seventeen machines, under 100% at both on eight | none other |
  | A | 101.7% and 101.0% on one | `read` and `read-in-place` of `marine_ik.json` on all six Xeon 6975P-C (97.2–98.3%) and the Xeon 8573C (98.0–98.3%) |
  | B | 98.5% and 99.0% on one | on the Intel Mac `read-pretty` of `mesh.json` 92.1% and `numbers.json` 94.7% in the SwiftPM build |
  | D | 101.3–104.5% and 100.9–105.9% on all seventeen | `read-pretty canada.json` on all seventeen Zen 4 (98.4–99.4%), all three Zen 3 (97.7–99.2%) and all four Xeon 6975P-C (96.3–97.5%); on those four also `read-pretty marine_ik.json` 95.6–96.7%, `read-pretty random.json` 98.1–99.7% and `read` and `read-in-place` of `marine_ik.json` 98.3–99.1%; on the Intel Mac `read-pretty` of `mesh.json` 95.8% and 99.5% and of `numbers.json` 98.0% and 99.4% |
  | E | 101.5–105.9% and 101.8–104.5% on all seventeen | `read-pretty marine_ik.json` on all four Xeon 6975P-C (97.2–98.6%, from 100.5–101.7%); `read-pretty numbers.json` on one of three Zen 3 (99.5–100.3% and 99.1–101.7% on the three, from 103.9–105.0%) |

  So the row is that one taken jump: D and E change nothing else on the path of a number
  (207 instructions against 208) and lift it by four points in the mean of thirteen
  machines and above 100% on every one of seventeen at both placements. And each form that
  takes the jump away lays the rest of the state out differently and puts another row
  under 100% on the Xeon 6975P-C, which is two runners in three, by as much as Zen 4 loses
  now or by more. E is the nearest miss: one row on one processor, where the reader as it
  is has one row on another. E also moved rows that stay above 100%, in the mean of the
  machines' best rounds: on Zen 4 `read numbers.json` 105.6% to 113.7% and `read-minified
  apache_builds.json` 108.5% to 105.4%, on the Xeon 6975P-C `read citm_catalog.json` 107.9%
  to 101.4% and `read random.json` 101.1% to 107.6%, on the M1 `read instruments.json`
  117.9% to 105.2%. The reader stayed as it was (until the entry on it further down); a build of it had the code it had before
  the flags went in and came out.
- `Core/Writer.swift` and `Core/StringWriter.swift`, the indentation before a number in the
  indented writers: sixteen bytes of indentation or more are written sixteen at a time and
  exactly as wide as they are (`writeIndentExact`), where yyjson, and this port until now,
  stores four bytes for every level. `write-pretty canada.json` was the one row of the
  library under 100% in every build on Zen 3: 97.9–98.3% in the default build on ten EPYC
  7763, 99.5–100.1% in the best other build, under 100% in all four on three of the ten, and
  about a point behind yyjson's control copy. Its numbers sit under seven levels,
  twenty-eight spaces each. Three forms were measured before the fourth was taken
  (`indent-a-*`, `indent-b-*`, `indent-c-*`), and what each lost is the lesson:

  - Stores of sixteen or of eight bytes that run past the end of the indentation were slower
    than the loop they replaced on every number document on the development machine
    (`write-pretty numbers.json` 115% to 103%, `mesh.json` 116% to 99%, three forms, the
    same loss in each). The bytes past the indentation are where the number is written next.
  - The exact stores behind a test of the width, at both places that write a number:
    `canada.json` 102.6–107.5% on three EPYC 7763, but every number under shallow
    indentation took one more jump (`numbers.json` from 77.8% of yyjson's taken jumps to
    88.9%, `mesh.json` from 74.6% to 90.6%) and `write-pretty numbers.json` fell from
    101.6–104.2% to 95.4–97.4% on an EPYC 9V74 at both placements measured.
  - The same with the level tested first and the stores out of line: no more jumps on any
    document, fewer instructions on `numbers.json` (89.2% of yyjson's to 84.9%), and still
    `write-pretty numbers.json` read 95.4–101.0% at four placements on five EPYC 9V74, where
    it had read 100.9–108.8%, and 106.2–107.2% on two Neoverse-N2, where it had read
    110.1–110.6%. With the level known to be under four the compiler made other code for
    shallow indentation, and that code is the slower one on those two processors.

  What was taken leaves shallow indentation alone. The number loops `writeNumbersPretty` and
  `mutWriteNumbersPretty` are the instructions they were (`tools/samecode.py`); the two
  functions that choose a loop send indentation of sixteen bytes or more to a second copy
  of it, which calls `writeIndentExact`; and the number case of the main loop, which writes
  the arrays of two numbers, tests the level first and has the exact stores out of line.
  `numbers.json` executes the instructions and the jumps it did, `mesh.json` a few fewer
  (88.8% of yyjson's instructions and 72.5% of its taken jumps, from 89.2% and 74.6%),
  `canada.json` 90.1% of yyjson's instructions and 71.9% of its taken jumps (from 97.1% and
  97.8%) and `marine_ik.json` 80.6% and 53.2% (from 94.3% and 78.6%). With and without, on
  one machine in one job, four placements each (the SwiftPM build, `-align-all-functions=5`
  and `=6`, `-align-all-nofallthru-blocks=5`), two rounds (`indent-c-*.txt`); the ranges are
  over machines and rounds, the SwiftPM build first and the other three together:

  | CPU (machines) | `write-pretty canada.json` before | after |
  | --- | --- | --- |
  | EPYC 7763, Zen 3 (3) | 97.8–98.0%; 98.3–100.0% | 102.1–103.7%; 102.0–105.7% |
  | EPYC 9V74, Zen 4 (2) | 102.3–102.7%; 99.9–102.6% | 110.4–110.8%; 108.8–111.2% |
  | EPYC 9V45, Zen 5 (1) | 105.0–105.6%; 104.3–105.1% | 111.4–111.6%; 110.6–111.4% |
  | Xeon 6975P-C (7) | 104.4–105.0%; 104.7–105.6% | 108.6–109.5%; 109.0–110.6% |
  | Xeon 8573C (1) | 103.6–104.0%; 103.8–104.4% | 109.7%; 109.5–110.1% |
  | Neoverse-N2 (1) | 104.0–104.2%; 104.8–106.7% | 110.8%; 114.0–115.4% |
  | Neoverse-V3 (1) | 111.0–111.1%; 111.0–112.4% | 115.7–116.0%; 115.4–117.1% |
  | Apple M1 (1) | 97.5–100.4%; 101.0–102.2% | 107.6%; 104.5–109.5% |
  | i7-8700B, macOS (2) | 97.1–105.7%; 97.4–103.1% | 103.6–105.8%; 100.5–106.9% |
  | EPYC 7763, Windows (2) | 99.0–100.6%; 98.0–100.6% | 102.5–103.8%; 102.2–105.4% |
  | EPYC 9V74, Windows (1) | 101.1–101.2%; 101.4–103.6% | 103.9%; 103.9–105.2% |
  | Cobalt 100, Windows (2; two other placements) | 101.4–118.7%; 90.4–121.0% | 104.1–104.9%; 104.3–113.6% |

  `write-pretty marine_ik.json` gained 11 to 17 points at every placement on the x86-64 and
  Neoverse machines under Linux and 5 to 11 on the Macs and under Windows, and
  `mut-write-pretty` of the two documents about what `write-pretty` gained
  (`canada.json` on the EPYC 7763 from 98.6–100.0% in the SwiftPM build to 104.6–105.0%).
  Under Linux and on the M1 `numbers.json` and `mesh.json` read what they read before at
  every placement in both groups, within a point and a half. Their loop is the same
  instructions, and where it lands still counts: `write-pretty numbers.json` moved at one
  placement of four on the EPYC 7763 under Windows (106.6–106.8% to 100.2–100.6% with
  `-align-all-functions=5`, 105.3–105.7% to 106.9–107.6% in the SwiftPM build) and on the
  Intel Macs (123.3–124.2% to 114.7–114.9% in the SwiftPM build, 113.9–114.6% before and
  after in the other three). No row of the two groups fails the rule of section 5 with the
  change on any of these twenty-two machines (`tools/abrule.py`); without it
  `write-pretty canada.json` failed it on two of the three EPYC 7763. The other rows move
  as they do whenever these functions move: in the SwiftPM build `write-pretty twitter.json`
  went from 107–109% to 124–125% on the EPYC 7763 and `write-pretty random.json` on the
  Neoverse-V3 from 133.5% to 125.7%, and both execute the instructions and jumps they did
  to within half a point of yyjson's. The strings, the literals and the containers keep the
  loop of four bytes a level: with the exact stores at all seven places that indent, the
  string documents lost 10 to 30 points on the development machine (`write-pretty
  apache_builds.json` 140% to 110%), and no row needed it.
- `Core/Reader.swift`, the separator after an array value once more, and this time adopted:
  both tests of the array-value-end state, the `",\n"` and the single comma, are marked
  likely in the indented reader and neither in the minified one (`pretty ? _fastPath(c ==
  0x2C) : c == 0x2C`; the in-function note says why). This is form E of the entry above
  kept out of `readRootMinify`, which is the same function as before, instruction for
  instruction (`tools/samecode.py`); form E had marked the comma in both readers and moved
  rows of the minified one six points in both directions. Per number of an indented array
  the reader now takes 11 jumps where it took 12 and yyjson takes 10. In taken jumps, as a
  percentage of yyjson's over the indented documents (`linuxprof/jumpboard.sh`):
  `numbers.json` 113.0 to 103.5, `mesh.json` 118.0 to 109.4, `marine_ik.json` 105.8 to
  104.4, `apache_builds.json` 104.1 to 102.3; `canada.json` 110.0 to 113.8,
  `update-center.json` 101.0 to 105.0, `gsoc-2018.json` 100.8 to 102.4, and the other five
  up by 0.4 to 1.2. The instructions are within 0.8 points of what they were except
  `canada.json` (83.9% to 85.9%) and `update-center.json` (86.1% to 87.2%). So it is a
  trade in the counts as well: the paths that do not end in `",\n"` pay for the one that
  does.

  What decided it was the rule of section 5 applied to both forms at four placements, which
  form E never had (it was measured at two): the SwiftPM build, `-align-all-functions=5`,
  `=6` and `-align-all-nofallthru-blocks=5`, each with and without the marks under a flag,
  three rounds of `read-pretty` and its control, on thirty-six machines (`reader-i-*`;
  `reader-i-rule.txt` is the output of `tools/abrule.py`). With the marks no row is under
  100% in every build on any machine. Without them `read-pretty numbers.json` is, on one
  of the six EPYC 9V74 of this run (and on three of six in the full run at 2f84692, section
  5, "Earlier runs"). The best round of the SwiftPM build, as the range over the machines
  of each kind, without and with:

  | CPU (machines) | `numbers.json` | `mesh.json` | `marine_ik.json` | `canada.json` | `citm_catalog.json` |
  | --- | --- | --- | --- | --- | --- |
  | EPYC 9V74, Zen 4 (6) | 99.0–100.5, 100.3–103.0 | 101.4–103.5, 104.6–106.2 | 110.2–121.0, 120.8–122.7 | 104.6–105.0, 102.3–103.3 | 105.9–106.5, 105.6–106.5 |
  | EPYC 7763, Zen 3 (4) | 104.4–105.1, 98.8–100.8 | 98.4–99.6, 106.7–108.2 | 114.8–121.2, 122.0–123.0 | 106.0–106.4, 104.9–105.5 | 111.7–112.5, 110.6–111.2 |
  | EPYC 9V45, Zen 5 (1) | 101.6, 106.8 | 108.0, 109.2 | 128.5, 128.3 | 107.9, 107.4 | 112.1, 112.2 |
  | Xeon 6975P-C (13) | 104.2–105.1, 104.9–105.8 | 103.4–104.2, 102.9–103.6 | 100.5–101.3, 97.4–98.5 | 100.9–102.0, 98.9–100.5 | 107.0–108.5, 100.0–101.7 |
  | Neoverse-N2 (3) | 113.3–113.5, 115.0–115.1 | 115.1–115.3, 116.9–117.0 | 120.9–121.7, 120.0–121.0 | 118.6–119.0, 117.2–117.4 | 128.4–128.9, 125.4–126.0 |
  | Apple M1 (1) | 107.8, 113.9 | 111.1, 111.8 | 109.3, 113.5 | 106.2, 104.8 | 109.0, 108.2 |
  | i7-8700B, macOS (2) | 103.4–103.5, 102.2 | 98.5–98.8, 100.8–100.9 | 104.5–104.9, 105.5–118.0 | 103.5–105.4, 104.5–118.7 | 111.5–111.8, 115.1–132.8 |
  | EPYC 7763, Windows (3) | 104.1–104.4, 107.0–107.3 | 107.0–108.1, 109.4–111.0 | 114.5–115.2, 115.0–116.1 | 108.6–108.9, 105.6–107.3 | 106.8–107.5, 107.6–108.9 |
  | Cobalt 100, Windows (2) | 111.7–114.9, 115.0–115.4 | 116.1–116.2, 116.5 | 111.7–112.0, 111.5–112.0 | 111.0, 110.2–110.4 | 128.1–128.4, 126.8–126.9 |

  What it costs is in the table: on the Xeon 6975P-C the SwiftPM build loses three points
  on `marine_ik.json`, which is now under 100% there and at 100% or more in another build
  on every one of the thirteen, and seven on `citm_catalog.json`; on Zen 3 `numbers.json`
  loses five and `mesh.json` gains eight; the string documents lose one to three and a half
  points on the Neoverse-N2, where they read 118% and more. On the Intel Macs most rows
  gained 7 to 16 points in the SwiftPM build, which is these functions landing elsewhere
  (section 10, the Skylake jump erratum) and not the marks. One Xeon 6973P-C under Windows
  is in the run too (`reader-i-rule.txt`).
- Not adopted, for the record: a `_fastPath` in `mutVal` (the pool's fast path of
  `MutableDocument`) left the taken jumps of the `build object add` loop as they were; the
  cause of that row is where the closure sits (section 5).

- `Core/MutableArray.swift`, `mutArrRemoveFirst`: on arm64 outside Apple platforms the low byte
  of the array's tag is read back from memory after the store to the list. `build
  prepend+remove_first 200k` read 98.2–99.8% on the Cobalt 100 (Neoverse-N2) under Windows in
  every build of 75e616d and of 106ed83, on six machines. What was found, in order. The two
  closures on that machine (`prepend-windows-arm64.txt`; the benchmark's private functions
  have no symbols in a Windows object file, so the `object` job of `ci-prof.sh` prints the
  file whole and the loops are found by their relocations) execute 28 and 28 instructions a
  prepend and 13 against yyjson's 15 a removal. With the two closures in each other's slot
  the Swift one was still the slower (`remove-c-*`). With the removals left out the row read
  100%, 1.15 against 1.15 ns (`remove-b-*`), so the difference was in the loop that is two
  instructions shorter. The two that yyjson's loop has more are a load of the tag's low byte
  and an `orr`: clang does not assume strict aliasing for Windows targets, so it reads the
  tag back after the store to the list. On x86-64 Linux the C loop has no such load and the
  two loops are the same instructions. With that load in the Swift loop (`remove-a-*`, four
  rounds a build): Cobalt 100 under Windows 98.0–99.3% to 99.6–100.6% on two machines,
  Neoverse-N2 under Linux 100.8% to 102.2% on two, Cobalt 200 under Windows 100.6% to 100.8%,
  Apple M1 100.2% to 99.4%; on x86-64 the row lost 35 points on Zen 3 and 39 on Zen 5 under
  Linux, 24 on Zen 4 under Windows, 13 on the Xeon 6975P-C, 9 on the Xeon 8370C, 2 on the
  Intel Mac and nothing on a Xeon 8573C under Windows. So it is compiled for arm64 Linux and
  Windows and nowhere else, and the x86-64 Linux benchmark is byte for byte the one of 106ed83.
  Why the load helps on a Neoverse-N2 is not known. Without it the length is carried in a
  register and only the list pointers go through memory.

Tried on the runners and not adopted:

- A small function for arrays of two or three numbers (`canada.json` 101% to 98.5% on Zen 4
  and the Xeon 8573C although it took 43% fewer jumps), and, later, sending arrays of two or
  three numbers to the number loops (`NT2`) or to the loops that call the float writer
  (`NT2F`): both leave every other document's counts as they are and take 2 to 8% more
  instructions on `canada.json`, and on the Granite Rapids container `write-minify
  canada.json` fell from 104% to 92% and 98%.
- Telling the compiler that a float flag other than a precision is the float32 flag, and
  moving the trailing-zero loop of the fixed writer out of line (each restores the jump count
  of the float-flag path and measured ±1–2 points both ways on nineteen machines).
- Passing the value pointer through the float writer in all four main loops (`CV1`), which is
  what the mutable minifying writer now does alone. Measured twice. The first time: 2 to 3
  points up on `canada.json` on Zen 4 under Linux and the Intel Mac, 2 to 5 points down on
  `write-pretty marine_ik.json` on four x86-64 System V processors, and 0 to 3.5 points down
  on the ARM and Windows runners. The second time (`writers-c-*.txt`): `write-escape
  canada.json` 99.1% to 100.5% on the EPYC 9V45 and 100.1% to 102.2% on the EPYC 9V74, and
  101.1% to 97.3–97.6% on three EPYC 7763; `write-pretty canada.json` on those three 98.3–98.6%
  to 97.1–98.1%. It moves the row that is under 100% from one processor to another.
- The same exchange with the float writer loading the number itself (`MV2`): the same layout
  and the same counts as the adopted form, and a few instructions more on `canada.json`.
- Testing the value for nil before the array in `mutArrPrepend` (`PV1`), meant to take a
  taken jump out of a prepend on arm64; on x86-64 it takes an instruction out (callgrind, the
  closure: 54.0 against 56.4 million). No change on the Cobalt 100 it was aimed at (98.4–99.7%
  and 97.7–98.8% on one machine, 98.0–99.0% and 98.4–99.1% on the other), within a point on
  five other machines and 2 points up on a Zen 5 and on two EPYC 7763 under Windows.
- `-align-loops=32` and `=64` on the Cobalt 100: `build prepend+remove_first 200k`
  98.4–99.2%, 98.2–98.7% and 98.0–99.0%.

Harness, benchmark and CI:

- `tjson-diff` lists files without `FileManager.enumerator`, refuses an empty directory, and runs on
  a large stack on Windows.
- `tjson-bench`: the `mean` column, the control groups (the two for the mutable writers were
  added last), a prefix ending in `=` to run one group alone, group selection by name for the mutable
  groups, and a key length for the object benchmarks that the optimizer cannot see. With a
  compile-time key length the C side was specialised differently on each platform and the 8-key
  lookup row swung between 72% and 404% for reasons that had nothing to do with either library.
- `tjson-bench` allocates every document that the timed code walks at the same offset from a
  page boundary on both sides (`Placement.swift`; `TJSON_BENCH_PLACE` and the `placements`
  input of the Bench workflow change the offset). Left to malloc, the two sides' documents
  landed 16 bytes apart within a cache line on the Xeon 6975P-C and `merge-patch
  gsoc-2018.json` read 84–89% there while two copies of yyjson read 75–77% against each
  other; with equal placement the control is 98.7–103.4% and the row 105–115%.
- `control-ptr-get` and `control-mut-ptr-get` were added; `control-*` groups now run with
  the filter `all control` in one job with the rows they belong to.
- All temporary probes listed in the previous version of this file are gone.
- `tjson-bench` calls both closures of a race through one copy each (2466e86). `race` hands
  them to `timed` through `opaque`, a function compiled without optimization that returns its
  argument, so the optimizer can neither specialize the timing loop for a closure nor inline one
  into it. Before, the timing function existed once for each pair of closures, with yyjson's
  closure inlined at each of the three places that call it (the warm-up and the two that are
  timed) wherever the timed work is inline code, and TJSON's left as one function; the control
  groups had both sides inlined. `Measurement` keeps the best time from each of the two timed
  places and `TJSON_BENCH_SITES=1` prints them; `-DTJSON_BENCH_SPECIALIZED_RACE` builds the
  earlier form. What it showed is in section 5 (`race-copies-2466e86-linux-x86_64.txt`).
- `tools/hand-build.sh` takes `blocksF-LO-HI` (c5bf57c), which starts chosen basic blocks of
  one function on 16-byte boundaries (section 9); `tools/rowsum.py` summarizes one or more rows
  over a set of job logs, a line for each kind of processor and build.
- The two workflows of sections 4 and 5.
- `Benchmarks/Scratch/audit/` was regenerated against the current sources.

- `Core/Reader.swift`, the white space before a closing bracket in the indented reader
  (86279de). yyjson's indented reader steps over indentation two spaces at a time before
  a value and one byte at a time everywhere else, which includes the line break and the
  indentation before every `]` and `}`. TJSON's did the same. It now takes the line break
  and then the spaces in pairs there too (`skipSpacePairs`, then the byte loop for whatever
  is left); the minified reader keeps the byte loop, and the in-function note says why the
  two differ. What is skipped is the same white space, so the documents accepted and the
  values read are the same; `whiteSpaceBeforeClosingBrackets` in `ReadingTests.swift` reads
  arrays and objects with eighteen kinds of gap before the bracket. It came out of the row
  `read-pretty canada.json` on the Xeon 6973P-C under Windows (section 5, "Latest
  numbers"): `probe-pretty` put the loss in the brackets and the indentation of a document
  that is not in the cache, the same probe with glibc copying with non-temporal stores
  showed it on the Xeon of the development machine under Linux (the document with every
  number replaced by `1` at 80.8–100.6% of yyjson), and there the change moved that
  document to 105.4–108.0% and indented `canada.json` from 94.6–100.9% to 127.3–129.4%.
  Skipping four spaces at a time before a value was tried first and lost on `mesh.json`,
  `numbers.json` and `canada.json`; making the copy of the input in pieces changed nothing.

- `Core/Reader.swift` and `Core/StringReader.swift`, documents of long strings (9acce1e).
  yyjson's string reader tests one byte at a time through the character table, sixteen
  tests to a block. A document of 256 KB or more whose first 4 KB hold strings of 48 bytes
  or more on average (`startsWithLongStrings`: quotes and backslashes found eight bytes at
  a time, at most 64 strings counted) is now read by `readRootMinifyLongStrings` or
  `readRootPrettyLongStrings`. They are `readRoot` again with `longStrings` true, which
  reaches `readStrOpt` as `wordwise`: after a block of sixteen plain bytes the string
  reader loads eight bytes at a time and tests them with five operations
  (`wordAsciiStops` in `Core/Primitives.swift`, which flags a byte under 0x20, a `"`, a `\`
  and a byte of 0x80 or more; the lowest flagged byte is exact, the ones above it may not
  be), up to the first byte that is not plain or to fewer than eight bytes before the end
  of the input. While it is moving a string down after an escape it does the same and
  stores each word, and the byte tests then move what is left, with yyjson's habit of
  moving an even number of bytes, so an in-place read leaves the caller's buffer as yyjson
  does. `readDocument` chooses, as yyjson chooses between its two readers by the two bytes
  after the first bracket, and the in-function note there says why there are two pairs.
  Of the benchmark's documents only `gsoc-2018.json` takes the second pair (its strings
  average 82 bytes in the first 4 KB; the others 8 to 21).
  **Why a second pair and not the loop in the readers there were.** Four forms of the loop
  inside the existing readers were measured on the runners or locally, and each cost
  documents that never reach it:
  - e593bf5, the loop out of line (`skipPlainWords`, `copyPlainWords`), called after
    sixteen plain bytes, in every reader. Locally `gsoc-2018.json` 131–140% in all six
    reader rows; on a Xeon 6973P-C under Windows the six rows at 111–148%. And
    `incr-whole` and `incr-64k citm_catalog.json` at 77–78% on seven Neoverse-N2, 67–69% on
    a Neoverse-V3, 79–81% on five Cobalt 100 and 85–89% on the M1, from 119–120%, in every
    build; `read` and `read-in-place apache_builds.json` at 90–93% in every build on an
    EPYC 9V45 under Windows.
  - c0bed10, the same loops in the readers of a whole document only, the skipping one
    after 48 plain bytes. `gsoc-2018.json` gained 28–40 points on five Cobalt 100, nine
    Xeon 6975P-C and six EPYC 9V74; the four `apache_builds.json` read rows were under
    100% in every build on all six EPYC 9V74 under Linux (93.0–99.3%), on both EPYC 9V45
    under Windows and on three of five EPYC 7763, and `instruments.json` and
    `citm_catalog.json`, which have no string of 48 bytes, lost 7 to 12 points on the
    EPYC 9V74.
  - Locally only: the call hinted as unlikely; and the rest of a string of 48 or 96
    bytes handed to an out-of-line copy of the string reader.
  The cause is the same in all of them, and `tools/stacktraffic.py` shows it without a
  runner: with a call in the string loop, or beside it, the compiler keeps less of the
  reader's state in registers. On `instruments.json` the indented reader executes
  561,005 loads and stores of its frame in the build of 86279de (5.1% of its
  instructions) and 1,292,208 in the build of c0bed10 (11.3%); on `apache_builds.json`
  216,611 and 593,484. The pointer to the value being written is one of the things that
  moves from `r13` to the frame. No form kept the counts on every document, and the ones
  that kept them on one reader raised them on the other. With the second pair the first
  pair, `readRootSingle`, `incrRead`, `incrReadRootValue` and `incrResumeStr` are, instruction for
  instruction, what 86279de compiles to on Linux x86_64 (objdump of the two builds with
  addresses removed: 0 lines differ of 6,525, 6,650, 2,284, 6,004, 2,323 and 806), and the
  counts are 561,581 and 217,187.
  **What the second pair does on the other documents**, read through it with the testing
  switch, locally, best of two runs in the default build: `apache_builds.json` 117–123%,
  `github_events.json` 130–143%, `update-center.json` 122–125%, `twitter.json` 107–118%,
  `instruments.json` 105–125%, `citm_catalog.json` 104–118%, `random.json` 99–109%, and
  the documents of numbers within a few points of the first pair. On the runners
  (run 47935448579 at 622a504, the four read groups, two rounds: the SwiftPM build beside
  a build with `TJSON_BENCH_EXTRA` run with `TJSON_BENCH_LONG_STRINGS=1`, so the second
  build differs in placement as well as in the reader; twelve machines of eight kinds, the
  two Macs missing because `ExtraBench.swift` did not compile there, which the commit
  after fixes) the second pair is not a reader for every document. Median of the second
  build less median of the first, in points, lowest and highest of the four rows:

  | CPU (machines) | `gsoc-2018` | `github_events` | `update-center` | `apache_builds` | `twitter` | `citm_catalog` | `instruments` | `random` |
  | --- | --- | --- | --- | --- | --- | --- | --- | --- |
  | EPYC 9V74, Linux (1) | −2.1 to −0.6 | +5.9 to +7.5 | +3.9 to +6.1 | −2.5 to −0.2 | −3.8 to −1.8 | −13.8 to −0.6 | −20.1 to −5.9 | −7.5 to +1.1 |
  | Xeon 6975P-C, Linux (3) | −0.5 to 0.0 | +26.2 to +30.9 | +17.6 to +19.3 | +10.5 to +16.3 | +4.1 to +7.5 | −4.6 to −2.1 | −4.5 to −1.2 | −2.1 to +5.7 |
  | Neoverse-V3, Linux (2) | −0.8 to +3.8 | +13.0 to +21.1 | +6.2 to +11.1 | −5.0 to +7.1 | −11.5 to −6.8 | −6.4 to −0.4 | −11.9 to −9.3 | −5.6 to +0.1 |
  | EPYC 7763, Windows (2) | −1.0 to +0.5 | +30.1 to +31.6 | +6.9 to +15.1 | +16.5 to +21.3 | −2.2 to +6.4 | −5.6 to −3.2 | −14.0 to +1.4 | −1.3 to −0.5 |
  | EPYC 9V74, Windows (1) | −1.8 to +0.2 | +13.0 to +16.9 | +3.2 to +9.5 | +0.4 to +5.1 | −2.2 to +4.9 | −5.1 to +1.2 | −16.9 to +0.7 | −2.5 to −0.5 |
  | Xeon 6973P-C, Windows (1) | +1.7 to +9.2 | +35.0 to +36.5 | +11.4 to +21.3 | +16.2 to +21.0 | +1.5 to +9.7 | −5.3 to +1.3 | −5.5 to +7.4 | −1.0 to +3.8 |
  | Cobalt 200, Windows (1) | −1.9 to +0.7 | +13.4 to +19.4 | −11.2 to +5.7 | −6.1 to +4.3 | −9.5 to −8.6 | −3.8 to −1.7 | −16.5 to −12.0 | −11.1 to −2.3 |

  With every document through the second pair the EPYC 9V74 under Linux reads `read` and
  `read-in-place random.json` at 94.6–95.3% in both rounds and `read-minified` of
  `instruments.json`, `citm_catalog.json`, `random.json` and `twitter.json` at 87.2–99.3%,
  all of which the first pair reads at 100.0% or more beside them; under Windows the two
  EPYC kinds and the Xeon 6973P-C read rows of `numbers.json`, `mesh.json` and
  `canada.json` at 93.0–99.9% in that build, documents with almost no strings, which is
  the placement of the larger build or of the second pair's number paths and was not
  separated. So the choice stays with long strings. `github_events.json` is the one
  document that gains on every kind, 6 to 37 points; it is 65 KB, a quarter of what
  `readDocument` asks for before it runs the test, and its strings average 19.7 bytes in
  the first 4 KB, half of them keys, where those of `twitter.json`, which loses on four
  of the seven kinds, average 21.0: the test as it stands cannot tell the two apart
  (section 7).
  **The incremental reader is unchanged at 9acce1e**, and the next entry gives it a copy.
  `plainRunsInDocumentsOfLongStrings` in `ReadingTests.swift` reads runs of 0 to 90 plain
  bytes before eight kinds of stop, with and without an escape before them, with control
  characters and without the closing quote, inside minified and indented documents that
  take the second pair; it fails when either constant of the word test is changed.
  `plainRunsOfEveryLengthInStrings` does the same in documents that take the first pair.
- `Core/IncrementalReader.swift`, documents of long strings (47f332c). `incrRead` has a
  twin, `incrReadLongStrings`: the same 632 lines with the string reader's word loops on
  in its three `readStrOpt` calls. The three callers now call `incrReadDocument`, which
  sends a read to the twin when a byte of the state says so. `incrChooseStrings` sets
  that byte on the first read that has 4,096 bytes of a buffer of 256 KB or more, by the
  test of the whole-document reader (`startsWithLongStrings`); reads before that go to
  `incrRead`, and a document can pass from the one to the other between two reads,
  because everything a read leaves behind is in the state and none of it depends on how
  a string's plain bytes were stepped over. The byte is the second one after the two
  string pointers that follow `RawIncrState`, so the struct and every offset in
  `incrRead` are what they were.
  **Why a copy in the source.** The body would have to be shared by two functions, and
  every way of doing that changed the code of the existing one: as a transparent function
  called by two wrappers it compiled to 24,986 bytes (5,976 instructions for 6,004, with
  the end of the input kept in the frame and not in `r8`; whether the wrappers are
  private and whether the three string sites take the flag or two literal calls changes
  nothing), as a function inlined always to 25,639, and as a generic function specialized
  twice to 25,516, where `incrRead` is 25,254; `incrRead` with `@inline(never)` alone
  stays 25,254. Locally the transparent form read `incr-whole` of `numbers.json`,
  `mesh.json`, `marine_ik.json`, `random.json` and `twitter.json` 3 to 6 points lower
  and `instruments.json` 4 higher, in two runs each. With the copy, `incrRead` is
  instruction for instruction what it was on Linux x86_64 (0 lines of 6,004 differ) and
  `tools/samecode.py` finds 1,356 of the benchmark's 1,358 functions unchanged; the two
  others are `incrNew`, which clears the byte, and the testing shim, which has the choice
  inlined. `incrReadLongStrings` is 26,756 bytes. Locally `incr-whole` and `incr-64k
  gsoc-2018.json` read 138.3–142.2% in four runs where they read 100.7–104.5%, and the other
  twenty-two rows of the two groups are where they were.
  **What keeps the two the same.** `tools/incrsync.py` compares the two bodies line by
  line and fails on any difference but the three string sites; the in-function note at
  the top of the twin names it. The `incr` suite reads every case twice, the second time
  with the testing switch, which sends every read to the twin (2,435,356 checks for
  1,217,683); with one message changed in the twin alone the suite reports 7,148
  failures and the tool names the line. `longStringsInChunks` in `IncrementalTests.swift`
  reads a document of 846 KB of long strings in steps of 997, 4,096 and 65,536 bytes and
  whole, so that the first reads go to `incrRead` and the later ones to the twin, with
  strings cut at every offset, and expects an error for a control character after runs of
  eighteen lengths; it fails at all four step sizes when either constant of the word
  test is changed.
- `Core/StringWriter.swift`, a bottom-tested loop over sixteen bytes: tried at 59b17e0
  behind a flag and taken out at e21c69c. `writeStr` tests `end - src >= 16` at the top
  of its loop and jumps back to the test, and the compiler leaves it so: 59 instructions
  for sixteen plain bytes in the escaping minifying writer on x86-64, with a taken jump
  and the copy as two 64-bit moves, where yyjson has 58 under Linux and 57 under Windows
  with one `movups` pair. Written as `if end - src >= 16 { repeat { … } while end - src >=
  16 }`, the same body compiles to 55 with the test at the bottom and one `movups` pair
  (Linux; the function is 1,457 instructions for 1,539 and only the nine writers change).
  It measured worse. On forty-one machines of thirteen kinds, each with the default
  build, the build aligned to 64 and the same two with the flag
  (`string-loop-*.txt`, the write groups), the median over the rows of `write-escape`
  of the difference between the builds with and without it is −0.2 to −3.9 points on
  every kind (−2.3 on six Neoverse-N2, −1.8 on five Cobalt 100, −2.6 on two EPYC 9V45
  under Linux, −1.2 to −1.7 on the other x86-64 kinds under Linux, −0.5 on four Xeon
  8573C under Windows, −3.9 on the Intel Macs); `mut-write-pretty` lost 0.6 to 6.7 points
  on eleven kinds; `write-minify` gained 1.3 to 2.7 on the x86-64 kinds under Linux and
  moved by less than a point elsewhere. Rows that are not under 100% without it went
  under 100% in every round of both builds with it: `write-escape` of
  `canada.json`, `citm_catalog.json`, `instruments.json`, `random.json` and
  `update-center.json` on both EPYC 9V45 under Linux (89.3–99.4% for 100.9–107.6%) and `write-minify
  canada.json` on the Intel Macs. On the Xeon 8573C under Windows, the processor it was
  for, `write-escape gsoc-2018.json` read 98.2–100.4% in the default build with it and
  100.0–101.7% in the aligned one, against 98.8–102.4% and 97.5–101.2% without. So the
  count of instructions in that loop is not what the row on that processor waits for
  (section 5, "Latest numbers", has what is), and the loop stays as it was.
  `tools/flagcmp.py` makes the comparison from the logs.
- `Core/MutableValue.swift`, `Core/MutableArray.swift`, `Core/MutableObject.swift`, the
  likelihood hints on the checks for nil (46b32d1). `guard _fastPath(doc != nil), let doc`
  compiles to a branch with no weight: the comparison with nil is a switch over the
  optional, the optimizer merges it with the unwrapping that follows, and the hint is lost
  in the merge (a hinted comparison followed by `let` comes out with even weights).
  yyjson's `yyjson_likely` on the same checks does reach the branch, so LLVM laid the
  paths for nil out inside the caller's loop for TJSON and outside it for yyjson, and
  `build array append 1M uint` took one more taken jump per value in the Swift closure.
  The functions that create a value and the ones that insert into or remove from an array
  or an object now compare the pointer's bits under the hint
  (`_fastPath(unsafeBitCast(p, to: UInt.self) != 0)`) and unwrap with `unsafelyUnwrapped`,
  each condition under its own hint. This is also the listing that section 7 said was
  missing: `object Placement` on a `windows-2025` runner prints the benchmark's closures,
  which have no names in a COFF object and are found by the calls they make
  (`build-append-windows-loops.txt`). Since the commit the two loops are 35 instructions
  each under Windows x86_64 with one taken jump per value, the same instructions but for
  the registers, the place of the loop test, and the address the pool's cursor is stored
  through (`[rax + 0x50]`, the address it is loaded from, in the Swift closure; a register
  that holds that address in the C closure). Under Linux x86_64 they are the same in the
  same way. Under Linux x86_64 the commit was a loss all the same, and since 5c0a1d1 that
  platform compiles the earlier form again (the entry after the diagnostic below).
- `tjson-bench`, a diagnostic for that row (e13016f, 2de5e1e): `PhaseBench.swift` times the
  creation of the document, the million appends and the free separately and together, and
  the same again with an allocator that keeps the blocks it is handed back and gives them
  out again, so that the appends run on memory that is already committed (rows `kept …`).
  It runs only under the filters `phases` and `phases-swift-first`, which differ in which
  side goes first. What it showed is in section 5 ("Latest numbers"): under Windows
  x86_64 the row is mostly the kernel's time, not the loop's.
  With `TJSON_BENCH_EXTRA` it runs three races more (e2c90a4, facf285): `shared …`, in
  which both sides are handed the same kept blocks, so that neither the memory nor its
  addresses differ between them; and `control kept …` and `control shared …`, yyjson's
  loop against a second copy of yyjson's loop (`phasesOfCAgain`, the same loop with its
  results stored in the opposite order so that the two functions are not merged). The
  default build is the same instructions with and without those commits.
- `Core/MutableValue.swift`, `Core/MutableArray.swift`, `Core/MutableObject.swift`, two
  forms of the checks, chosen by platform (a80ce3c, 5c0a1d1). The hints of 46b32d1 were
  measured under Windows, where they took the half point `build array append 1M uint` was
  behind by, and not under Linux before they went in. The campaign at 5586d0d then read
  `build array append 1M uint` and `build object add 200k strn/uint` at 95.7–98.7% in
  every round of four builds on fifteen EPYC 9V45 of fifteen under Linux, where the four
  drawn at 47f332c had read them at 100% or more; `build prepend+remove_first 200k` at
  93.6–95.4% in every round of every build on thirteen EPYC 7763 of thirteen; and `build
  object add 200k strn/uint` at 69–87% on six Xeon 8370C, which had read 100% or more.
  So the order of blocks that matches yyjson's is slower there than the one it replaced,
  with one taken jump fewer per value. Why was not established. What is known is that
  every iteration of these loops loads what the iteration before stored (the pool's
  cursor, the container's tag and its last child), and that on the EPYC 7763 and the Xeon
  8370C the same C loop differs from its own copy by 5 to 11% from one build to the next
  (section 5, the control rows of `build`), so these loops answer to more than their
  instructions on those processors. On the Xeon 8370C the closure was also moved without being changed
  (`build-phase16-5586d0d-*.txt`): started 16 bytes later it ran at C's time in every
  round on three machines of six and not on the other three, so its place was not the
  whole of it.
  a80ce3c put three earlier forms behind flags, one build each on the same machine
  (`hint-forms-a80ce3c.txt`, thirty-one machines of fourteen kinds): none is the best on
  every kind. With the creation of every value and `mutObjAdd` in the earlier form the
  two rows of the EPYC 9V45 and `object add` on the Xeon 8370C read 100% or more, and
  `object add` on the one EPYC 7763 reads 91.8%, where the hinted form reads 100.0%; with
  the hinted form the Intel Mac, the Apple M1 and every machine under Windows read every
  row at C's level or above. So the functions the `build` loops call have both forms
  (`mutValOne`, `mutValOneStr`, `mutArrAppend`, `mutArrPrepend`, `mutArrRemoveFirst`,
  `mutObjAdd`; the bodies of the three array functions moved into `unsafeMutArr…` so
  that the two forms share them), and `#if arch(x86_64) && os(Linux)` compiles the
  earlier one. Under Linux x86_64 the ten closures of the benchmark's `build` and
  `obj-iter` groups are then instruction for instruction what they were at 47f332c, the
  state that the runs before 46b32d1 measured; with the condition turned off the whole
  benchmark is the build of 5586d0d, so no other platform's code changed. The other
  functions that 46b32d1 touched (insert, replace, remove, clear) keep the hinted form on
  every platform; no benchmark row runs them. The flags are gone.
- `Core/MutableValue.swift`, `mutValOneStr` (ddbcb9d), and the two forms of the checks
  measured again (9e6e9fa, 9d133ea). After 2466e86 `build object add 200k strn/uint` was
  under 100% in every round of four builds on four Neoverse-V3 of six, and seven more
  builds did not bring it up: with `-align-all-blocks=5`, where both loops run at a fixed
  rate on that processor, it read 96.5–96.6% in twenty-seven rounds of twenty-seven on
  nine machines while its control read 100.0%. A row that sits still is not placement,
  so the two loops were listed (`object-add-arm64-ddbcb9d.txt`): fifty instructions an
  iteration for TJSON, forty-eight for yyjson. The form of `mutValOneStr` that every
  platform but Linux on x86-64 compiles tested the string pointer with `isSome(str)`,
  a comparison of its bits. That is right for the document, whose check must keep its
  hint, and wrong for the string: the benchmark, like most callers, passes a pointer
  that is not optional, and the optimizer cannot know that the bits of such a pointer
  are not zero, so the test stayed in the caller's loop and the load of the pool's
  cursor was hoisted above it, splitting the load of the cursor and the pool's end.
  yyjson tests `doc && str` once before its loop. With `str != nil` the test folds away
  when the caller's pointer is not optional: forty-eight instructions, and the row reads
  100.0% in twelve rounds of twelve in that build and a median of 99.9% in the default
  build, where its control's median is 99.9%. Linux on x86-64 compiles the other branch
  of the `#if`; its benchmark binary has the same `.text`, `.rodata` and `.data` byte for
  byte, so the runs of that platform at 2466e86 stand for the head.
  The choice of form for Linux on x86-64 had been made with a timing function that gave
  yyjson the better of two copies of its loop (section 8), so it was measured again with
  one copy a side: 9e6e9fa put it behind `TJSON_HINTED_NIL_CHECKS`, three builds with and
  three without on twenty-nine machines of six kinds
  (`nil-check-forms-9e6e9fa-linux-x86_64.txt`). Neither form is ahead on every row of any
  kind but the EPYC 9V74, where the form that platform compiles is 10 to 19 points ahead
  on `object add 200k strn/uint` and level on the rest, and on the EPYC 7763, the EPYC
  9V45 and the Xeon 8370C one form's lead on a row becomes the other's with a different
  alignment of the same sources. The form stays, and 9d133ea took the flag out; the
  sources at 9d133ea are those of ddbcb9d.
- `Core/MutableValue.swift`, `Core/MutableArray.swift`, `Core/MutableObject.swift`, one
  form of the checks on every platform (1a1680c). The split above is gone: Linux on
  x86-64 compiles what the other platforms compile. What decided it was a row that did
  not move. `build object add 200k strn/uint` on the EPYC 9V45 read 99.2–99.8% for five
  heads; with its two closures moved as wholes to eight pairs of places on three machines
  it read a median of 99.6–99.7% at every one
  (`build-places-28cc8b4-linux-x86_64.txt`), which is not what placement does. The loops
  were then read in the order they run (`linuxprof/looporder.py` on a callgrind profile
  with `--collect-jumps=yes`). In both forms each of the three loops is yyjson's
  instructions in yyjson's order, the store of the pool's cursor apart (through `[rax +
  0x50]`, where yyjson's goes through a register that holds that address); the forms
  differ in where the blocks sit. With the form Linux on x86-64 compiled the paths for nil
  are inside the loop and the pass jumps over them: two taken jumps a pass for yyjson's
  one in `array append 1M uint`, three for one in `object add 200k strn/uint`. With the
  one form the taken jumps are yyjson's in all three loops, and `object add` executes 58
  instructions a pass for yyjson's 60. The measurement of 9e6e9fa had the two forms level
  over the six kinds of processor; on the rows that were under 100% in every build at the
  head it had the one form ahead (the EPYC 9V45 and the Xeon 8573C in the table of
  `nil-check-forms-9e6e9fa-linux-x86_64.txt`). What the change costs is the lead the
  other form had on the EPYC 9V74, where `object add` read a median of 110–120% and now
  reads C's time; what it does not do is steady the rows on the EPYC 7763 and the Xeon
  8370C, which move by five to ten points with the build in either form (section 5).
- `Core/MutableValue.swift`, `mutIsLikelyArr` (0d2ac2a): no hint on the nil check. After
  1a1680c `build array append 1M uint` still read 92.7–95.4% in the default build on the
  EPYC 7763, with thirty-five instructions and one taken jump a pass on both sides; the
  loops differed in the order of their blocks, and with yyjson's order put into the
  assembly by hand TJSON's loop reached yyjson's speed (section 5 at 1a1680c). What gave
  the compiler another order was found in its intermediate form (`tools/irbr.py` on the
  benchmark's LLVM IR, which lists a closure's conditional branches with their weights):
  the branch that tests the array for `nil` carried weights of 1 to 2000 in TJSON's
  closure and none in yyjson's, and the branches before it had the same weights on both
  sides. TJSON's came
  from `_fastPath(isSome(val))` in `mutIsLikelyArr`. yyjson's `yyjson_mut_is_arr` has
  no `likely` of its own, and by the time its callers are compiled the weight its
  caller's `yyjson_likely` put on the combined test is not on the nil check. Without the
  hint the closures of `array append` and `prepend+remove_first` are yyjson's
  instructions in yyjson's order (callgrind: 35 a pass with one taken jump, 49 with
  three, and the same number of conditional jumps executed on both sides, where TJSON
  had executed a third more in `array append`), and the row reads 99.7% and 99.9% in the
  default build on two EPYC 7763. The first form of the change (62ad6cf) dropped the hint
  from `mutIsLikelyStr` and `mutIsLikelyObj` as well; the IR of `object add` shows
  yyjson's nil check of the object does carry weights there, so those two keep theirs.
  The function has a comment, since a missing hint beside two that are present looks
  like an oversight. Between 1a1680c and 0d2ac2a six functions of the benchmark binary
  change and 1,598 do not (`tools/fndiff.py`); what that did to the rows of the 1,598
  is in `placement-1a1680c-0d2ac2a-linux-x86_64.txt` and section 10.
- `Core/MutableObject.swift`, `mutObjAdd` (f5bea5f): hints on the checks whose branches
  carry a weight in yyjson's compiled `yyjson_mut_obj_add`, and on no other. It is the
  same cause as the entry above in another row. At 0d2ac2a `build object add 200k
  strn/uint` read a median of 95.2% in the default build on six EPYC 9V45, and the
  earlier commit's 100.4% with the same instructions made it look like placement alone.
  It was not only that. With the two closures at each other's places on nine machines
  the row read 99.3% and 97.4%, TJSON's loop at 101.3–101.7% of yyjson's time in both;
  the one instruction the loops differ in, the store of the pool cursor, exchanged in
  the assembly on thirteen machines, changed neither side. What was left was the order
  of the blocks: yyjson's pass ends in a jump back to a block that finishes the
  insertion and falls into the loop's test, TJSON's ran in a line. In the IR the three
  branches of the insertion's checks carry "likely, even, likely" on yyjson's side and
  carried "likely, likely, likely" on TJSON's, the middle one being "key is nil or the
  object's tag is wrong". The checks are now written out in `mutObjAdd` with
  `_fastPath` on the first, fourth and fifth of the five tests, which leaves the middle
  branch without a weight, and the loop is yyjson's order with yyjson's taken jumps and
  59 instructions for yyjson's 60. Both forms were built in each job of two runs
  (fd2d297 had them under a flag): on thirteen EPYC 9V45 the row reads a median of
  100.3%, 100.9% and 100.4% in three placements with the form kept and 94.3%, 99.9% and
  98.5% with the other; on three EPYC 9V74 119.6%, 100.9% and 120.4% against 99.8%,
  100.0% and 99.6%, which is the lead 1a1680c had cost that processor; on six Xeon
  6975P-C the two are level (100.0–100.7% and 100.6–101.8%)
  (`object-add-weights-f5bea5f-linux-x86_64.txt`). The first time this form was built,
  before 0d2ac2a was measured, it was set aside because a comparison of the whole
  closures still showed thirty-four differing spans; the loop in running order had
  already changed to yyjson's. `mutObjInsert`, `mutObjReplace` and the other functions
  that call `mutIsLikelyObj` and `mutIsLikelyStr` keep their hints: no row times them
  and yyjson's weights for them were not read.
- `Core/MutableObject.swift`, `mutObjAdd` again (c4a36a5): the form of f5bea5f on x86-64
  outside Darwin, a hint on every check everywhere else. f5bea5f was measured where its
  cause had been found, under Linux on x86-64, and was applied to every platform. The
  four-build run of f5bea5f then read `build object add 200k strn/uint` on three Intel
  Macs at 96.9%, 99.3%, 103.4% and 96.5% where 0d2ac2a had read 106.3%, 103.2%, 106.4%
  and 103.1%, and on four Apple M1 at 113.4% for 120%. Both forms were built again in
  each job of run 48421723987 with the new pool form (below): three Intel Macs read
  100.2% with the hints of f5bea5f (eleven rounds of eighteen at 100% or more) and
  106.5% with a hint on every check (eighteen of eighteen), three Apple M1 113.5% and
  120.2%, one Neoverse-V3 under Linux 99.5% (two of six) and 101.4% (six of six), one
  EPYC 9V45 under Linux 100.8% (six of six) and 99.0% (two of six), and the Neoverse-N2,
  the Cobalt 100 under Windows and the x86-64 kinds under Windows and Linux other than
  the EPYC 9V45 are level (`build-pool-and-hints-dcef592.txt`). The function is written
  twice under `#if arch(x86_64) && !canImport(Darwin)`, with a comment that says why.
  What the entry above says about the weights in yyjson's compiled code was read from
  the IR for Linux on x86-64 only; what clang gives the three branches on the other
  platforms was not read.
- `Core/MutableObject.swift` and `Core/MutableArray.swift`, `mutObjIterInit` and
  `mutArrIterInit` (ce4c30a): the two set-up functions test their arguments under the
  hints yyjson's have (`yyjson_likely(yyjson_mut_is_obj(obj) && iter)` and the same for
  arrays); they had tested them with `if let obj, obj.isObj, let iter` and no hint. The
  object one is written with `mutIsLikelyObj` and `_fastPath(isSome(iter))`, the form of
  the other functions of the mutable API, and the array one with a hint on each of its
  three tests, because `mutIsLikelyArr` leaves the nil check unhinted for the functions
  it was written for. This is the cause of the `obj-iter` rows of c4a36a5 (section 5):
  the benchmark's loop sets an iterator up on every pass, and without weights the
  compiler estimated the path into the walk at about a sixth of the passes and left
  unaligned a block that it aligns in the same loop written against yyjson, so the two
  inner loops, the same instructions, lay differently in their lines. Read from the IR
  of the benchmark for Linux on x86-64: yyjson's closure has weights on the nil check
  and on the type check and TJSON's had none; since the change the two closures are
  the same 89 instructions at the same offsets, stack protector included, and a loop
  over an array written against each side has weights on the same two branches
  (`obj-iter-loop-alone-c4a36a5-linux-x86_64.txt`, section 7). Twenty-six of 1,602
  functions of the benchmark binary change instructions (`tools/fndiff.py`): the two
  `obj-iter` closures, `mutEqualsImpl`, `mutPatch`, `mutObjPut`,
  `unsafeMutPtrReplacex`, `unsafeMutPtrRemovex` and the `Sequence` conformances of the
  four mutable array and object types. Measured on thirty-one machines of three kinds
  under Linux before it went to `main` (the same file) and on every platform after
  (section 5).
- `Core/IncrementalReader.swift`, `incrSkipIndentation` (4b21981, 12aa1d3): the
  incremental reader takes a run of white space in pairs of spaces from its second byte
  on, before a value, a key and a closing bracket, as the reader of whole indented
  documents does. `yyjson_incr_read` steps over white space a byte at a time everywhere,
  and so did the port, so on a document that is mostly indentation the two libraries ran
  the same small loop and the row was whichever loop lay better: `incr-64k` and
  `incr-whole` of `citm_catalog.json`, which is 71% white space, read 94–99% by the
  median of every build on the Xeon 6973P-C under Windows and 95–97% in the default build
  on the EPYC 7763 under Linux (`rows-under-100-ce4c30a.txt`, section 3). The input that
  is there ends in a zero byte the reader writes, with the buffer's padding after it, so a
  pair that would run past the end fails its test; the white space after a key and after
  a colon stays a byte loop. Two forms were measured. With the pair test first (4b21981)
  a run of one space cost a test more than the byte loop had, and on three kinds under
  Linux `incr-64k random.json` and `mesh.json`, whose values are one space apart, read 1.3
  to 11.5 points lower by the median in twenty-three of twenty-four builds (run
  48550218936, eleven machines, against the runs of ce4c30a: `mesh.json` 118.2% to
  114.5% and `random.json` 99.0% to 97.2% in the default build on the EPYC 7763). With the second byte of the run tested as before and pairs from there (12aa1d3)
  a run of one byte costs what it did. Runs 48564427014 (twenty-seven machines, three
  rounds a build) and 48564462780 (the Xeon 6973P-C under Windows, six rounds a build)
  at 12aa1d3: the two rows of `citm_catalog.json` read 122–157% in every round of every
  build on the seven kinds under Linux, on two Apple M1 and on three machines under
  Windows on arm64, 115–124% on three of four machines under Windows on x86-64, and on
  the Xeon 6973P-C under Windows 101.1–108.2% in forty-seven rounds of forty-eight
  (98.3% in the other), where they had read 90.9–104.0% (section 5 has the matrix).
  `incrRead` and `incrReadLongStrings` both call it (`tools/incrsync.py`).
- `Core/NumberWriter.swift`, `f64BinToDec`, `f32BinToDec`, `writeF64RawInline` and
  `writeF64RawFixed` (8dd91e4): two values were computed twice on the way to every
  number's digits. The exponent field was masked once for the tests on it, as a `UInt32`,
  and once more for the arithmetic, as `Int(expRaw)`; it is now one 64-bit field. And the
  conversions had yyjson's `mod = s_hi % 10; dec = s_hi - mod`, from which clang takes
  `dec` as ten times the quotient it already holds and swiftc does not; `dec` is now
  written from the quotient. Found by setting the executed instructions of one number
  side by side (`linuxprof/trace.py` on both libraries from the minifying writer's call
  of the float writer, section 10): of 279 aligned steps 232 are the same operation in
  both, and the four instructions these two edits remove were among TJSON's own.
  Counted by callgrind on `canada.json`: the 64-bit writer runs 215.7 instructions a
  number where it ran 219.7 (yyjson's 220.7), the 32-bit writer 184.9 for 185.9 (186.9)
  and the fixed-precision writer one fewer. The nine suites pass (`numbers`: 115 million
  checks). On the development machine `write-minify` read, best of a second, four rounds
  of each build in turn: `canada.json` 101.9–103.8% before and 103.7–104.7% after,
  `mesh.json` 107.3–109.8% and 109.9–110.7%, `numbers.json` 106.1–106.8% and
  110.3–111.5%. Section 5 has the runners.
- `Core/MutableValue.swift` and `Core/MutableDocument.swift`, `mutVal` and
  `valPoolGrow` (dcef592): `valPoolGrow` takes the pool's address and the allocator's,
  as `unsafe_yyjson_val_pool_grow` does, where it took the document; `mutVal` reads and
  writes the cursor through the pool's address (`valPoolPtr`, `alcPtr`). The copy loop
  of `MutableDocument.swift` and `spiValPoolGrow` call it the same way; `strPoolGrow`
  is as it was. The reason is the Xeon 8370C under Linux, where `build object add 200k
  strn/uint` was under 100% in every build of f5bea5f on three machines of three with
  the control level. The two loops were the same instructions but for how they reach
  the pool's cursor, and with that exchanged in the assembly TJSON's loop took
  yyjson's time at three placements on two machines (2.89–3.02 ns where it had taken
  2.87–4.11; yyjson 2.88–2.99 throughout). The source change does not reproduce the
  edit: the compiler gives it yyjson's stores and first load and a second load through
  the register that holds the cursor's address, where yyjson's goes through the
  document's register, because the load was hoisted into a block that does not use
  the document (`build-object-add-cursor-linux-x86_64-xeon-8370c.txt` has the runs and
  the reading of the IR). What it does give: `array append 1M uint` is yyjson's loop
  instruction for instruction under Linux on x86-64, and over every platform (run
  48421723987, both forms in each job, six rounds) the row reads 100.0% for 91.4% on
  three Intel Macs, 100.1% for 98.8% on an EPYC 9V45 and 99.8% for 106.0% on two EPYC
  7763 under Linux, where the old form had TJSON's loop at the faster of that
  processor's two speeds and the new one has it level with the loop it now equals;
  `prepend+remove_first 200k` reads 100.0% for 94.4% on the two EPYC 7763, 100.2% for
  99.0% on three Cobalt 100 under Windows and 100.0% for 103.5% on the Intel Macs;
  `object add` reads 100.8% for 119.9% on two EPYC 9V74 under Linux, the lead that
  processor gives or withholds by placement (f5bea5f above); the other kinds are level
  (`build-pool-and-hints-dcef592.txt`). On the Xeon 8370C `object add` still runs at
  two speeds with it (best column 96.5–99.6%, mean 81–91%, one machine).
- `Core/NumberWriter.swift`, `writeF32Raw` (d237e14). `write-float numbers.json` read
  99.2–99.8% on the EPYC 9V45 under Linux in every round of every build but one at
  5586d0d and of all four at 5c0a1d1, on twenty-five machines, where every other kind of
  machine reads it at 102–107% in the median. It did not move with TJSON's code: on four
  machines the row read 99.1–100.3% (median 99.4–99.6%) with all of TJSON shifted by 16,
  32 and 48 bytes and with the two float writers started 16, 32 and 48 bytes after a
  64-byte boundary, while yyjson's own writer read 1.7% slower or faster than its second
  copy depending on what stood before it
  (`write-float-placement-5c0a1d1-linux-x86_64-epyc-9v45.txt`). A row that sits still
  through seven placements is not placement, so the instructions were counted
  (`write-float-instructions.txt`, `tools/instrhist.py`): TJSON's function executed 182.9
  per number and yyjson's 181.9. Two of TJSON's were for nothing. The function bound
  `t.digit` to a constant at its top; the path nearly every number takes reaches that
  table through `t` and never uses the constant, but the compiler computed the address
  before the first branch and spilled it on that path. With the address taken at the
  four places that use it (integral values, exponents, subnormals) the function executes
  180.9, its prologue moves behind the test for zero, and no other function of the
  benchmark changes (1,382 of 1,383 the same instructions; the ones after it start 64
  bytes earlier). On three EPYC 9V45 the row then reads 100.8–101.7% in all thirty-six
  rounds of four builds, and the three other rows of the group 101.0–104.1% but for one
  round of `canada.json` at 97.7% (`write-float-d237e14.txt`, which has every other kind
  of machine as well). The lesson is in section 10.
  That file has no Xeon 8370C under Linux, and the head run drew five: there `write-float
  canada.json` fell by about a point with this commit, from 99.9–101.1% in three builds
  of four to 98.1–99.8% in all four, although the function executes two instructions
  fewer for the numbers of that document too (185.9 for 187.9; yyjson's 186.9). Another
  build of the head's sources reads the row at 100.7–100.9% on that processor and takes
  two other rows of the group under 100% (section 5, "Latest numbers"), so the commit
  moved a row that already answered to placement there; it was kept for the EPYC 9V45,
  where the row it was for is at 100% or more in every round of every build.
- `Core/Writer.swift` and `Core/StringWriter.swift`, attempts at the row of long strings
  that were tried and not kept (9c5a895, cb876c1, d977d5d, 0eb754d, and three more that
  were only measured locally). They were for `write-escape
  gsoc-2018.json` on the Xeon 8573C under Windows, the one row of the library that was
  under 100% in every build on some machine at 47f332c. yyjson and TJSON both write a
  string sixteen bytes at a time with a table lookup per byte; `gsoc-2018.json` is 3.3 MB
  of strings averaging 72 bytes, and a loop that copies eight bytes and tests the word
  (`copyPlainRun`, the reader's test with the solidus added when it is escaped) writes it
  a third faster. The first attempt was at the register and not at the loop; every way
  of reaching the loop from inside the eight writers then cost the documents that never
  take it:
  - **The string's pointer read after the buffer has grown** (`STR_LATE`, 9c5a895), so
    that it is not alive across the call that grows the buffer and need not sit in `rbp`
    under Windows. The rows of `gsoc-2018.json` went under 100% in every round on both
    EPYC 9V45 and on the one Xeon 8573C drawn under Windows, and the median of
    `write-escape` fell by 0.8 to 3.2 points.
  - **A call to `copyPlainRun` from inside the scan** (`PLAIN_RUN`, cb876c1) once sixteen
    plain bytes are behind and sixty-four ahead. The rows of `gsoc-2018.json` rose by 12
    to 55 points under Linux and macOS and by 3 to 7.5 under Windows x86_64 (the Xeon
    8573C from 101.8% to 109.1%), and rows that are not under 100% without it went under
    100% in every round of both builds with it: `write-escape apache_builds.json` on two
    of five Xeon 6975P-C (99.6% and 99.4% for 104.6%), `mut-write-pretty
    instruments.json` on both Apple M1 (99.8% and 99.7% for 110%) and `write-escape
    canada.json` on both Intel Macs; the indenting writers lost 2 to 6 points in the
    median on x86-64 under Linux and `write-escape` 0.5 to 4.4 under Windows.
  - **A writer of its own for strings of 256 bytes or more, called at the start of a
    string** (`LONG_STR`, with eight arguments at d977d5d and with four at 0eb754d;
    `long-string-writer-*.txt`, thirty-seven machines of sixteen kinds each time, the
    default build and the build aligned to 64 with and without the flag). The rows of
    `gsoc-2018.json` rose by 15 to 53 points on x86-64 under Linux, 15 to 43 on arm64,
    10 on the Intel Macs and 3 to 8 under Windows x86_64. With four arguments the median of `mut-write-pretty` fell by 7.1 points on
    four Xeon 8573C under Windows and by 4.5 on the Xeon 6973P-C, `write-minify` and
    `write-pretty` by 5.3 and 5.2 on the Apple M1, and `write-escape` by 5.3 on two EPYC
    9V74 under Linux and by 3.0 on three under Windows, with single rows down by as much
    as 22 points.
  - **A call from the escape path only, the long strings sent off where the buffer
    grows, and the whole string case out of line** were measured under callgrind alone.
  `long-string-writers-callgrind.txt` has the count for each: instructions executed and
  bytes moved to and from the frame by the eight writers, per document. On the ten
  documents that have no long strings the out-of-line writer changes the instructions of
  a group by −6.8% to +3.8% with eight arguments and −6.2% to +4.2% with four, and the
  bytes moved through the frame by −71% to +186%: the compiler allocates the registers of
  a writer over the whole function, and one more call or one more value alive across a
  branch moves a different part of its state to the frame. The loop itself is fine; no
  place inside these functions takes it for nothing.
- `Core/Writer.swift`, `Core/WriterLongStrings.swift`, a second set of writers for
  documents of long strings (5586d0d). The eight writers are eight instances of one
  function inlined with literal flags; it takes one more flag, and eight more instances
  (`…LongStrings`) have it on. In them `writeStr`, after a clean block of sixteen bytes,
  hands the string to `copyPlainRun` when sixty-four bytes or more are left, and takes
  the scan up again where that loop stops. `writeValue` and `mutWriteValue` choose once
  per document: one of more than 1,024 values whose first 128 hold at least sixteen
  strings averaging 48 bytes or more goes to the second set (`valuesStartWithLongStrings`
  reads the values in the order they are stored, `mutValuesStartWithLongStrings` follows
  the lists). Of the twelve benchmark documents the test takes `gsoc-2018.json` (115
  strings averaging 72.5 bytes in its first 128 values) and none of the others (16.9
  bytes for `apache_builds.json`, 17.7 for `github_events.json`, 20.9 for `twitter.json`,
  16.2 for `update-center.json`, under 13 for the rest). This is the arrangement of the
  readers (9acce1e, 47f332c) for the same reason.
  **What it leaves alone.** The first set is instruction for instruction what it was at
  4f3ed7b and at the same addresses under Linux x86_64 (`tools/samecode.py`: 1,364 of
  1,370 functions identical; the six are `writeRootSingle`, where the address of one
  table moved, and five callers that have the choice inlined). That
  took an order of the source: with `copyPlainRun` in `StringWriter.swift`, ahead of the
  writers, all eight started 16 bytes later and `mut-write-minify apache_builds.json`
  read 120% for 150% locally with no instruction changed, so the loop and the two tests
  are in a file that sorts after `Writer.swift` and the second set follows the first
  inside it. Under callgrind the ten documents without long strings execute 0.0% to
  0.1% more instructions (the test) and move the same bytes through the frame, and
  `gsoc-2018.json` executes 8.5% to 11.1% fewer.
  **What it gives.** Locally (Sapphire Rapids, Linux) the five rows of `gsoc-2018.json`
  read 137–152% where they read 104–114%. Sent through the second set by force, the other
  documents lose up to 16 points in some rows and gain up to 15 in others
  (`TJSON_BENCH_LONG_STRINGS=1` on a build with `TJSON_BENCH_EXTRA` now switches the
  writers as well as the readers), which is the reason for choosing by document. The
  numbers of every kind of machine are in section 5.
  **What tests it.** The `write` and `mutwrite` suites run every case twice, the second
  time with the testing switch `spiWritesWithLongStringWriters`, which sends every
  document to the second set, and both have twenty-two generated documents more: arrays
  of 1,100 strings and objects of 570 pairs, each string 200 plain bytes with one of
  eleven sequences at each of 190 offsets (the escapes for a quote, a backslash, a line
  feed and U+0001, a solidus, 0x7F, sequences of two, three and four bytes, and the
  invalid bytes 0xFF and 0x80), read with no flags and with all of them (949,064 and
  1,401,400 checks for 471,812 and 689,820). `documentsOfLongStrings` in
  `WritingTests.swift` writes arrays and objects of 1,200 such strings, immutable and
  mutable, minified and indented, under the four combinations of the two escaping
  options, so that they reach the second set by the test and not by the switch. With the
  backslash term, the quote term, the control term or the solidus term taken out of the
  word test, or the solidus constant inverted, the suites report 128 to 3,264 failures
  each, and the unit test, tried on the first and the fourth, 34 and 16 issues; the count
  of bytes before the first flagged one off by one was caught by the upstream files alone
  (516 and 1,740 failures). Two mutants pass and are equivalent: the term
  for bytes of 0x80 and above (the quote and backslash terms between them flag every
  such byte already) and a loop that runs on with fewer than eight bytes left (a string
  in a document is followed by a zero byte, which stops it; the bound is kept because a
  string made with a length need not be).

## 7. Remaining work

Nothing is known to be broken. In order of value:

1. **Why TJSON's loops over indentation were slower than yyjson's on the Xeon 6973P-C**
   (section 5, the account of `read-pretty canada.json`). 86279de answers the row and not
   the question: on input outside the cache the shorter loops lost in most launches and
   not in all. The plainest case, the array of ones at depth 5 of `probe-pretty`, was not
   measured again at the head. It shows on a Granite Rapids machine under Linux with
   `GLIBC_TUNABLES=glibc.cpu.x86_non_temporal_threshold=0x10000`, so it does not need a
   runner of that kind; a listing of the byte loop and of `skipSpacePairs` beside yyjson's,
   and the probe on forms of the two behind a flag, are what has not been tried.
2. **Why two copies of one function differ on the Xeon 6973P-C and the Xeon 8573C.**
   `obj-iter mut_obj_iter 8 keys` on the second rests on it, and so did the rows of
   `gsoc-2018.json` on the first until the second readers took them to 113.7% or more:
   yyjson's second copy differs from yyjson by as much as TJSON does. What distinguishes a
   slow copy from a fast one is not known in either case. On three other kinds the
   `obj-iter` rows turned out to be one alignment directive of the benchmark together
   with the loops' offsets within their lines, and the directive came from hints that
   yyjson's iterator set-up has and the port's lacked (ce4c30a, section 6). Since then
   the two closures are the same instructions at the same offsets and no machine holds
   an `obj-iter` row, the Xeon 8573C's included; the exchange of the directive with the
   closures placed to match was never run on that kind, and with one layout for both
   closures there is nothing left to exchange.
3. **The loads through `rbp` on Intel's Golden Cove family** (section 5, the Xeon 6973P-C;
   section 10). The effect is measured and reproduced with hand-written loops on Granite
   Rapids and Emerald Rapids, under Windows and Linux, and its mechanism inside the core is
   not known. It decides `incr-whole gsoc-2018.json` on the Xeon 6973P-C under Windows in
   yyjson's favour and documents of shorter strings in TJSON's. Two things are open: whether
   the register of TJSON's string pointer can be steered from the source at all (no attempt
   was made; the loop would lose 4 to 10% on input that is in the cache), and the 2 to 5%
   that `probe-synth gsoc` still shows on the Xeon 6975P-C under Linux when glibc is made to
   copy with non-temporal stores and neither pointer is in `rbp`.
   Since 47f332c the reading rows no longer depend on it (documents of long strings go
   through the second readers and read 113.7% or more there), and since 5586d0d the
   writing rows do not either: `write-escape gsoc-2018.json` on the Xeon 8573C under
   Windows, where three of TJSON's minifying writers read the string through `rbp`
   (section 5, the run at 47f332c), goes through the second writers and reads 108.4% or
   more in every round. What would settle the question itself is a way to keep one
   pointer out of one register in a Swift function compiled without a frame pointer; a
   different shape of the loop moved the row by less than its spread (section 6), and
   keeping the frame pointer in the whole module costs more than it gives.
4. **What the marks in the indented reader cost.** `read-pretty marine_ik.json` on the Xeon
   6975P-C reads 96.9–98.3% in the default build and 107.2–108.4% in another build of the
   same sources (section 6, the last entry on `Core/Reader.swift`). A layout in which the
   `",\n"` match falls through and the rest of the state stays where it is would give both;
   the source does not reach it, because the hint that moves the one moves the others. In
   the writers, arrays of two numbers (`canada.json`) still execute more instructions
   between the two numbers than yyjson's loops do; every row of them is at 100% or above
   since 8947cc7 and 2f84692, and a float writer inlined into the main loop for the default
   format only, which is what the number loops do, has not been tried.
5. **Which part of each processor answers to the place of the code.** Six causes that
   were in the code or the harness have been found and removed, the first three under
   Linux on x86-64: the
   timing function gave yyjson the better of two copies of its loop (2466e86, section 8),
   the form of the nil checks that only this platform compiled put the paths for `nil`
   inside the `build` loops (1a1680c, section 6), and hints on checks whose branches carry
   no weight in yyjson's compiled code gave the `array append`, `prepend` and `object add`
   loops another order of blocks than yyjson's (0d2ac2a and f5bea5f, section 6); the
   iterator set-up lacked the hints yyjson's has, which left one block of the `obj-iter`
   loop unaligned (ce4c30a); the incremental reader stepped over indentation a byte at a
   time (12aa1d3); and the float writers computed two values twice on the way to every
   number's digits (8dd91e4). Of these last three, the first two had been put down to
   placement in an earlier version of this file, with measurements that were right about
   the placement and wrong that nothing else was there, and the row the third lifted
   (`write-minify canada.json` on Zen 5 under Linux) had been recorded as half a percent
   short for no known reason. What is left is where the
   code sits, and that it is the place and not the instructions is measured four ways
   (section 5, "Latest numbers"): the commit before the head and the head share 1,598
   of 1,604 functions and the rows that run only those move by up to twenty points
   between the two; yyjson's second copy strays further from yyjson than TJSON does on
   every kind of machine; builds that differ in padding alone take `write-float
   canada.json` on the Xeon 8370C from 98.2–98.6% to 100.2–101.0% and yyjson's own
   writer through 97.1–101.6% of itself; and two closures of the same instructions trade
   their times when their places are exchanged. The mechanism is measured for one of the
   rows and narrowed for the others, by taking the loops out of the benchmark
   (`tools/micro/`, section 9):
   - `build object add` on the Xeon 8370C and the Xeon 8573C. A pass carries a chain of
     two stores of the pool's cursor and the two loads that read them back. By itself a
     store and its reload take 7.54 cycles on the Xeon 8370C when the load is ready
     early and 6.46 when its address arrives a cycle late, and 5 to 9 inside the loop:
     the time is set by when each load is ready to run, which the rest of the pass
     decides, and with it the loop's start within its line and whether the pass has one
     instruction more (10 to 18 cycles a pass for yyjson's loop and for TJSON's alike).
     On the Xeon 8573C the processor skips the wait when a pass has one such pair (1
     cycle) and mostly fails to when it has two (5.2), which is that row's two speeds
     there. On the Xeon 6975P-C and the three EPYC kinds the chain costs about a cycle
     and the row does not move with placement in the copies
     (`store-reload-alone-3a500d3-linux-x86_64.txt`,
     `build-object-add-loop-alone-c4a36a5-linux-x86_64.txt`).
   - `obj-iter` on the EPYC 7763, the EPYC 9V74 and the Xeon 6975P-C. The compiler
     aligns one block of the loop in the benchmark's closure that calls yyjson and not
     in the one that calls TJSON, so the two inner loops, the same instructions, lie
     differently in their lines. With either closure given the other's directive and
     the two loops at the same offsets the row reads a median of 100.0% on each of the
     three, in four builds, for 97.2%, 97.2% and 99.6% as built. Why the compiler
     aligned one and not the other was found afterwards and was in the port: hints
     missing from the iterator's set-up (ce4c30a, section 6). On the EPYC 7763 both
     loops, byte for byte, take 438 to 469 cycles for a walk of 64 keys by where the
     inner loop falls in its line, on one map for the two
     (`obj-iter-loop-alone-c4a36a5-linux-x86_64.txt`).
   - `read-pretty numbers.json` on the EPYC 7763. The reader, unchanged since 1a1680c,
     reads 94.8–97.7% started on a line's first byte, where the head's build puts it,
     and 104.2–110.7% started 16 bytes in; the time that moves is on the number
     reader's `cvtsi2sd` and `divsd`, which yyjson's reader has in the same order
     (`read-pretty-numbers-phase-c4a36a5-linux-x86_64-epyc-7763.txt`). With every
     address held the row follows the number of instructions that run before a
     number's digits, by about three points, with six as the one period that fits in
     two tests: the dispatch width of the core. The start within a line sets those
     groups for the whole function.
   - The incremental reader on `citm_catalog.json` on four x86-64 kinds. A loop of four
     instructions that skips white space takes about twice the cycles when its 16 or 18
     bytes lie across two 64-byte lines, on every processor measured and for yyjson's
     loop as for TJSON's; the default build had one of TJSON's across two lines and
     yyjson's hottest within one (`incr-citm-catalog-loops-c4a36a5-linux-x86_64.txt`).
     Since 12aa1d3 the reader takes that white space in pairs and the rows no longer
     rest on where a byte loop lies (section 6).
   - `write-float canada.json` on the Xeon 8370C. The row answers to the count of
     instructions that run between two points and not only to addresses, in yyjson's
     writer as in TJSON's (`write-float-noops-c4a36a5-linux-x86_64-xeon-8370c.txt`),
     and the count works with a period of five, the number of instructions the core
     allocates a cycle: with no address changed, k and k+5 no-ops read alike and k and
     k+1 do not, in either writer
     (`write-float-noop-count-c4a36a5-linux-x86_64-xeon-8370c.txt`).
   - What a place in a group of instructions does was read with a loop of nothing but
     additions and no-ops (`micro groups`, `groups-alone-linux-x86_64.txt`): on the Xeon
     8370C additions that are ready wait while a unit is idle, by an amount that
     follows their places within the groups of five; on the EPYC 7763 and the Xeon
     6975P-C a pass is slower or faster by the place with a period of exactly six.
     Which instructions of the float writer and of the number reader wait in that way
     was not read.
   None of this was read from a processor's counters: the hosted runners expose none
   (item 9). Nothing in the source is tuned to a placement, because a nudge that suits
   one processor's default build is as likely to cost another's, and the next commit
   moves everything again. One source change would follow from the first item and was
   not made: an extra instruction in the pass of `mutObjAdd` makes TJSON's loop the
   faster of the two on the Xeon 8370C on average over the 64 starts, and yyjson's pass
   has such an instruction (a reload TJSON does not need); it would be an instruction
   added for one processor, and on the EPYC 9V74 yyjson's reload costs its loop a cycle
   and a half that TJSON's does not pay.
6. **Documents of medium strings.** Forced through the second pair, `github_events.json`
   reads 6 to 37 points higher on every kind (section 6, the entry of 9acce1e), but its
   strings average 19.7 bytes where `twitter.json`, which loses there, has 21.0, and the
   test on the first 4,096 bytes cannot tell the two apart. It is 65 KB besides, under the
   size at which the choice is made. A test that separates them was not looked for.
7. **Controls for the remaining groups.** The control groups cover reading, writing, the
   mutable writers, the two copies into a mutable document, the two merge patches, the
   pointer lookups, `build` and `obj-iter`. `read-in-place`, `incr-64k`, `write-fixed`,
   `mut-imut-copy`, `patch` and `obj-get` have none, and the one for `incr-whole` is
   behind `TJSON_BENCH_EXTRA`.
8. **Optional unit tests** for the predicates, in-place setters and file writing that
   `AccessorChecks.swift` covers differentially.
9. **A machine with hardware counters.** Every remaining question about a single row would be
   settled faster with instructions retired, cycles and branch mispredictions than with samples.

Style checks to rerun after any change: `python3 Benchmarks/Scratch/tools/doccheck.py Sources`
(documentation on non-public declarations, must be 0) and
`python3 Benchmarks/Scratch/tools/pubcheck.py Sources` (public declarations without documentation).
`pubcheck.py` reports 212 declarations, all of them `@_spi(Testing)` shims in
`Core/MutableSPI.swift` and `Core/ReaderSPI.swift`; they are not public API and stay undocumented.
After any change to `Core/IncrementalReader.swift`: `python3 Benchmarks/Scratch/tools/incrsync.py`
(`incrRead` and `incrReadLongStrings` must be the same lines but for three arguments).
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
- **Sample totals on a coarse timer.** `ITIMER_PROF` is limited by the kernel tick and the first
  macOS sampler slept between samples; both collected a few hundred samples per second, too few to
  compare two functions, and the totals contradicted the timings. Both samplers now run at 10 kHz.
- **A timing function specialized for its closures.** `race` takes the two sides as closures.
  Until 2466e86 the compiler specialized it for each pair, and where the timed work is inline code
  (`build`, `obj-get`, `obj-iter`) it put yyjson's closure into the specialized function once for
  each place that calls it and left TJSON's as one function called from all of them. The row was
  then the better of two copies of yyjson's loop against the one copy of TJSON's, on processors
  where two copies of one loop differ by 5 to 22% (`race-copies-2466e86-linux-x86_64.txt`), and
  the control did not show it because there both sides were inlined. The closures now pass through
  `opaque`, which the optimizer cannot see through, so each side is one copy; check with
  `TJSON_BENCH_SITES=1` or by counting the copies in the disassembly after any change to `race`.
- **Concluding from one machine state.** On the Granite Rapids development container the same
  binary ran the C side of one row at 3.8, 5.0 or 6.4 GB/s from one minute to the next, and the
  ratio moved with it. Interleave the two builds being compared (A, B, A, B) instead of running one
  after the other.

## 9. Scratch tools

`Benchmarks/Scratch/tools/`:

- `ci-prof.sh`: the profiling jobs of section 5. Environment: `PROF_JOBS`, `PROF_TOP`.
- `micro/`: loops of the benchmark by themselves, in a C program with no library, run
  by the job `micro <name>` of `ci-prof.sh` (`profile` input of the Bench workflow,
  Linux on x86-64; seconds once the job has built). Each `<name>.S` beside a `<name>.c`.
  - `cursor`: the chain `build object add` runs through the value pool's cursor, in each
    form of addressing its two loads and two stores have had, with and without filler
    instructions and at three starts within a cache line.
  - `objadd`: the two loops of `build object add 200k strn/uint`, yyjson's and TJSON's,
    byte for byte as a hand build has them, each at every one of the 64 starts within a
    64-byte line, as built and in the forms the generator's header lists (one more
    instruction in TJSON's pass, the never-taken jumps turned into no-ops). `objadd.S`
    is generated: `python3 objadd-gen.py <tjson-bench of a hand build> <five addresses
    of yyjson's loop> <five of TJSON's> > objadd.S` (the header of the generator says
    which five; `llvm-objdump -d` of the two closures gives them). The program runs the
    functions in a new order each round, prints the least, 10th, median and 90th time
    of a pass for each, and times a chain of multiplications of known length so that
    the times can be read in cycles of the processor's clock.
  - `objiter`: the two loops of `obj-iter mut_obj_iter`, the same way
    (`objiter-gen.py <tjson-bench> <three addresses of yyjson's loop> <three of
    TJSON's>`), for objects of 8, 64 and 1024 keys.
  - `sfdelay`: a store and the load that reads it back, in a chain, in three forms of
    addressing, with the load's address made ready a set number of cycles late, and
    with one or two such pairs a pass. It is written by hand and copies no build.
  - `wsloop`: the loop that skips white space in the incremental readers, TJSON's 16
    bytes and yyjson's 18, each started at ten offsets within a 64-byte line so that it
    lies in one line or across two, over runs of 1, 8, 32 and 256 spaces. Written by
    hand from the two disassemblies.
  - `groups`: one to four chains of register additions in a loop padded with no-ops to
    a pass of 30 to 48 instructions, with the additions after 0 to 15 of the no-ops, so
    that nothing differs between two loops of one length but where the additions fall
    in the groups a core takes instructions in. `groups.S` is generated (`python3
    groups-gen.py > groups.S`); the program prints, for each form and length, the
    median cycles of a pass at each position. It copies no build.
  Regenerate `objadd.S` and `objiter.S` after any change to the closures they copy:
  they hold the bytes of one build.
- `incrsync.py [path]`: compares the bodies of `incrRead` and `incrReadLongStrings` in
  `Sources/TJSON/Core/IncrementalReader.swift` line by line, comments aside, and exits 1
  with the first lines that differ unless the only difference is the last argument of the
  three `readStrOpt` calls.
- `stacktraffic.py <tjson-bench> <data-dir> [group] [symbol-parts] [-v]`: per dataset, the
  instructions that the functions named by the parts (`readRoot` by default) execute in one
  group (`read=` by default) under callgrind, and how many of them load from or store to
  the function's frame; `-v` lists the twelve most executed of those. Two builds of the same
  sources give the same counts wherever their code lands, so a difference is a difference in
  the generated code. It is what showed, on the development machine and without a runner,
  why a loop added to the string reader cost documents that never reach it (section 6, the
  entry on documents of long strings): on those documents the frame traffic doubled.
  Needs valgrind and objdump; x86_64 and arm64 operands are recognized.
- `rounds.py`: the per-round summary of section 5.
- `synth.py <data-dir>`: writes the synthetic datasets (`synth-str002` to `synth-str100` with every
  string that many bytes long, `synth-strmix15`, `synth-strmix40`, `synth-strcycle`, `synth-uint`,
  `synth-obj`), about 200 KB each. A row that is slow with every string the same length is not slow
  because of branch prediction.
- `hand-build.sh <out-dir> [pad-swift] [pad-c] [swap-base] [table-base] [phaseN] [benchphaseN] [benchalign] [benchunalign] [shiftN] [baseN] [defineNAME] [blocksF-LO-HI] [cblocks-LO-HI] [insertF-B-HEX] [cinsert-B-HEX] [placeSUFFIX@BYTES] [editNAME] [teditNAME] [ceditNAME] [benchfalignN]`: builds
  `tjson-bench` by hand through assembly (`swiftc -emit-assembly`, `clang -S`, then the assembler
  named by `MC`, `llvm-mc` by default). It passes what SwiftPM passes for a release build: `-g`,
  `-Xcc -fno-omit-frame-pointer` (which is what gives Swift functions a frame pointer),
  `-num-threads` (one object per source file), the files in sorted order, `-fPIC` for C, a
  relocatable link per module and the same order of objects. On Linux the plain variant places
  all 1,242 code symbols at the addresses of the SwiftPM build, so a variant differs from the real
  build by exactly what its name says. An earlier version of the script omitted those options and
  its builds differed from SwiftPM's by more than layout. The variants: `pad-swift` and `pad-c`
  assemble that side with `--x86-branches-within-32B-boundaries` and 32-byte function alignment;
  `swap-base` and `table-base` rewrite the operands of TJSON's byte tests (section 10, fusion on
  AMD); `phase0` to `phase48` start the functions named in `PHASE_FUNCTIONS` at that offset from a
  64-byte boundary; `benchphase0` to `benchphase48` do the same for the functions of the
  benchmark itself named in `BENCH_PHASE_FUNCTIONS` (a closure of one row, say), and compile
  the benchmark through assembly for it; `benchalign` puts a `.p2align 4` before one block of
  one function of the benchmark, named in `BENCH_ALIGN_BLOCK` as the prefix of a mangled
  name, a colon and the block's number, and `benchunalign` removes the one before the block
  named in `BENCH_UNALIGN_BLOCK`; `shift16`, `shift32` and `shift48` put that many bytes before all of TJSON's
  code and leave yyjson and the benchmark where they are; `base1024`, `base2048` and so on put
  that many bytes before yyjson's code, which moves both libraries together and leaves only the
  benchmark in place; `defineNAME` compiles TJSON with `-D NAME`, for a source that keeps two
  forms of some code under `#if` while they are compared on one machine at several placements;
  `blocksF-LO-HI` starts the basic blocks numbered LO to HI of one function of TJSON on 16-byte
  boundaries (the function whose mangled name starts with prefix number F of `ALIGN_FUNCTIONS`,
  `writeF32Raw` and `writeRootMinify` by default) and can be given several times, which is how a
  row that answers to `-align-all-blocks` is narrowed to the blocks it answers to;
  `cblocks-LO-HI` does the same to the control copy of yyjson (`write_f32_raw` by default,
  `C_ALIGN_FUNCTION`), which asks whether yyjson's own code answers to the same treatment;
  `insertF-B-HEX` and `cinsert-B-HEX` put the bytes HEX at the start of block B of that
  function of TJSON or of the control copy, for an instruction chosen for what it costs in
  one stage of the processor (section 10, the decoder); `placeSUFFIX@BYTES` starts the
  function of the benchmark whose mangled name ends in SUFFIX that many bytes after a
  4096-byte boundary, with the code after it resuming on a 64-byte boundary, and can be
  given once for each closure of a row, which is how the places of two loops are exchanged
  (section 10); `editNAME` runs `tools/edits/NAME.py` or `NAME.awk` over the benchmark's
  assembly before anything is placed, for the case where two closures hold the same
  instructions and differ in a detail the compiler chose (`c-cursor-direct`,
  `swift-cursor-register` and `swift-rotate` exchange the two details in which the closures
  of `build array append 1M uint` differ; `c-objadd-cursor-direct` and
  `swift-objadd-cursor-register` do the same for `object add` as it was before c4a36a5, and
  `swift-objadd-load-direct`, `swift-objadd-stack-load` and `swift-objadd-nop4` change one
  instruction of TJSON's loop as it is since); `teditNAME` runs such a program over each
  file of TJSON's assembly and `ceditNAME` over yyjson's, leaving the control copy as
  built, so that the control group then reads yyjson as built against yyjson with the edit
  (`swift-f32-val-xmm`, `swift-f32-val-nop`, `c-f32-val-xmm` and `c-f32-val-nop` carry the
  root writer's value pointer past the 32-bit float writer in xmm7 or put no-ops of the
  same lengths there; `swift-f32-reload-lea` and `c-f32-reload-lea` turn the float writer's
  reload of the digits it has just stored into an address computation of the same length);
  `benchfalignN` compiles the benchmark with `-align-all-functions=N`, which puts its
  closures where the SwiftPM build with that option has them, so that an edit can be tried
  at a placement one of the standard builds measured.
- `placements.py <log> [rows]`: for a log that holds several builds on one machine, how far one row
  moves between them, how many rows are under 98% in each, and which are under 98% in all.
  `variants.py <log> [threshold] [filter ...]` prints the same log as one line per row with a
  column per build. `ab.py <log> <marker> [group] [-v]` is for a log with two forms of some code
  at several placements each (the builds whose name contains the marker against the others): the
  rows where one form wins at every placement, and the group means.
- `evidence.py [-t threshold] [-v] <log>...`: for job logs that hold a default build and other
  builds on one machine, with the control groups in the same run: per processor, the rows
  under the threshold (100) in the default build, each with its best in any other build and
  its control. `means.py [-r regex] <log>...` prints the per-processor mean of each row in
  each build and the difference to the first build, for an A/B under a compile flag.
  `evidence_table.py <log>...` prints the table of section 5 from the same logs, one row per
  system and processor. `forms.py <log>...` is for an A/B of several forms under `-D` flags,
  each at the default placement and with `-align-all-functions=5`: per processor and form,
  the rows whose best round is under 100% on some machine at both placements. `results.py
  <prefix> <out-dir> <log>...` writes the result files of a run, one per machine, named by
  system and processor (`ONE=1`: one per processor). `ctldist.py <log>...` prints, per
  processor, how the default build's ratios are spread over the rows that have a control,
  for TJSON against yyjson and for yyjson's second copy against yyjson; `ctlrate.py [-q]
  <log>...` counts the rows under 100% in every build for each of the two, and with `-m`
  lists each machine that has such a row of TJSON's beside the number of control rows
  the same test finds on that machine. `fndiff.py
  <binary> <binary>` lists the functions of two builds whose instructions differ once
  addresses and padding are taken out, and `twoheads.py <logs of A> -- <logs of B>` the
  rows whose default-build median is under 100% at either of two commits with both
  readings; together they say which rows a change moved by changing their code and which
  by moving it. `irbr.py <bench.ll> <closure suffix>...` prints the conditional branches
  of the `build` group's closures from the benchmark's LLVM IR with their weights
  (section 6, 0d2ac2a). `rowtab.py <cpu regex> <group> <dataset>
  <log>...` prints one row and its control per machine, build and round, with both sides'
  speeds.
- `abrule.py <flag> <log>...`: for an A/B whose variants pair every placement with and without
  `-D<flag>`: applies the rule of section 5 to each form on each machine and prints the rows
  that fail it in either form, then per processor and row how the first build moved.
  `flagcmp.py <text> <log>...` is the plainer comparison for one flag at two placements:
  per processor and group the difference between the builds whose variant line has the
  text and those that do not, and the rows under 100% in every round of either pair.
  `varcmp.py <log>...` needs no pairing: per system and processor it sets every other
  build of a job against the first, with the median and the range of the difference per
  group, the rows of `gsoc-2018.json` apart, and lists the rows under 100% in every round
  of each build with the same row in the others. `rowstat.py <group> <text> <log>...`
  prints one row over all rounds and builds per system and processor, with its control:
  machines, rounds, median, lowest, highest and how many reached 100%. `rowsum.py
  <cpu-regex> <row-regex> <log>...` prints the rows that match, a line for each kind of
  processor and build, with the machines where every round and where some round reached
  100%; the files of follow-up builds are its output. `phstat.py
  <log>...` does that for the rows of the phase diagnostic (the filters `phases` and
  `phases-swift-first`) and prints the median time of both sides, and `phvar.py <log>...`
  sets the builds of such a run side by side: per processor and build the best round of
  each machine, and how many machines reach 100% in some build.
  `instrhist.py <callgrind output> <name regex>...` reads a profile taken with
  `--dump-instr=yes` and prints, for each function whose name matches, its calls, its
  instructions per call, and how many of its instructions ran on which share of the
  calls. Two functions that do the same work can be compared line by line that way
  without reading either; it is what found the two instructions of `writeF32Raw`
  (section 6).
  `samecode.py <binary> <binary> [symbol regex] [--big]` compares two builds function by
  function with the addresses removed and, with `--big`, lists the largest functions with
  where each starts in both: the proof that a build with other alignment flags runs the same
  instructions somewhere else. `steady.py <log>...` prints per job how far yyjson's own speed
  on one row moves between the rounds and builds of that job, which is how to tell a machine
  that cannot carry a statement about one percent from one that can.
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
`looporder.py <callgrind profile> <binary> <symbol suffix> [count]` prints the instructions of one
function that ran at least `count` times a call (1000), in address order with the taken jumps
marked, from a profile taken with `--collect-jumps=yes --dump-instr=yes`: a loop as it runs.
`hot.py <samples> <disassembly> <top> [functions]` is the report `ci-prof.sh` prints; `instr.py`
is the callgrind report (with `INSTR_FUNCTIONS` set to parts of symbol names it prints those
functions instead of the hottest one of each side); `jcc.py <objdump -d output with raw bytes> [name ...]` is the jump scan
(it treats every compare, test or arithmetic instruction before a jump as fused with it, so it
over-reports slightly); `fuse.py <objdump -d output in Intel syntax> [name ...]` is the count
behind the `fuse` job; `report.py`, `lines.py` and `loops.py` are older helpers that map samples
to functions and compare hot loops of two disassemblies. Three scripts read a callgrind profile
taken with `--collect-jumps=yes --dump-instr=yes` (section 10, taken jumps): `taken.py <profile>
<name part> ...` prints, for every function whose name contains a part, the instructions it
executed, its unconditional jumps, and how many of its conditional jumps were taken;
`jumps.py <profile> <name part> [count]` lists that function's jumps by how often they were
taken, with the addresses to look up in a disassembly; `jdiff.py <profile> <name part> <name
part>` sets two functions that do the same work side by side and prints only the jumps one of
them takes and the other does not. `writerboard.sh <data-dir> <work-dir> <tjson-bench>...` does for the writers what
`jumpboard.sh` does for the reader, for several builds side by side. `trace.py` (run inside
gdb; `TRACE_AT` is an offset in the binary, `TRACE_SKIP` how many visits to let pass) writes
the instructions executed from that point on, and `tomca.py <trace> <offset> [periods]` turns
whole iterations of that trace into assembly for `llvm-mca`. `pathcmp.py <trace> <start>
<end>` takes the offsets where a function starts and ends and prints, for each stretch between
two visits of it, the instructions executed and how many of them load from or store to the
stack. `cycle.py <trace> <offset> [-v|-vv]` prints the instructions, jumps and taken jumps
between two visits of one offset, and with `-v` the taken jumps: one element of a loop,
counted on both sides of a row. `fnnorm.py <objdump output>
<name part>` prints one function with its addresses replaced by offsets, to diff two builds
of it. `jumpboard.sh <tjson-bench> <data-dir> <work-dir>` runs the
`read` group under callgrind for the twelve documents as they are, minified and indented, and prints
TJSON's taken jumps and instructions as a percentage of yyjson's for each: the table of section
10, in a few minutes, on any Linux machine with valgrind.

`Benchmarks/Scratch/audit/`: `audit.tsv` has one row per yyjson API name in `api_names.txt` (413
rows: 393 PUBLIC, 13 INTERNAL_ONLY, 7 NOT_APPLICABLE, no MISSING) with columns
`c_name, status, swift_symbol, swift_location, tested_by, notes`. `constants.tsv` does the same for
constants (145 rows: 125 PUBLIC, 15 NOT_APPLICABLE, 5 INTERNAL_ONLY). `gen_audit.py` wrote them;
`check_audit.py` (needs `TJSON_REPO`) checks that every location still points at a matching
declaration. The 13 INTERNAL_ONLY rows are `unsafe_yyjson_*` private helpers that stay internal on
purpose.

`Benchmarks/Scratch/results/`: extracts of the job logs behind section 5, one file per runner and
CPU (a second or third machine of a kind has `-2`, `-3` at the end), each starting with a `cpu:`
line followed by the benchmark's own output (`== round N` starts a round, `==== variant NAME` or
`==== placement NAME` a build). The `bench-*` files carry the commit they were measured at; of
the others, a name without a commit is from the head code commit of its time:

- `bench-c4a36a5-*.txt`: every group and the controls in the SwiftPM build and the three
  builds beside it, two rounds each, at the head: one machine of each of the fourteen
  kinds measured (section 5, "Latest numbers"; `bench-c4a36a5-under-100.txt` is
  `evidence.py -v` over all seventy logs). `bench-0d2ac2a-under-100.txt` and
  `bench-f5bea5f-under-100.txt` are the same summary for the two commits between
  1a1680c and the head, over sixty-three and eighty-eight machines.
  `obj-iter-loops-c4a36a5-windows-arm64.txt`: the two `obj-iter` loops as the Windows
  arm64 compiler emits them.
- `bench-1a1680c-linux-x86_64-*.txt`: every group and the controls in the SwiftPM build and the
  alignment builds beside it, two rounds each, at 1a1680c under Linux on x86-64 (section 5,
  "Earlier runs"; one file per kind of machine, the first machine of the kind, and
  `bench-1a1680c-under-100.txt` is `evidence.py -v` over all thirty-four logs);
  `bench-ddbcb9d-*` the same for every other platform and `bench-2466e86-*` the run before;
  `build-places-1a1680c-linux-x86_64.txt` the `build` rows with their closures' places
  exchanged on four kinds of processor and, for `array append 1M uint` on the EPYC 7763,
  moved every eight bytes and edited (section 5); `build-places-28cc8b4-linux-x86_64.txt`
  the sweep before the nil checks had one form, with the counts of taken jumps.
- `bench-d237e14-*.txt`: the same at that commit (one file per
  kind of machine, the first machine of the kind, and `bench-d237e14-under-100.txt` is
  `evidence.py -v` over all ninety-seven logs); `bench-47f332c-*` the same at the commit
  of the second incremental reader, with its `-under-100.txt` over eighty-seven logs;
  `bench-9acce1e-*` the same at the commit of the second pair of
  readers, with its `-under-100.txt` over seventy-two logs; `bench-86279de-*` the same at
  that commit (one file per kind and seven for the Xeon 6973P-C under Windows, with
  `-under-100.txt` over sixty-nine logs); `bench-764386d-*` the same at the commit
  before, one file per kind, with five kinds measured at b2e3300 (section 5, "Earlier
  runs"); `bench-2f84692-*`, `bench-fc89772-*` and `bench-d2618a5-*` the same at those commits, the
  first two with their `-under-100.txt`; `hand-fc89772-*` the five hand builds on two EPYC
  9V45; `bench-75e616d-*` the same as `bench-*` on a Zen 5 machine at that commit; `bench-fe02803-*`, `bench-c40e2aa-*` and `bench-6dfd601-*`
  three rounds of every group at earlier commits.
- `second-pair-*.txt`: the four read groups in the SwiftPM build and in a build with
  `TJSON_BENCH_EXTRA` run with `TJSON_BENCH_LONG_STRINGS=1`, which sends every document
  through the second pair of readers, at 622a504 (section 6, the entry of 9acce1e).
- `string-loop-*.txt`: the write groups in the default build, the build aligned to 64 and
  the same two with `-DWRITE_STR_BOTTOM_TEST` at 59b17e0, one file per kind of forty-one
  machines, and `string-loop-summary.txt`, which is `flagcmp.py` over the logs (section 6).
  `frame-pointer-*.txt`: the same groups and builds with `-Xcc -fno-omit-frame-pointer`
  in place of the flag, on six Xeon 8573C and two Xeon 6973P-C under Windows at 59b17e0,
  with its `-summary.txt`; `write-escape-windows-loops.txt`: the loop over sixteen bytes
  of a string in TJSON's escaping minifying writer and in yyjson's `write_root` as
  `windows-2025` compiles them (section 5, "Latest numbers").
- `shift4-*.txt`: the five hand builds at 106ed83.
- `writers-b-*.txt`: the default build next to the first form of the number loops for short
  arrays; `writers-c-*.txt`: the default build next to the pointer exchange in the mutable
  minifying writer (`-DMV1`) and in all four writers (`-DCV1`), section 6.
- `remove-a-*.txt`: the `build` group with and without the tag reload of
  `mutArrRemoveFirst`; `remove-b-*`: with the removals left out of the row; `remove-c-*`: with
  the two sides of the row swapped. `prepend-windows-arm64.txt` and
  `obj-iter-linux-x86_64.txt`: the disassembly of the two closures of those rows.
- `control-fe02803-*.txt`, `control-6dfd601-*` and `control-c40e2aa-*`: three rounds of the
  control groups; `control-fe02803-writers-*` has the writer groups next to their controls on
  a Zen 5 and a Zen 4 machine. The `bench-*` files of the head commit have the controls in
  them.
- `ci-*.txt`: the test and differential output of the nine CI jobs.
- `align-*.txt`: the default build next to `-align-all-functions=5` and `=6` (6dfd601);
  `align-c40e2aa-windows-*` the same under Windows with `-align-all-nofallthru-blocks=4` added.
- `phase-*.txt`: the hand builds `plain` and `phase0` to `phase48`. `shift-*.txt`,
  `shift2-*.txt` and `shift3-*.txt`: the hand builds `plain`, `shift16`, `shift32` and
  `shift48` at 6dfd601, 502ad80 and c40e2aa. `pad-*.txt`: the plain and the padded hand build
  on the Intel Mac. `build-*.txt`: the `build` and `obj-iter` groups next to their controls.
  `strscan-*.txt`: the two forms of the string scan of `writeStr`.
- `reader-a-*` to `reader-h-*`: two or more forms of the reader on one machine. `a`: the reader
  before the work of section 6 against the one with the separator test after a string, at four
  base placements. `b`, `c`: the shared body always-inline against transparent. `d`: the comma
  test in the minified reader. `e`: with and without the two edits that were taken back. `f`:
  with and without the hint that was not adopted. `g`: the reader as it is and forms A and
  B of the last reader entry of section 6 (the builds named `-DRV2` and `-DRV3`). `h`:
  the reader as it is and forms D and E (`-DRV5`, `-DRV6`); `reader-h-zen4-*` is the same
  job on thirteen EPYC 9V74.
- `indent-a-*`, `indent-b-*`, `indent-c-*`: the two indented writer groups and their
  controls with and without three forms of the indentation before a number (section 6):
  `-DIV4` at two placements, three rounds; `-DIV7` and `-DIV9` at four placements, two
  rounds. `-DIV9` is the form in the sources; the flags are gone.
- `writers-d-*`: the escaping minifying writer with and without the exchange of the value
  pointer (`-DEV1`), three placements each. `build-phase-*`: the `build` group with the
  closure of `object add` at four offsets from a 64-byte boundary, on five EPYC 7763.
  `bench-3a80b9c-*`: every group in four builds on eight EPYC 9V45, before that exchange.
- `reader-i-*`: `read-pretty` and its control with and without the marks of 764386d, four
  placements each, on thirty-six machines; `reader-i-rule.txt` is `abrule.py` over them.
- `incrx-*` and `probe-*`: the Xeon 6973P-C under Windows and what was run beside it
  (section 5, the full run at 86279de). `incrx-*`: the reading groups with the `reuse-`, `swap-`,
  `control-incr-whole` and `phase-incr` groups on six machines. `probe-incr-*`: the
  `probe-incr` group on two. `probe-size-*`: `probe-size`, `probe-smt` and `probe-synth` on
  three, and on an EPYC 7763 and an EPYC 9V74 under Windows. `probe-smt-*` and `probe-nt-*`:
  Xeon 6975P-C under Linux, as it comes and with glibc copying with non-temporal stores.
  `probe-align-*`: `probe-synth`, `probe-control` and `incr-whole` in five builds of the same
  sources on two machines. `probe-replica-*`: `probe-replica` and `probe-synth` on ten
  machines of five other kinds. `probe-fp-*`: yyjson as built and with a frame pointer, on
  three machines. `swap-read-*`: the four reading groups with their controls and their
  `swap-` groups, in the build with `TJSON_BENCH_EXTRA`, on two more. `probe-read-*`:
  `probe-read`, `read-pretty` and its control on two more. `reuse-pretty-*`: `probe-alloc`
  and the reading groups beside `reuse-read` and `reuse-read-pretty`, on two more.
  `swiftfp-*`: the reading groups as built, with TJSON given a frame pointer, and with both
  libraries given one, on three more. `probe-pretty-*`: `probe-pretty`, `read-pretty` and
  `reuse-read-pretty` on eight more. `copy-ab-*`: the reading groups with TJSON's copy of
  the input made in one call, in pieces of 32 KB and in pieces of 256 KB, on four more.
- `probe-objiter-*`, `probe-order-*`, `objiter-*`: the Xeon 8573C under Linux and the row
  `obj-iter mut_obj_iter 8 keys` (section 5, the full run at 86279de). `probe-objiter-*`: the
  group on three machines. `objiter-phase-swift-*` and `objiter-phase-c-*`: `obj-iter` and
  its control with the Swift closure, or the C one, at four offsets from a 64-byte
  boundary. `objiter-objects-*`: the four settings of `TJSON_BENCH_OBJECTS`.
  `objiter-align-*`: `benchalign` and `benchunalign`. `probe-order-*`: `probe-order` on two
  machines.
- `long-string-writer-d977d5d-*` and `long-string-writer-0eb754d-*`: `varcmp.py` over the
  runs that had the out-of-line writer for long strings behind `-DLONG_STR`, with eight
  arguments and with four (section 6). `long-string-writers-callgrind.txt`: instructions and
  frame traffic of the eight writers under callgrind for each form that was tried and for
  the second set of writers, against the build without any. `phases-e13016f.txt` and
  `phases-2de5e1e.txt`: `phstat.py` over the two runs of the phase diagnostic.
  `build-append-windows-loops.txt`: the two loops of `build array append 1M uint` under
  Windows x86_64. `phases-windows-loops.txt`: the two loops of the phase diagnostic
  there. `phases-shared-e2c90a4.txt`, `phases-control-facf285.txt` and
  `phases-variants-facf285.txt`: the diagnostic with shared blocks, with its controls,
  and in five builds (`phstat.py` and `phvar.py` over the logs).
- `hint-forms-a80ce3c.txt`: the `build` group in four forms of the mutable API's checks
  on thirty-one machines (section 6). `build-phase-5586d0d-*` and
  `build-phase16-5586d0d-*`: `build object add 200k strn/uint` on six Xeon 8370C under
  Linux as built and with the Swift closure started 16 bytes later.
  `incr-variants-5586d0d-windows-x86_64-xeon-6973p.txt`: the two incremental groups on
  one Xeon 6973P-C under Windows in seven builds.
- `write-float-placement-5c0a1d1-linux-x86_64-epyc-9v45.txt`, `write-float-instructions.txt`
  and `write-float-d237e14.txt`: `write-float numbers.json` on the EPYC 9V45 under Linux
  at ten placements, the instructions the two float writers execute per call before and
  after d237e14, and the group on every kind of machine after it.
- `read-pretty-numbers-builds-d237e14-macos-x86_64-i7-8700b.txt`,
  `write-float-builds-d237e14-linux-x86_64-xeon-8370c.txt` and
  `incr-builds-d237e14-windows-x86_64-xeon-6973p.txt`: the three rows of the library that
  the four builds of the head run read under 100% on a machine, in seven, nine and five
  builds of the same sources on three, three and two machines of the kind (section 5,
  "Latest numbers").

- `race-copies-2466e86-linux-x86_64.txt`: the `build` and `obj-iter` groups with the timing
  function specialized for its closures and with one copy of each closure a side, on the Xeon
  8370C, the EPYC 7763 and the Xeon 8573C under Linux (section 8).
  `write-float-placement-c5bf57c-linux-x86_64-xeon-8370c.txt`: `write-float canada.json` on five
  Xeon 8370C with the float writer moved as a whole and with chosen blocks of it aligned.
  `build-follow-ups-2466e86.txt`: the `build` rows that the run of 2466e86 had under 100% in
  every build on a machine, in eight builds on the EPYC 9V45, the Xeon 8573C, the Xeon 8370C and
  the Neoverse-V3 and four on the Cobalt 100 and 200. `object-add-arm64-ddbcb9d.txt`: the loop of
  `build object add 200k strn/uint` under Linux on arm64, instruction by instruction, before and
  after ddbcb9d, and the row on the Neoverse-V3 before and after.
  `nil-check-forms-9e6e9fa-linux-x86_64.txt`: the `build` group with both forms of the mutable
  API's checks under Linux on x86-64, twenty-nine machines of six kinds.

- `placement-1a1680c-0d2ac2a-linux-x86_64.txt`: rows that run only functions the two
  commits share, on the same kinds of machine at both. `object-add-weights-f5bea5f-linux-x86_64.txt`:
  `build object add 200k strn/uint` with the hints of f5bea5f and without, in three
  placements. `build-pool-and-hints-dcef592.txt`: the `build` group with both forms of
  `valPoolGrow` and both sets of hints in each job, on every platform.
  `float-writer-no-reload-0706e50.txt`, `write-float-placement-0d2ac2a-linux-x86_64-xeon-8370c.txt`,
  `write-float-value-register-f5bea5f-linux-x86_64-xeon-8370c.txt`,
  `write-float-reload-ab61500-linux-x86_64-xeon-8370c.txt`,
  `write-float-noops-c4a36a5-linux-x86_64-xeon-8370c.txt` and
  `write-float-noop-count-c4a36a5-linux-x86_64-xeon-8370c.txt`: `write-float canada.json` on
  the Xeon 8370C under Linux with one mechanism at a time taken out of the float writer
  or put into it, in TJSON's writer and in yyjson's control copy (section 10).
- `build-object-add-cursor-linux-x86_64-xeon-8370c.txt`: `build object add 200k strn/uint`
  on the Xeon 8370C under Linux with the loop's loads and stores edited in the assembly,
  and the chain through the pool's cursor by itself (`micro cursor`).
  `build-object-add-loop-alone-c4a36a5-linux-x86_64.txt`: the two loops by themselves at
  64 starts on six kinds of processor (`micro objadd`).
  `obj-iter-loop-alone-c4a36a5-linux-x86_64.txt`: the same for `obj-iter` (`micro
  objiter`), then the two closures at exchanged places, TJSON's at sixteen places on the
  EPYC 9V74, and the one alignment directive in which the closures differ given to
  TJSON's or taken from yyjson's (`benchalign`, `benchunalign`) on three kinds.
  `groups-alone-linux-x86_64.txt`: `micro groups` on five kinds of processor.
  `build-places-c4a36a5-linux-x86_64-epyc-7763.txt`: yyjson's closure of `build array
  append 1M uint` at seven addresses read on the runners.
  `control-per-machine-c4a36a5.txt`: `ctlrate.py -m` over the head's seventy-eight
  machines. `three-rows-eight-rounds-c4a36a5.txt`: `write-minify canada.json` on five
  EPYC 9V45 under Linux, `build array append 1M uint` on two EPYC 9V45 under Windows and
  `obj-iter mut_obj_iter 8 keys` on eleven Cobalt 100 under Windows, each with its
  control, eight rounds a build in the head's builds and `-align-loops=64`.
  `store-reload-alone-3a500d3-linux-x86_64.txt`: what a store and its reload cost by
  themselves on six kinds of processor (`micro sfdelay`).
  `incr-citm-catalog-loops-c4a36a5-linux-x86_64.txt`: the incremental reader on
  `citm_catalog.json` under Linux on x86-64: the row in the four builds, where the
  white-space loops lie in the default build, `incrRead` started at four offsets from a
  64-byte boundary, the loop by itself in one line and across two (`micro wsloop`), and
  what was tried against the four byte tests of `incrRead` that still have r13 as base.
  `read-pretty-numbers-phase-c4a36a5-linux-x86_64-epyc-7763.txt`: `read-pretty` on the
  EPYC 7763 under Linux with `readRootPretty` started at four offsets from a 64-byte
  boundary, the row at 1a1680c and c4a36a5, whose readers are the same instructions, a
  sampling profile of the function at two of the offsets, sixteen starts four bytes
  apart, and two tests with a fixed number of bytes before the digits made of a varying
  number of no-ops.

`rounds.py`, `placements.py`, `variants.py` and `ab.py` read these files as they read a job log.
`results.py` keeps the benchmark's rows and every line that starts with `probe-`.

## 10. Lessons about the generated code

- **Linked-list walks** (`mut-ptr-get`, `obj-get`): a plain `val = val.next` loop is the same three
  instructions as C and swings 70–105% of C with code placement. Unrolling pins it to the slow mode.
  What works is guessing the next node as `val + 1`, only checking the guess against the link under
  `_slowPath`, and falling back to the plain walk on a miss. The walk starts at the list tail, whose
  `next` wraps to the head, so guessing must begin after that first hop. See `ptrMutWalk` and
  `ptrMutObjGet` in `Core/Pointer.swift` and `mutObjGetn` in `Core/MutableObject.swift`. This is why
  node adjacency (the layout check) matters for speed as well as fidelity.
- **A pointer chase is bound by cache lines.** For a long mutable object even the guessed walk
  has one load a key that depends on the previous key's line (`key.next`, to step over the
  value), so one cache line is in flight at a time and the walk runs at the speed the lines
  arrive. `mut-ptr-get gsoc-2018.json` (one object whose values are objects of one shape)
  showed what that is worth on Zen 3 under Windows: with one binary on one machine TJSON took
  1,340 ns in some runs and 2,100–2,370 ns in others, C a steady 1,950–2,190, and two copies
  of yyjson read 91–107% against each other. The walk for objects of 64 keys or more now takes
  the distance between the first two keys as the distance between all of them, computes each
  key's address from the one before without loading anything, and uses the links only to check
  the guess. The loads of many keys are then in flight together, and the first wrong guess
  falls back to the old walk. `ptrMutObjGet` has it for pointer lookups and
  `mutObjGetnFollowing` for key lookups in objects whose values are not single values (the
  short walk of `mutObjGetn` already guesses two values a key). The test `longObjects` in
  `PointerPatchTests.swift` runs lookups, removals and merge patches over four shapes of
  200-key objects, regular and not.
- **Values spilled around a call, and a small reorder window.** On x86-64 System V the main
  loop of the writers has more values live across the call of the float writer than
  callee-saved registers to keep them in (the tables pointer is one that C, with global
  tables, does not need), and the compiler chose the value pointer among those it stores
  before the call and loads after it. The load goes through `rbp`, which the callee has just
  restored with a `pop`, so the next value's tag waits on two loads in a row after every
  return; C has the pointer in `rbx`. The loop is 45 instructions a number against C's 42 on
  that path. It was found by tracing the instructions the loop really executes with gdb
  (`linuxprof/trace.py`) and giving the trace to `llvm-mca -bottleneck-analysis`
  (`linuxprof/tomca.py`), whose critical sequence ran through that reload. On the runners it
  shows as 1 to 6 points on Skylake, Zen 3, Zen 4, Ice Lake and, less, Zen 5, and not at all on
  Granite Rapids and Emerald Rapids. Those are the processors with the smaller reorder windows
  (224 to 448 entries against 512), which fits a cost that is a late load at the head of the
  next number; no experiment varied the window, so that part is an inference. The Windows x64
  and AArch64 conventions have more callee-saved registers, and returning the pointer from
  the float writer, which helps only where it is spilled, measured 0 to 3.5 points down on
  the ARM and Windows runners. Taking number arrays out of the main loop
  (section 6) removed the rows it had put under 100% except the ones named in section 5 for
  `canada.json`, whose arrays of two numbers stay in the main loop.
- **A constant can re-lay a loop.** The length from which an array's leading numbers go to
  their own loop is `flags without a float format ? 4 : 5`, and the difference is the point:
  written as a plain 4, the main loop of the mutable minifying writer came out with half
  again as many taken jumps on string documents (61.8% of C's to 88.9% on `twitter.json`,
  47.3% to 75.2% on `apache_builds.json`) and 2 to 10 points slower on the x86-64 Linux
  runners. With the test for a float format inside the main loop instead, `mut-write-minify`
  of four string documents fell to 89–97% on an M1; with it at the top of the number loops,
  those loops kept different values in registers. A function of two jumps between the main
  loop and the number loops leaves all three as they were, which `linuxprof/writerboard.sh`
  confirms in minutes: instructions and taken jumps of the default-flag groups are the same
  to the first decimal before and after.
- **Fewer jumps is not always faster.** A function for arrays of two or three numbers took
  43% fewer jumps and 7% fewer instructions than C on `canada.json` and measured 2.5 points
  slower than without it on Zen 4 and the Xeon 8573C. The reader lesson below (count jumps)
  holds for code whose time is in its branches; a float conversion's time is in its multiply
  chain, and what matters around it is which values wait on a load.
- **Which value waits on a load.** `canada.json` is arrays of two numbers, which the main
  loops write (section 6). `linuxprof/trace.py` records the instructions executed from one
  call of the float writer to the next and `linuxprof/pathcmp.py` sums them up; from the
  first number of a pair to the second, and from the second to the first of the next pair,
  TJSON against yyjson on x86-64 System V before the change of section 6:

  | Writer | first to second, instructions | stack loads and stores | second to next first | value pointer between two numbers |
  | --- | --- | --- | --- | --- |
  | `write-minify` | 38 / 37 | 3+1 / 2+1 | 110 / 115 | register / register |
  | `write-escape` | 42 / 37 | 5+2 / 2+1 | 110 / 115 | stack / register |
  | `write-pretty` | 106 / 98 | 4+2 / 7+1 | 318 / 350 | stack / register |
  | `mut-write-minify` | 43 / 37 | 4+2 / 3+0 | 121 / 138 | stack / register |
  | `mut-write-pretty` | 105 / 102 | 4+2 / 13+2 | 321 / 381 | stack / register |

  Over a whole pair TJSON executes as many instructions as yyjson or fewer in all five, and
  `write-minify canada.json`, where the pointer stays in a register, reads 100% or more on
  every processor. The rows of `canada.json` that were under 100% on some processor in every
  build are in the three writers that keep the pointer on the stack and have the longer path
  besides: `mut-write-minify` on Zen 5 under Linux (97.1–97.9%), `write-escape` on Zen 5
  under Linux (99.1–99.4%) and on the Intel Mac (98.5–98.8%), `write-pretty` on Zen 3 under
  Linux (98.3–99.5%). The next number cannot start before its address is known, and that
  address is the pointer, loaded back after the call, plus one more load in the mutable
  writers. Handing the pointer to the float writer and taking it back in a register settled
  it for `mut-write-minify`: on the EPYC 9V45 97.2–97.9% became 99.5–100.6%, with the same
  number of stack loads and stores as before, because what the loop keeps on the stack
  instead is the count of values left, which nothing waits for. It is compiled for x86-64
  Linux only (section 6): on the Intel Macs it cost the mutable writers more than it gave.
  The same exchange in `write-escape` is worth two points on Zen 5, Zen 4 and Coffee Lake
  and costs Zen 3 one to three at each of three placements (section 6); it is compiled
  for x86-64 Linux and macOS. In `write-pretty` it did nothing for the EPYC 7763, so that
  writer stays as it is. `mut-write-pretty` keeps the
  pointer on the stack too and reads 100–108% on the x86-64 Linux machines: yyjson's loop does
  thirteen stack loads there.
- **Set the two traces side by side.** `linuxprof/trace.py` records the instructions that
  run from one visit of an address to the next; taken from the minifying writer's call of
  the float writer in each library, on the same numbers, and aligned by mnemonic, the
  two float writers are the same operation in 232 of 279 steps for a number of
  `canada.json`. The steps only TJSON has are the ones to read: the exponent field masked
  a second time (`mov`, `and`) and the rounded-down significand taken as `hi - mod`
  (`mov`, `sub`) where yyjson's compiler has it from the quotient. Both compilers share a
  back end, but the fold of `hi - hi % 10` happened for C and not for Swift, and a value
  used once as `UInt32` and once as `Int` was computed for each. Writing what the C
  compiles to, and not what the C says, took four instructions off every number
  (section 6, 8dd91e4). An instruction count that is level with yyjson's says nothing
  about this: the port was one instruction under yyjson with the four in it.
- **A test put first is paid by the input that fails it.** Pairs of spaces in the
  incremental reader's white space, tested before the byte test, made a run of one space
  one test longer, and the documents whose values are one space apart lost 1 to 11 points
  on three kinds while `citm_catalog.json` gained 30 (section 6). The byte test the
  common short case needs goes first, and the pair loop starts behind it.
- **Writing a float's digits where they end up was slower than moving them.** yyjson
  writes the digits and then moves sixteen bytes up by one for the point, a load that
  cannot be forwarded from the two-byte stores under it. With the move taken out and
  nothing in its place (wrong output, timing only) `write-minify canada.json` read about
  3 points higher on the development machine; with the first two pairs written twice at
  places chosen from where the point falls, which needs no load, it read 98–102% against
  103–107% for the build with the move in the same session, ten instructions a number
  more. Measured on the development machine only, and not kept.
- **`@inline(__always)` is a request.** `ptrMutObjGet` carried the attribute and was a called
  function all the same, with its own prologue, for every token of every mutable pointer
  lookup; nothing in the build says so. `@_transparent` inlines it. To check the rest:
  `nm tjson-bench | grep ' [tT] \$s5TJSON'` against the list of functions that carry the
  attribute. Of 486 such functions the others with a symbol are merged thunks (`…Tm`),
  `mutObjPut`, which is inlinable and public, and `ptrNewKey` on the path that adds a key.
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
- **The Skylake jump erratum on Intel Macs.** Intel's microcode for erratum SKX102 keeps a
  conditional jump (or a fused compare-and-jump) that crosses or ends on a 32-byte boundary out of
  the decoded-uop cache; a hot loop that contains one is decoded again on every pass. On ELF,
  `-mbranches-within-32B-boundaries` (clang) and `-Xllvm -x86-branches-within-32B-boundaries`
  (swiftc) pad such jumps away. For Mach-O the LLVM in the Swift 6.4 toolchain accepts both options
  and changes nothing: the object is byte for byte the same (LLVM 18 still pads Mach-O). So on a
  Skylake-family Mac both yyjson and TJSON carry unmitigated jumps on their hot paths, each in
  different places, and single rows swing by ten to twenty percent in either direction with code
  placement alone. Section 5 has the experiment. An earlier version of this file listed the erratum
  as ruled out because building with those options changed no row on Coffee Lake; the options had
  simply done nothing. Check that a flag changed the binary before concluding from a measurement
  that it made no difference.
- **Sinking past an early exit**: the optimizer moves a computation below a branch that leaves
  early when only the fall-through path uses it. For the high half of a 128-bit multiply-add that
  separated the two halves, so the carry had to be saved in a register across the branch and the
  add-with-carry became three instructions on the critical path. Merging the exit with the next
  one, which needs the high half, kept them together (`f64BinToDec`).
- **A call per value.** A recursive function that is entered once per JSON value spends most of
  its instructions on the call, the return and saving registers, and on a Xeon 6975P-C (Granite
  Rapids) its speed depends on where its blocks land. `mut-mut-copy` was instruction for
  instruction the C function (callgrind: 33.4 M instructions against C's 32.6 M plus its memcpy
  calls on `citm_catalog.json`) and yet read 72–91% of C on `canada.json` on that CPU, while two
  builds of yyjson read 80–94% against each other on the same row. Rebuilding the same Swift source
  with `-Xllvm -align-all-blocks=4` moved that row to 98% or more on the runner and from 104–112% to
  121–126% on the development container; `-align-all-functions=6` moved it to 89–100% there. What
  was checked on the way: the two sides allocate the same sizes at the same addresses (malloc log);
  copying the other side's source document changes nothing (`TJSON_BENCH_SOURCE`); replacing the
  inlined short-string copy by `memcpy`, or by a branch-free copy, does not close the gap; glibc's
  AVX-512 `memmove` branches on short lengths just as `copyBytes` does. The remedy was not a
  layout flag but removing the call for leaf values (section 6).
- **Fusion on AMD.** A Zen core fuses `cmp` or `test` with the conditional jump after it unless
  the instruction has both an immediate and a displacement. `test byte ptr [table + char], imm` has
  no displacement in general, but r13 (and rbp) cannot be a base register without one: the encoding
  forces a zero displacement byte. The compiler keeps the table pointer in a register that
  survives calls, and in `incrRead` on x86-64 Linux and macOS that register is r13, so every such
  test in that function was two macro-operations where C's is one. The `fuse` job counts them (110
  of 213 in `incrRead` with a pointer subscript, 0 in `yyjson_incr_read`, 4 of 210 now). The proof
  is the `swap-base` hand build, which exchanges base and index of those tests in the assembly and
  changes nothing else: on an EPYC 7763 the `incr` groups went from 109.1% to 112.7% of C and the
  six lagging rows gained 4 to 7 points each, while `read`, whose table is in another register,
  did not move. What does not work: making `incrRead` a method of a struct that holds the state
  pointer, in the hope that `self` would occupy r13 (a struct `self` is an ordinary argument).
  What does: computing the address as `UInt(c) &+ UInt(bitPattern: table)`, which the instruction
  selector turns into base = character, index = table.
- **The order of base and index is not a cost in itself.** The `table-base` hand build exchanges
  them the other way in every byte test of TJSON (208 instructions, same lengths) and measures the
  same as the plain build on Zen 3, Zen 4 and Granite Rapids (`read` 99.9% against 99.9%, `incr`
  109.1% against 109.1% on an EPYC 7763). Only r13 or rbp as the base matters.
- **The same source change in opposite directions.** Addressing character-first in the main
  reader as well cleared nothing there and cost 2 to 5 points on Windows on AMD (`read
  github_events.json` 97% → 95% on an EPYC 7763, `read-in-place twitter.json` from over 98% to 93%
  on an EPYC 9V74) although the two builds of `readRootPretty` differ, per the `dump` job, only in register
  names, in the order of the two address registers, and in where a few spills sit. On the same
  machines it helped the `incr` groups (`numbers.json` 95% → 98% and over). That is why the
  character-first form is confined to `incrRead`, where its effect has a known cause.
- **A cheaper loop is only cheaper if the compiler keeps it.** A whitespace loop that compares
  against a space in a register and consults the table only when the run of spaces ends was worth
  5 points on `incr citm_catalog.json` on Zen while the table test could not fuse. Once it could,
  the same source compiled to a load, a compare, a jump, a table test and a jump for every byte,
  and `read citm_catalog.json` fell from 101% to 92% on Granite Rapids. yyjson's loop is back.
- **A cursor in memory is a dependency chain.** A loop that allocates from a pool by loading the
  cursor, storing it back and loading it again for the next element runs at the speed of
  store-to-load forwarding. Keep the cursor in a local. The differential harness compares the
  pool's state with yyjson's after every operation, including after an allocation failure it
  armed, so the local has to be written back before the pool grows and on every exit; the first
  version failed `mut`, `ptr` and `patch` with "val pool free 0 != 24".
- **Taken jumps.** Two compilations of one algorithm can execute the same instructions and differ
  in how many of their jumps are taken, and on Zen that difference is time. `read`,
  `read-in-place` and `read-pretty` of indented, string-heavy documents ran at 88–97% of C on Zen
  3, Zen 4 and Zen 5 while callgrind counted 9% fewer instructions for Swift, and stayed there
  through every placement experiment of section 5. `valgrind --tool=callgrind --collect-jumps=yes
  --dump-instr=yes` with `linuxprof/taken.py` gave the reason: for the same passes over
  `apache_builds.json`, yyjson's reader took 454 thousand jumps and TJSON's 528 thousand, four
  more unconditional jumps for every key and value (`linuxprof/jdiff.py` prints exactly those).
  One: the sixteen exits of the indentation skip each add their offset and jump to the common
  code, where C has a single exit because its cursor lives in memory (its address is taken) and
  is brought up to date at every step. Two: the two ways of matching the colon met in a block
  that received the advance as a constant in a register, and the common way got the edge that
  jumps. Three and four: after a string value the reader jumped to a copy of the `",\n"` test
  and from there to a branch shared with every other kind of value. `_fastPath` on the two-byte
  colon match removed the second; testing for the separator where the value is read removed the
  third and fourth. The first remains. A sampling profile had put the excess "right after the
  two-byte matches", which is where these jumps are; it was read as branch mispredictions for a
  long time. Count jumps before reasoning about the predictor.

  Taken jumps of TJSON's reader as a percentage of yyjson's, same passes over the same bytes,
  before these changes and now, for each document as it is, minified and indented by four
  spaces (`jumpboard.sh`):

  | document | as it is | minified | indented |
  | --- | --- | --- | --- |
  | `twitter` | 123.1 → 95.3 | 104.2 → 102.6 | 119.1 → 92.9 |
  | `apache_builds` | 116.3 → 104.0 | 105.9 → 97.5 | 116.9 → 104.1 |
  | `citm_catalog` | 114.2 → 97.4 | 100.5 → 97.1 | 114.2 → 97.4 |
  | `github_events` | 104.1 → 82.5 | 106.4 → 99.7 | 102.6 → 82.0 |
  | `update-center` | 106.7 → 100.4 | 106.8 → 100.3 | 126.8 → 101.0 |
  | `instruments` | 112.3 → 93.7 | 104.2 → 101.1 | 113.8 → 87.5 |
  | `gsoc-2018` | 115.7 → 101.0 | 103.0 → 100.9 | 115.9 → 100.8 |
  | `random` | 117.7 → 115.9 | 104.8 → 101.6 | 124.9 → 107.9 |
  | `marine_ik` | 106.9 → 89.8 | 104.5 → 91.3 | 106.5 → 105.8 |
  | `mesh` | 123.7 → 100.5 | 109.9 → 90.0 | 108.9 → 118.0 |
  | `numbers` | 98.6 → 80.8 | 98.6 → 80.8 | 103.5 → 113.0 |
  | `canada` | 130.7 → 126.6 | 113.1 → 109.3 | 111.9 → 110.0 |

  Instructions executed are 75–97% of yyjson's on all thirty-six. What is left: `random.json`
  has a space after every colon and a newline after every comma but no indentation, so it goes
  to the minified reader and takes the whitespace detour twice per pair, four jumps where C's
  layout takes two (`read random.json` is 97–126% of C on the eighteen machines). `canada.json`
  has not been looked into; it reads at 105–117% as it is and at 99.5–109% indented. And
  indented arrays with one number to a line (`mesh` and `numbers` in the last column) got one
  jump worse: the compiler now lays out the `",\n"` match after an array value as the taken
  side of its branch. A `_fastPath` on that match restores the old count (103.5% and 108.9%)
  and was measured on the runners (`reader-f-*.txt`): up to five points better for those two
  rows on Zen 5, Granite Rapids, the M1 and Neoverse-N2, four to seven points worse for
  `read-pretty numbers.json` on Zen 4 under Windows and for `read marine_ik.json` on Zen 3,
  the three groups between 1.4 points down and 2.9 up, and `read-pretty numbers.json` on Zen 3
  went from 93.4, 102.0 and 100.1% at three placements to 95.7, 100.4 and 95.8%. It was left
  out. The benchmark rows are in section 5.
- **One body, two functions.** `readRoot(pretty:)` was `@inline(__always)` into `readRootMinify`
  and `readRootPretty`. An always-inline body is optimized once, with `pretty` unknown, before it
  is copied into its callers, so the two readers were not independent: the separator test added
  under `if pretty` grew `readRootMinify` from 0x653c to 0x69fa bytes, cost it 3% more
  instructions on `mesh.json`, and `read mesh.json` fell from 99% to 94% on Zen 3 and Zen 5 and
  from 107% to 96% on an Apple M1. Other ways of writing the test had the same effect. With
  `@_transparent` the body is inlined before any optimization and each reader is compiled with
  `pretty` a constant; an edit to one path now leaves the other reader byte for byte the same
  (compare `llvm-nm -S` sizes of the two after every edit). The same holds for any function
  specialised by a constant argument: `writeRootContainer` is built the same way and was left
  alone because its four writers take no more jumps than C's.
- **Block layout answers to the whole function.** With the two readers separate, the minified
  one took two more jumps per key and value than C on string-heavy input (`read-minified
  twitter.json` 92–97% on Zen 3 and Zen 5). Testing for the comma right after a string value
  fixed those documents and, in the same build, re-laid the unrelated number path of arrays:
  8.1 million taken jumps on `mesh.json` became 11.4 million. The same test after a number in an
  array, in the minified reader only, brought it back to 8.1 million. Nothing in the source predicts this. After any edit to
  one of the state machines, count jumps on all the documents again (minutes, deterministic,
  on any machine) before spending an hour of runner lottery on a benchmark. What had no effect:
  the order of the `case`s in the source, and replacing `fallthrough` by `st = ...; continue`.
- **A count is as good as its documents, and belongs to one compilation.** Two more edits went
  in on the jump count alone and came out again after the runners had measured them
  (`reader-e-*.txt`: the reader with both, with each, and with neither, on one machine).
  The `",\n"` test after a number in an array of the indented reader lowered the count on the
  nine documents then scored (indented `numbers.json` 113% to 106% of C, `mesh.json` 118% to
  111%). `marine_ik.json` was not among the nine. It is an indented document whose arrays are
  written on one line, so the test fails for every number, and the way on from there had been
  laid out with two more jumps: 110% of C's taken jumps with the test, 90% without, and `read
  marine_ik.json` ten points lower on Zen 3, Zen 5, Granite Rapids, Neoverse-N2 and the Intel
  Mac. That is where the `read marine_ik.json` rows of 93–95% on the Xeons came from in the one
  full run made with it. The second edit was `_slowPath` on the loop over zeros after a decimal
  point, where yyjson has `unlikely`. It lowered the count on `numbers.json` from 81% to 75% in
  the Linux build and under Windows `read-pretty numbers.json` read 97–104% with it and 108–115%
  without (EPYC 7763, two machines that agreed to the point). The Windows build is
  another compilation, with other registers free and another layout, and a count taken on the
  Linux binary says nothing about it. So: score all twelve documents in all three forms
  (`jumpboard.sh` does by default now), and then put the edit under a compile flag and compare
  both forms on runners of each system (`variants` and `hand_build defineNAME`) before it stays.
  Nor does a count carry from one processor to the next on the same binary: forms D and E
  of the last reader entry of section 6 lowered the taken jumps of indented `marine_ik.json`
  from 105.8% of C's to 103.2% and 104.4% and left its instructions where they were, and
  the Xeon 6975P-C read it five and three points slower on four machines out of four;
  on thirteen Zen 4 the first cost it 5.5 points and the second gave it 2.
- **Do not turn a predicted branch into arithmetic on the cursor.** The first attempt at those
  jumps was branch-free: the length of the indentation from one 64-bit load, an exclusive or and
  a count of trailing zeros, and the optional space after a colon as a compare and an add. It had
  fewer instructions and fewer jumps than either reader, and on Granite Rapids `read` fell by 7
  to 17 points (`instruments.json` 97% to 80%, `marine_ik.json` 97% to 85%, `apache_builds.json`
  101% to 94%). A parser's critical path is its cursor. Behind a predicted branch the processor
  already knows where the next token starts; behind arithmetic it has to wait for the load, the
  count and the add.
- **A row that sits still is worth counting.** `write-float numbers.json` on the EPYC 9V45
  under Linux read 99.2–99.8% for three heads, half a point under, and passed for
  placement because single rounds reached 100% (in one build of four, where yyjson's own
  copy happened to be slow). It was two instructions of 183: an address computed before a
  branch for the paths that seldom run (section 6, d237e14). Three signs told it from
  placement: the ratio was the same to a few tenths on every machine and in every round;
  it stayed there through seven placements of TJSON's code; and the control moved with
  yyjson's placement while the row moved only with yyjson. `instrhist.py` (section 9) on a
  callgrind profile shows such a difference in a minute. A binding at the top of a
  function (`let d = t.digit`) is computed where it is written when more than one path
  uses it, whether or not the hot path does.
  The converse was measured with the same commit: on the Xeon 8370C under Linux
  `write-float canada.json` fell by a point when its function lost two instructions, and
  reads 100.7–100.9% in another build of the same sources. There the row moves with the
  build, by two points over nine builds, which is the sign that was missing on
  the EPYC 9V45; a count of instructions settles a row that sits still and says
  nothing about one that does not.
- **Placement has more than one dimension** (this was "One function, three placements").
  `write-float` of `numbers.json` read 90% of C on an EPYC 9V74 under Linux and 96–106%
  everywhere else, with the same instructions as C and the control group at 98–102%. Section 5
  has what settled it: the row sat at 88–90% at all four shifts of TJSON on three machines, and
  went away when an unrelated change to the benchmark moved both libraries by 21 KB, as did
  `write-minify numbers.json` on an EPYC 9V45 (94.2% at all four shifts, 98.4% after). So a row
  can be constant across one kind of move and still be placement. A shift moves no address by
  more than 48 bytes and keeps every distance inside TJSON; what these rows react to is in what
  it keeps. Use `shiftN` and `baseN` together before calling a row real, and
  look for a cause in the instructions (the two lessons above, the fusion lesson) only for rows
  that survive both.
  The cleanest case came with the last A/B (`writers-c-*.txt`): the build with the change to the
  mutable minifying writer and the build without it contain the same `writeNumbersPretty`,
  `writeNumbersMinify` and `mutWriteNumbersMinify`, instruction for instruction
  (`linuxprof/fnnorm.py` on local builds of both, no line differs), 5,264 bytes apart. On three EPYC 7763
  machines `write-pretty numbers.json` read 102.1–103.4% in one and 95.7–96.0% in the other,
  `write-minify numbers.json` 98.6–98.7% and 104.2–104.3%, `mut-write-minify numbers.json`
  101.1–101.3% and 98.7–99.1%. On that processor a number loop is worth four to seven points
  either way for where it lands, the three machines agree to half a point about which way,
  and no single build has all of its number rows on the good side.
- **Indexed loops on AArch64.** yyjson's four-byte string scan reads four bytes one by one and
  copies them with a 32-bit load and store. For that source the Swift compiler indexed the loop
  on AArch64 (two extra adds for each pass, 20 instructions against C's 18) and counted the tail
  loop down with `sub; cmp; b.gt` where C has `subs; b.ne`. One 32-bit load with the bytes taken
  from the register, and `while src < end` for the tail, removed both: `write-escape
  instruments.json` on an Apple M1 96.5% to 98.7%, and 3 to 4 points on most `write-escape` rows
  on a Cobalt 100. The same source measured 2 to 6 points worse on three rows on Zen 4 and Zen 5
  at every placement and no different on Granite Rapids, so it is compiled for AArch64 only and
  x86-64 keeps the byte loads.
- **`copyBytes` against `memcpy`** for copied strings: the inlined copy of up to 16 bytes is worth
  13–70% on string-heavy documents in `imut-mut-copy` on Granite Rapids and Zen 4 (measured by
  swapping it for `memcpy`). Keep it.
- **The register of a pointer can be a property of the processor.** On Intel's Granite
  Rapids and Emerald Rapids a loop that reads a buffer through `rbp` runs unlike the same
  loop through `rbx`, with nothing else changed, when the buffer is not in the first-level
  cache: on a freshly copied 3 MB it takes 10 to 45% less time over one long string on
  Granite Rapids and 15% more on Emerald Rapids, 7 to 33% more over strings of 250 to 4,000
  bytes on both, and 3 to 10% more on a buffer that was read once. The length of the instructions and the alignment of the loop change nothing, and
  on Zen 3, 4 and 5 the two loops are the same to a microsecond (section 5, the Xeon
  6973P-C, and `replica_loops.c`). clang hands `rbp` out as an ordinary register on Windows
  and keeps it as the frame pointer under SwiftPM on Linux, so the two C builds of yyjson
  differ in this and the Swift builds do not. Two things follow. A row that is under 100% on
  one family of processors and one operating system can be the C side being unusual; build
  the C side another way before changing the Swift side. And a control of C against its own
  copy does not catch it, because both copies have the register: the control showed that
  placement was not the cause, and the replicas found what was.
- **A call in a hot function is paid for where it is not made.** The readers are
  functions of 25 KB whose state fills the callee-saved registers. A call added to the
  string loop, even one marked unlikely, and even one whose result ends the string, made
  the register allocator keep the pointer to the current value and one more value in the
  frame through the whole of string reading, on documents that never make the call: two
  to four more loads and stores a string, and 7 to 12% on an EPYC 9V74 (section 6, the
  entry on documents of long strings). `tools/stacktraffic.py` counts them. A change to
  one of these functions that adds a call site should be measured that way before it goes
  to a runner, and a second instance of the function is the form that leaves the first one
  alone, when the body is already a transparent function (`readRoot`). Where it is not
  (`incrRead`), making it one changes the code of the instance there was, and the second
  instance has to be a copy in the source (`incrReadLongStrings`, section 6).
- **`<=` on two pointers can be a call.** `readStrOpt` is transparent and ends up inside
  the readers. In the first build of the second pair of readers its loop
  `while src + 8 <= eof` compiled to a call in every iteration (`src + 8` and `eof` in, a
  `Bool` back) with the loop's five constants loaded again after it, and
  `gsoc-2018.json` read at 119–127% locally; written `while eof - src >= 8` the loop is a
  subtraction and a compare, and the same rows read 130–138%. In a later build of nearly
  the same sources the `<=` form was inline, so whether the generic comparison is inlined
  depends on what else is in a function of that size. The subtraction cannot become a call,
  and the two loops are written that way. The inline eight-byte loop that was tried and
  given up before the out-of-line forms (83–88% on strings of sixteen bytes) was written
  with `<=`; whether it had the call was not checked.
- **A test of a pointer's bits is not a test the optimizer can drop.** `isSome` compares
  the bits of an optional pointer so that a `_fastPath` around it reaches the branch (the
  entry on the nil checks above). The price is that the test survives where `!= nil` would
  have folded: a caller that passes a pointer that is not optional wraps it in `.some`, the
  switch over that is gone before LLVM sees it, and the comparison of bits is not, because
  nothing tells LLVM that the address is not zero. In `mutValOneStr` that left a test of the
  string pointer in every loop that creates strings, and under Linux on arm64 a load hoisted
  above it besides (section 6, ddbcb9d): two instructions of fifty, and 1 to 4% on the
  Neoverse-V3. Use `isSome` for a pointer that callers really pass as an optional they do
  not know (the document, a value) and `!= nil` for one they usually know (a string, a
  key's bytes). A row that reads the same in every build, to a tenth of a point, is the
  sign to list both loops and count.
- **Exchange the places of two loops before calling a row placement, and after.** Another
  build that reads 100% shows that the instructions can run at C's speed; it does not show
  what the default build lost. `obj-iter mut_obj_iter 8 keys` on the Neoverse-N2 was that
  kind of row for four heads. Its two closures are the same twenty-eight instructions,
  branch for branch, so one build was made with each closure started where the other one
  starts in the default build (`placeSUFFIX@BYTES`, section 9; the addresses come from an
  `addr` job, not from a `dump`, which prints offsets within an object file). The row went
  from 95.0–99.3% in thirty rounds of thirty to 102.2–104.3% in nine of nine: the slow loop
  is the one whose first instruction is the last of a 64-byte line, whichever library it
  walks. Sixteen offsets for each side then found two slow ones, 28 and 60, the last slot
  of a 32-byte block, and the cost is the same third of a nanosecond for each entry of the
  loop with 8 keys and with 64, about one period of the clock
  (`obj-iter-places-28cc8b4-linux-aarch64-neoverse-n2.txt`). That is what a proof of
  placement looks like: the same instructions, the two places exchanged, and the gap
  changing sides.
- **A row that no move of its loop changes is the loop.** `build object add 200k
  strn/uint` on the EPYC 9V45 read 99.2–99.8% for five heads, half a point under, and
  another build read 111%, so it passed for placement. With its two closures moved as
  wholes to eight pairs of places on three machines it read a median of 99.6–99.7% at
  every one, the two sides' times moving together
  (`build-places-28cc8b4-linux-x86_64.txt`). So the loop was counted: sixty instructions
  a pass on both sides, and three taken jumps for yyjson's one, because the form of the
  nil checks that Linux on x86-64 compiled laid the paths for nil out inside the loop
  (section 6, 1a1680c). The earlier count of instructions had come out equal and stopped
  there. Count taken jumps as well, per pass, and read the loop in the order it runs
  (`linuxprof/looporder.py`; `taken.py` gives the totals). In a
  callgrind profile `jcnd=` lines exist only for conditional jumps that were taken at
  least once, so they count taken jumps and not conditional jumps.
- **Set C against itself under the same treatment.** When padding one block of TJSON's
  float writer moved `write-float canada.json` on the Xeon 8370C from 97.8–98.2% to
  100.3–100.8%, the question left was whether TJSON's code was unusually fragile. The
  control copy of yyjson's writer was given the same padding (`cblocks-LO-HI`): against
  yyjson as built it reads 99.7–100.5% unchanged, 100.5–101.6% with any one of ten blocks
  moved, and 97.1–97.8% with two short instructions put before its `tzcnt`
  (`write-float-c-placement-1900be5-linux-x86_64-xeon-8370c.txt`). One C function is four
  and a half points faster or slower than itself on that processor through four bytes,
  which is more than the row's gap, and on that row TJSON executes 98.9% of yyjson's
  instructions and takes 90.9% of its jumps.
- **When two loops are the same instructions, exchange what is left.** After the nil
  checks had one form, `build array append 1M uint` still read 93–95% in the default build
  on the EPYC 7763, with thirty-five instructions and one taken jump a pass on both sides.
  Moving each closure every eight bytes showed yyjson's loop at two speeds 5% apart and
  TJSON's at the slower one everywhere, which looked like a difference between the loops.
  Two were left: how one store addresses the pool cursor, and the order of the blocks.
  Each was exchanged in the assembly (`editNAME` of hand-build.sh) with the other held.
  The store changed nothing on either side. With yyjson's order TJSON's loop reached the
  faster speed at one place of five and the row read 105.5–106.2%. And the control row,
  whose two sides the compiler had merged into one function holding yyjson's loop byte
  for byte, ran at the faster speed in the builds that left it alone and the slower in
  those that moved it (`build-places-1a1680c-linux-x86_64.txt`). Three things to keep:
  an edit of the assembly tests one detail where a change of the source would move ten;
  a control row whose sides are merged still tells the loop's absolute time, which is
  worth reading across builds; and before concluding that the plain build and a build
  that puts the same bytes at the same offset of another page differ, read both
  addresses on the machine that measures. This entry once drew that conclusion, from
  the development container's addresses, which are 16 bytes above the runners'; with
  the runners' addresses the loop's two speeds follow its offset within a 64-byte line
  at every address tried (`build-places-c4a36a5-linux-x86_64-epyc-7763.txt`).
- **When the order of two loops' blocks differs, read the branch weights.** The order
  that the exchange above pointed to was the compiler's, and the two closures were the
  same Swift loop, so no change of the source looked able to reach it. The compiler lays
  blocks out by the weights on the branches, and the IR shows them: `swiftc -emit-ir`
  on the benchmark and `tools/irbr.py` print each conditional branch of a closure with
  its weights. One branch had a hint on TJSON's side that yyjson's did not have, from a
  `_fastPath` on a nil check; with it gone the blocks are in yyjson's order
  (section 6, 0d2ac2a). A hint is not free of consequences when the other side has none:
  the comparison is against what the C compiler was told, not against what is likely.
  The same was true of `object add` (f5bea5f), and there it was nearly missed twice:
  the row had read 100.4% at the commit before with the same instructions, so it passed
  for placement, and the form that fixes it had been built once and dropped because a
  diff of the two whole closures still showed differences. Judge a loop by the loop in
  the order it runs (`linuxprof/looporder.py`), and when a row is under 100% at most
  places and level at one, exchange the places before calling it placement: this one
  kept TJSON's loop 1.5% behind at both.
- **A source change measures placement for every function it does not touch.** 0d2ac2a
  changed six functions of the benchmark binary and left 1,598 with the same
  instructions (`tools/fndiff.py`), so the runs before and after it are a measurement of
  what an address is worth for every row that runs only those. In the default build the
  same instructions read 111.5–112.4% and 90.7–93.8% (`ptr-get marine_ik.json`, Xeon
  6975P-C), 121% and 94–95% (`ptr-get nested depth 48`, Xeon 8370C), 95–99% and 105–107%
  (`read apache_builds.json`, EPYC 9V45)
  (`placement-1a1680c-0d2ac2a-linux-x86_64.txt`). Run `fndiff.py` and `twoheads.py`
  after any change before reading a moved row as the change's doing.
- **Apply the test to the control as well.** The control groups set yyjson's second copy
  against yyjson. Over every row with a control, the copy is under 100% of yyjson in the
  default build on 31–42% of the rows of a Linux x86-64 machine and under 95% on 1–5%;
  TJSON is under 100% on 0.3–5.3% and under 95% on 0–0.6% (`tools/ctldist.py`, the same
  file). A bar of "100% on every row of every machine" is one that C does not clear
  against itself, and the size of what C misses it by is the size of what placement
  explains.
- **An instruction that only one stage pays for says which stage the code is in.** Without
  counters, whether a loop is served by the legacy decoder or by the decoded cache can
  still be asked: an instruction with a length-changing prefix (`66 a9 34 12`, `test ax,
  0x1234`) stalls the predecoder for about three cycles each time it is decoded and costs
  nothing when it comes from the decoded cache. Put on the path of every number in either
  float writer (`insertF-B-HEX`, `cinsert-B-HEX`) it cost nothing on the Xeon 8370C, where
  a no-op of the same length is the comparison, so the 16-byte period of that row is not
  the predecoder's, which an earlier results file had said it was.
- **A hint is measured on the platform it was found on, and no further.** f5bea5f moved
  the hints of `mutObjAdd` to where yyjson's compiled code carries weights. That was read
  from the IR for Linux on x86-64 and measured there, where it was worth 6% on one
  processor and 20% on another, and it went in for every platform. On an Intel Mac the
  same change cost 6% and on an Apple M1 it cost 6% of a lead (section 6, c4a36a5). The
  order the compiler gives a loop's blocks comes from the weights, the weights on the C
  side come from another compiler on each platform, and what a processor makes of an
  order is its own. A change of hints is a change for the platforms it was measured on;
  build both forms under a flag and run them on the others before it goes in for them.
- **A hypothesis about one instruction can be tested by taking that instruction's work
  away and nothing else.** Two such tests were run on the float writer of the Xeon
  8370C. That the next number waits on its pointer coming back through the callee's
  push and pop: carry the pointer in a register the callee does not touch
  (`teditswift-f32-val-xmm`), with two no-ops of the same lengths as the comparison.
  At the compiler's placement the row did not move (97.5–98.2% against 97.8–98.4%), so
  that is not what the row is missing there; at the worst placement the same edit took
  it from 94.9–96.0% to 98.7–99.4%, so the pop is part of what placement costs
  (`write-float-value-register-f5bea5f-linux-x86_64-xeon-8370c.txt`). The no-op
  comparison is what keeps such a test honest: two no-ops beside yyjson's own call cost
  yyjson 0.5–0.7% against its unedited copy. That padding moves the row through the
  one load of the writer that depends on stores still in flight, the reload of the
  digits that makes room for the decimal point: turn the load into an address
  computation of the same length (`teditswift-f32-reload-lea`, `ceditc-f32-reload-lea`).
  The three placements stayed five points apart without it, in TJSON alone and in both
  writers, on two machines, and neither writer got faster for losing a load
  (`write-float-reload-ab61500-linux-x86_64-xeon-8370c.txt`). A test of this kind that
  comes back negative is still a result: it takes one named mechanism off the list
  with numbers, which a model fitted to the layouts could not do.
- **A change of the source is not the edit it was modelled on.** The edit of the
  assembly that gave TJSON's `object add` loop yyjson's time on the Xeon 8370C had the
  pool cursor loaded through the document's register and stored through a register
  recomputed in each pass. The source change made to reach it (dcef592) gave the stores
  yyjson's form and one of the two loads another: instruction selection folds
  `document + 0x50` into a load only when the document's register is used elsewhere in
  the same block, and the optimizer had hoisted TJSON's second load into a block where
  it is not, which it does not do in clang's IR because the load is unavailable on
  three predecessors there and on one here (one of the three is the path for a null key
  pointer, a test the C function keeps in the loop and TJSON's caller does not need).
  The row still runs at two speeds on that
  processor with the change (section 6). Disassemble the loop the source change
  produces and compare it with the edit before measuring it as if it were the edit,
  and when they differ make the difference itself the next edit
  (`editswift-objadd-load-direct`).
  That edit was then made and measured: with TJSON's second load given yyjson's form
  the row did not move (97.5–98.2% for 97.4–98.6%, one machine, six rounds), so the form
  of the load was never the cause, and the edit that had seemed to show it had changed
  something else at the same time, the number of instructions in the pass
  (`build-object-add-cursor-linux-x86_64-xeon-8370c.txt`, 5).
- **Take the loop out of the benchmark.** When a row of a few dozen instructions a pass
  keeps answering to edits in ways no one mechanism explains, copy both loops byte for
  byte into an assembly file, each at every one of the 64 starts within a line, and time
  them in a program that has nothing else in it (`tools/micro/`, section 9). For `build
  object add 200k strn/uint` on the Xeon 8370C this showed in one run what the hand builds
  of the benchmark had not: either library's loop takes from 10 to 18 cycles a pass by
  its start within the line, the same start giving the same time on every machine, so
  one build of the benchmark is one draw from 64 for each side; averaged over the 64,
  TJSON's loop is 2.9–5.6% slower than yyjson's and 1.9–5.1% faster with one four-byte
  no-op added to its pass, where yyjson's pass has an instruction TJSON's does not need
  (`build-object-add-loop-alone-c4a36a5-linux-x86_64.txt`). Three things make such a
  program worth trusting. Run the functions in a new random order each round: in a fixed
  order each one always follows the same neighbour. Time a chain of known length (four
  multiplications are twelve cycles) beside them, so that the times can be read in
  cycles and a floor of "ten cycles for forty-eight instructions" is recognizable as the
  width of the processor. And set the benchmark's own time for a pass against the
  program's before saying the program models the row: for `obj-iter` on the EPYC 9V74
  the benchmark's walk is faster than the fastest start of the copy, so there it does
  not (`obj-iter-loop-alone-c4a36a5-linux-x86_64.txt`).
- **"The same instructions" has to include the directives between them.** The two
  `obj-iter` closures had been compared instruction by instruction more than once and
  were the same, and the row stayed at 97% on two EPYC kinds through every move of
  either closure as a whole. What differed was in the assembly and not in the
  disassembly's mnemonics: one `.p2align 4` inside the loop of the closure that calls
  yyjson, thirteen bytes of padding that never run, which no start of the other closure
  can imitate because it changes the distance between the outer loop's top and the
  inner loop. Compare the two loops as bytes at offsets from the loop's first
  instruction (`llvm-objdump -d` of both, addresses made relative), and when a
  directive differs give each side the other's (`benchalign`, `benchunalign`) with the
  closures placed so that both loops have the same offsets within their lines. With
  that the row read a median of 100.0% on three kinds of processor in four builds
  (`obj-iter-loop-alone-c4a36a5-linux-x86_64.txt`, section 6). An exchange of the
  directive without the matching placement, tried earlier on another processor, had
  shown nothing.
- **A directive that differs has a cause, and it is in the weights.** The compiler
  does not align blocks at random: it aligns a block inside a loop that the block
  before it does not fall into, unless it thinks the block cold beside the loop's
  header, and what it thinks comes from the weights on the branches in front. Having
  found the directive, the next step is `swiftc -emit-ir` over the benchmark and the
  `!prof` on the branches of the two closures. yyjson's closure had weights on the nil
  check and the type check of the iterator's set-up and TJSON's had none: yyjson's
  `yyjson_mut_obj_iter_init` tests under `yyjson_likely` and the port's
  `mutObjIterInit` had no hint. With the hint the two closures compile to the same 89
  instructions at the same offsets and the row reads 100.0% in the SwiftPM build in
  forty-two rounds of forty-two on the EPYC 7763, where it had read 97.2% at c4a36a5
  and had been explained as placement, which was true as far as it went (section 6,
  ce4c30a). Two closures with the same instructions and different weights
  are not the same code to the compiler; compare the weights before calling a row
  placement, and count the branches that carry one on each side
  (`grep -c '!prof'` in each closure's IR is enough to see a difference).
- **A value kept in memory across a loop is a chain, and processors differ in what it
  costs.** Both libraries keep the value pool's cursor in the document, so every value
  created loads it, adds to it and stores it, and the next load waits for that store.
  What that wait is was measured with the pair alone
  (`store-reload-alone-3a500d3-linux-x86_64.txt`): about one cycle on the EPYC 7763,
  9V74 and 9V45 and on the Xeon 6975P-C, which hand the stored value to the load without
  waiting; one cycle on the Xeon 8573C when a pass has one pair and 2.8 to 5.3 when it
  has two on the same address, by run; and on the Xeon 8370C 7.54 cycles with the load
  ready early and 6.46 with it ready a cycle late. A loop that carries such a chain and
  is also as wide as the processor can take in, as `object add` is at forty-eight
  instructions and two pairs a pass, has a time that depends on how its instructions
  fall around the loads, and that is what "placement" is for that row on those two
  processors. Before treating such a row as a property of the code, time the pair by
  itself on the processor in question.
- **The same bytes of padding are not the same test as one no-op or as four.** On the
  Xeon 8370C four bytes at the top of one block of the float writer read 101.1–101.4%
  as one no-op, 100.4–100.9% as two and 99.5–99.7% as four, and sixteen bytes, after
  which no later instruction has moved within its sixteen, still move the row; yyjson's
  writer does the same against itself (97.4–101.1%)
  (`write-float-noops-c4a36a5-linux-x86_64-xeon-8370c.txt`). So "placement" on that
  processor is not only where the bytes fall: the count of instructions that run
  between two points matters, which is also what the object-add loop shows. A compiler's
  alignment padding is one no-op, and it runs when it is on the path.
- **A function's start within a line is not the finest thing to vary.** Sixteen starts
  four bytes apart gave the number reader on the EPYC 7763 four flat levels, because a
  block aligned to sixteen bytes near the top of the function absorbs any smaller move.
  To move the hot code by less than sixteen bytes, insert inside it, after the last
  aligned block before it; and to tell an answer to addresses from an answer to
  instructions, insert a fixed number of bytes as a varying number of no-ops (next
  item). On that row the second test found what four builds and a profile had not: a
  period of six, the core's dispatch width.
- **To ask whether a row answers to a count, vary the count and hold the bytes.** Ten
  bytes can be one no-op or ten, and every later instruction has the same address
  either way. On the Xeon 8370C the float writer's row, read against k from one to ten,
  repeats with a period of five, the width of that core's allocation, in TJSON's writer
  and in yyjson's (`write-float-noop-count-c4a36a5-linux-x86_64-xeon-8370c.txt`). The
  period names the stage: four would be another core's allocation, six a newer one's.
  The earlier file had the two readings that give it away (five one-byte no-ops change
  nothing, one five-byte no-op does) and they were not read that way at the time. `tools/nops.py <bytes> <count>` prints the bytes, and `insertF-B-HEX` and
  `cinsert-B-HEX` of `hand-build.sh` take them; `ALIGN_FUNCTIONS` names the function
  for the first and `C_ALIGN_FUNCTION` for the second. On the EPYC 7763 the same test
  on the number reader gave six, less exactly
  (`read-pretty-numbers-phase-c4a36a5-linux-x86_64-epyc-7763.txt`). The development container's
  processor (a newer core) shows nothing on the same row (medians of eight rounds from
  103.3% to 104.5% over thirteen builds, with no order in k), so the test has to run on
  the processor in question.
- **A row can change by nine points between two commits that compile the same
  instructions for it.** `readRootPretty` is the same instructions at 1a1680c and at
  c4a36a5 (`tools/fndiff.py` on hand builds of the two: 1,571 of 1,604 functions are,
  the readers among them), and `read-pretty numbers.json` on the EPYC 7763 under Linux
  reads 102.9–105.9% in the default build of the first on four machines and 96.8–97.9%
  in that of the second on six, TJSON's side at 1.54–1.57 GB/s and then 1.41–1.43.
  Before looking for a cause in a row that fell, run `fndiff.py` on the two heads: if
  the function is on the "same instructions" side, the earlier head is already the
  other build of the same instructions that the rule of section 5 asks for.
- **Read an address on the machine that measures.** The development container links the
  same sources with every function 16 bytes above where the runners' build has it (the
  text starts on a 64-byte boundary in the one and 16 bytes short of one in the other).
  Sixteen bytes is the whole of the effect in three rows of section 5, so offsets within
  a line read from the container's build gave two false conclusions there: that a
  function measured the same offset within a line 128 bytes apart at two speeds, and
  that a stand-alone copy of a loop did not predict the benchmark. Both were "the
  processor answers to higher address bits", an explanation that cannot be tested on
  these machines and was accepted for that reason. The `addr` job of `ci-prof.sh`
  prints the runners' addresses and a sampling job prints them with every sample; with
  them the stand-alone map of the `obj-iter` loop gives the row to within about a point
  (96.1–96.9% for 97.2–97.3%, 100.4–100.8% for 100.6–100.9%).
- **A hand build that aligns one function moves everything else.** `phase`, `benchphase`
  and `place` put a function on a 64-byte or 4096-byte boundary plus an offset, which
  raises the alignment of the whole text, and on the runners the text then starts 16
  bytes later than the plain build's: yyjson's functions and the benchmark's move with
  it. Builds of one family differ only in the function named; none of them is the plain
  build with one function moved. yyjson's incremental reader read `citm_catalog.json`
  at 1.82–1.89 GB/s in the plain build and at 1.45–1.49 in every `phase` build on the
  EPYC 7763 for that reason alone.
- **A short loop across two lines of code costs about twice.** A loop of four
  instructions in 16 or 18 bytes that lies within one 64-byte line takes 1.0 to 1.4
  cycles a pass on Zen 3 and Zen 4 and 2.0 to 2.1 when its bytes lie across two lines;
  Granite Rapids pays 1.7 to 2.7 for 1.0 to 1.1 at runs of 8 and 32 passes. The compiler
  aligns some loop heads to 16 bytes and not others (a loop entered by falling into it
  is not aligned), and a loop that is not aligned lies across a line at about one
  function start in four. Both libraries' incremental readers have such loops, so the
  same row can read 95% or 131% by where the linker starts two functions
  (`incr-citm-catalog-loops-c4a36a5-linux-x86_64.txt`). When a function's speed has two
  or three levels by build, look for a hot loop of under twenty bytes and where the
  64-byte boundaries fall in it, in a sampling profile taken on a runner.
- **Why eight byte tests of `IncrementalReader.swift` still have the table as base.**
  `CharacterBaseTables.type1` adds the character to the table's address as integers so
  that the character's register is the base (fusion on AMD, above). The addition is
  `zext(character) + ptrtoint(table)` at every one of the 113 places in the IR of
  `incrRead`, and LLVM keeps that order for two casts; four tests of `incrRead` and four
  of its copy come out with r13 as base all the same, the white-space loops of
  `arrValEnd` and `objValEnd` among them, which are the two states that loop back to
  themselves. In the IR those two differ from the rest in one thing: the state is a
  loop of its own, and the `ptrtoint` of the table stands alone in that loop's
  preheader with the state's two tests as its only users, where 35 other tests share
  one. LLVM's code generator rebuilds an address whose parts are in other blocks than
  the load with the pointer first, which would do this; it was not confirmed. Tried and counted in the assembly, none kept: writing the loop as the loop
  of `objKeyOther` is written (no change); the table's address as an integer in a
  global of its own (the load outranks the cast, the table becomes the base in all 286
  tests, and the form then depends on the register the compiler picks: r12 and r14 this
  time, which need no displacement); the address as an integer argument of `incrRead`
  (table as base in r13 in 219 tests). By itself the loop takes 1.15–1.43 cycles a
  byte on Zen 3 and Zen 4 for yyjson's 1.03–1.14. What the form costs a row was then
  measured with `swap-base`, which rewrites every such test of TJSON in the assembly
  (42 instructions), against the plain hand build, two builds of each and three rounds
  on three EPYC 7763 and three EPYC 9V74 (run 48478733303): nothing on
  `citm_catalog.json`, the row the loops were looked at for (1.79 and 1.79 GB/s in
  blocks of 64 KB on the EPYC 7763, 2.29 and 2.29 on the EPYC 9V74), and 0.8 to 2.7%
  on the documents of numbers (`canada.json`, `marine_ik.json`, `mesh.json`,
  `numbers.json`) and on `gsoc-2018.json`, rows that read 107% to 217% of yyjson as
  built. So the form is a point or two that AMD processors would give those rows and
  the source does not yet have, and it is not part of any row under 100%.
- **Things that were suspected and ruled out**: a tuning mismatch between clang and swiftc (both
  emit `target-cpu=penryn, tune-cpu=generic` for x86_64 macOS and `x86-64, generic` elsewhere); the
  order in which the two documents of a write benchmark are created; the placement of the documents
  and the output buffer (with `TJSON_BENCH_ADDR=1` the benchmark prints them: on macOS both
  libraries' buffers sit at the same page offsets); branch prediction (rows with every string the
  same length, which predict perfectly, showed the same gaps); the allocator (the sampler charges
  malloc and kernel samples to the calling side, and they split evenly).

## 11. Design choices to state plainly

- `uint64` / `int64` return nil when the stored number is out of range (the semantics of
  `yyjson_ptr_get_uint` / `sint`); the plain C getters reinterpret the bits. `uncheckedUInt64` /
  `uncheckedInt64` give the C behaviour.
- A literal value with a literal key on `addString` copies the value unless written
  `as StaticString`.
- The `unsafe_yyjson_*` helpers are internal.
- The reader does something other than what yyjson's does in two places, and in both what
  it accepts, what it produces and what it leaves in the caller's buffer are the same. The
  indented reader steps over the indentation before a closing bracket two spaces at a
  time, where yyjson goes byte by byte. And a document of 256 KB or more that starts with
  long strings is read by a second pair of readers, and by a second incremental reader,
  which test a string's plain bytes eight at a time after the first sixteen (section 6,
  the last three entries on the readers). Documents under 256 KB keep yyjson's string
  loop.
- `incrReadLongStrings` in `Core/IncrementalReader.swift` is a copy of `incrRead` in the
  source, 632 lines, and is meant to be: a body shared by the two changed the code of
  `incrRead` in every form tried (section 6). A change to one is a change to both, and
  `Benchmarks/Scratch/tools/incrsync.py` fails when they differ.
- The managed tier traps on allocation failure; the unsafe tier reports it as C does.
- watchOS arm64_32 is compiled but never run; no runner executes it. wasm32 is the 32-bit target
  that runs the suites.
