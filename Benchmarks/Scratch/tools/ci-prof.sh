#!/bin/sh
# Samples tjson-bench probes on Linux and prints the hottest lines and instructions of each
# implementation. PROF_JOBS is a ";"-separated list of probe argument lists in which IMPL stands
# for the implementation, e.g. "solo Benchmarks/Data/numbers.json 0 IMPL 4000". A job that starts
# with "count " runs under callgrind instead and prints per-instruction execution counts.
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
    for impl in c s; do
        args="$(echo "$job" | sed "s/IMPL/$impl/")"
        echo "==== $args"
        if [ "${args#count }" != "$args" ]; then
            valgrind --tool=callgrind --dump-instr=yes --callgrind-out-file="$tmp/cg.out" "$bin/tjson-bench" ${args#count } > /dev/null 2>&1
            python3 Benchmarks/Scratch/linuxprof/instr.py "$tmp/cg.out" "$bin/tjson-bench" $syntax
            continue
        fi
        PROF_OUT="$tmp/prof.out" LD_PRELOAD="$tmp/libprof.so" "$bin/tjson-bench" $args
        python3 Benchmarks/Scratch/linuxprof/hot.py "$tmp/prof.out" "$tmp/bench.s" "$top"
    done
done
