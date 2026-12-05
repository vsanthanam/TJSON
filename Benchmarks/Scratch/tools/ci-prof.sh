#!/bin/sh
# Profiles tjson-bench rows on Linux. PROF_JOBS is a ";"-separated list of jobs, each
# "[count] <dataset.json|all> <seconds> <group>". A job runs the group on that one dataset under
# the sampler in ../linuxprof and prints the hottest functions, lines and instructions; yyjson
# and TJSON run alternately in the same process, so their sample counts compare directly. With
# "count" the job runs under callgrind instead and prints, for the two functions that executed
# the most instructions, how often every instruction ran; both implementations run the same
# number of iterations, so those counts compare directly too.
set -eu
cd "$(dirname "$0")/../../.."
top="${PROF_TOP:-25}"
tmp="$(mktemp -d)"
bin="$(swift build -c release --package-path Benchmarks --show-bin-path)"
clang -O2 -shared -fPIC -o "$tmp/libprof.so" Benchmarks/Scratch/linuxprof/prof.c -ldl
syntax=""
if [ "$(uname -m)" = x86_64 ]; then syntax="-M intel"; fi
llvm-objdump -d -l --no-show-raw-insn $syntax "$bin/tjson-bench" > "$tmp/bench.s" 2>/dev/null
echo "$PROF_JOBS" | tr ';' '\n' | while read -r job; do
    [ -n "$job" ] || continue
    echo "==== $job"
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
        PROF_OUT="$tmp/prof.out" LD_PRELOAD="$tmp/libprof.so" "$bin/tjson-bench" "$data" "$2" "$3"
        python3 Benchmarks/Scratch/linuxprof/hot.py "$tmp/prof.out" "$tmp/bench.s" "$top"
    fi
done
