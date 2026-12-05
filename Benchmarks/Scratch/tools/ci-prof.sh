#!/bin/sh
# Profiles tjson-bench rows on Linux and macOS. PROF_JOBS is a ";"-separated list of jobs, each
# "[count] <dataset.json|all> <seconds> <group>". A job runs the group on that one dataset under
# the sampler in ../linuxprof (a 100 microsecond timer signal on Linux, a spinning thread that suspends the main
# thread every 100 microseconds on macOS) and prints the hottest functions, lines and instructions, then
# every sampled instruction of the two hottest functions. Samples that land outside tjson-bench
# (malloc, the kernel, memcpy) are also counted against the tjson-bench function whose return
# address is nearest on the stack. yyjson and TJSON run alternately in
# the same process, so their sample counts compare directly. With
# "count" (Linux only) the job runs under callgrind instead and prints, for the hottest yyjson
# function and the hottest TJSON function, how often every instruction ran; both
# implementations run the same number of iterations, so those counts compare directly too.
# A job "jcc <name> ..." runs nothing: it lists, for the functions whose symbol contains one of
# the names, the conditional jumps that cross or end on a 32-byte boundary, which Intel's
# microcode for the Skylake jump erratum keeps out of the uop cache.
set -eu
cd "$(dirname "$0")/../../.."
top="${PROF_TOP:-25}"
tmp="$(mktemp -d)"
bin="$(swift build -c release --package-path Benchmarks --show-bin-path)"
syntax=""
if [ "$(uname -m)" = x86_64 ]; then syntax="--x86-asm-syntax=intel"; fi
if [ "$(uname -s)" = Darwin ]; then
    preload=DYLD_INSERT_LIBRARIES
    clang -O2 -dynamiclib -o "$tmp/libprof.so" Benchmarks/Scratch/linuxprof/prof.c
    dsymutil "$bin/tjson-bench" 2> /dev/null || true
    objdump="xcrun llvm-objdump"
    $objdump -d -l --no-show-raw-insn $syntax "$bin/tjson-bench" > "$tmp/bench.s" 2> /dev/null
else
    preload=LD_PRELOAD
    clang -O2 -shared -fPIC -o "$tmp/libprof.so" Benchmarks/Scratch/linuxprof/prof.c -ldl
    objdump=llvm-objdump
    $objdump -d -l --no-show-raw-insn $syntax "$bin/tjson-bench" > "$tmp/bench.s" 2> /dev/null
fi
echo "$PROF_JOBS" | tr ';' '\n' | while read -r job; do
    [ -n "$job" ] || continue
    echo "==== $job"
    if [ "${job#jcc }" != "$job" ]; then
        if [ ! -f "$tmp/raw.s" ]; then $objdump -d $syntax "$bin/tjson-bench" > "$tmp/raw.s" 2> /dev/null; fi
        python3 Benchmarks/Scratch/linuxprof/jcc.py "$tmp/raw.s" ${job#jcc }
        continue
    fi
    count=""
    if [ "${job#count }" != "$job" ]; then
        count=1
        job="${job#count }"
    fi
    set -- $job
    data="Benchmarks/Data"
    if [ "$1" != all ]; then
        data="$tmp/data"
        rm -rf "$data"
        mkdir -p "$data"
        cp "Benchmarks/Data/$1" "$data/"
    fi
    if [ -n "$count" ]; then
        valgrind --tool=callgrind --dump-instr=yes --callgrind-out-file="$tmp/cg.out" "$bin/tjson-bench" "$data" "$2" "$3" 2> /dev/null
        python3 Benchmarks/Scratch/linuxprof/instr.py "$tmp/cg.out" "$bin/tjson-bench" $syntax
    else
        env PROF_OUT="$tmp/prof.out" "$preload=$tmp/libprof.so" "$bin/tjson-bench" "$data" "$2" "$3"
        python3 Benchmarks/Scratch/linuxprof/hot.py "$tmp/prof.out" "$tmp/bench.s" "$top" 2
    fi
done
