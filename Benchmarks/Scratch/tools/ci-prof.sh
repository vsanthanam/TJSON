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
# A job "fuse <name> ..." runs nothing either, and is the one job that also works on Windows: for
# the functions whose symbol contains one of the names it counts, from the object files of TJSON,
# yyjson and the benchmark, the compares of memory with an immediate that sit before a conditional jump, and how
# many of them carry a displacement, which stops an AMD processor from fusing the two.
# A job "dump <name> ..." prints the disassembly of those functions from the same object files.
# A job "addr <name> ..." prints the addresses the linked benchmark gives the symbols whose name
# contains one of the names, which a dump, read from the object files, does not have.
# A job "object <file>" prints the whole disassembly of the object file of that name, with its
# relocations, which is what is left on Windows for the benchmark's private functions: they have
# no symbols there.
# A job "micro <name>" (Linux on x86-64) compiles tools/micro/<name>.c with <name>.S and runs it:
# a loop that stands by itself, for asking a processor a question without either library.
# With PROF_BIN set to a directory, the jobs read the tjson-bench in it and not the package's
# build: bench.yml sets it to each hand build when both a hand build and a profile are asked for.
set -eu
cd "$(dirname "$0")/../../.."
top="${PROF_TOP:-25}"
tmp="$(mktemp -d)"
bin="${PROF_BIN:-$(swift build -c release --package-path Benchmarks --show-bin-path)}"
syntax=""
case "$(uname -m)" in x86_64|amd64|AMD64) syntax="--x86-asm-syntax=intel" ;; esac
python=python3
case "$(uname -s)" in
    Darwin) preload=DYLD_INSERT_LIBRARIES; objdump="xcrun llvm-objdump" ;;
    Linux) preload=LD_PRELOAD; objdump=llvm-objdump ;;
    *) preload=""; objdump=llvm-objdump; command -v python3 > /dev/null 2>&1 || python=python ;;
esac
sampler() {
    [ ! -f "$tmp/bench.s" ] || return 0
    if [ "$(uname -s)" = Darwin ]; then
        clang -O2 -dynamiclib -o "$tmp/libprof.so" Benchmarks/Scratch/linuxprof/prof.c
        dsymutil "$bin/tjson-bench" 2> /dev/null || true
    else
        clang -O2 -shared -fPIC -o "$tmp/libprof.so" Benchmarks/Scratch/linuxprof/prof.c -ldl
    fi
    $objdump -d -l --no-show-raw-insn $syntax "$bin/tjson-bench" > "$tmp/bench.s" 2> /dev/null
}
echo "$PROF_JOBS" | tr ';' '\n' | while read -r job; do
    [ -n "$job" ] || continue
    echo "==== $job"
    if [ "${job#micro }" != "$job" ]; then
        clang -O2 -o "$tmp/${job#micro }" "Benchmarks/Scratch/tools/micro/${job#micro }.c" "Benchmarks/Scratch/tools/micro/${job#micro }.S"
        "$tmp/${job#micro }"
        continue
    fi
    if [ "${job#jcc }" != "$job" ]; then
        if [ ! -f "$tmp/raw.s" ]; then $objdump -d $syntax "$bin/tjson-bench" > "$tmp/raw.s" 2> /dev/null; fi
        $python Benchmarks/Scratch/linuxprof/jcc.py "$tmp/raw.s" ${job#jcc }
        continue
    fi
    if [ "${job#addr }" != "$job" ]; then
        for name in ${job#addr }; do
            nm "$bin/tjson-bench" | grep -F -- "$name" || echo "no symbol matches $name"
        done
        continue
    fi
    if [ "${job#object }" != "$job" ]; then
        find Benchmarks/.build -name "${job#object }.o" | grep -iv debug | while read -r object; do
            echo "$object: $(wc -c < "$object") bytes"
            $objdump -d -r --no-show-raw-insn $syntax "$object" 2>&1 | tr -d '\r'
        done
        continue
    fi
    if [ "${job#fuse }" != "$job" ] || [ "${job#dump }" != "$job" ]; then
        if [ ! -f "$tmp/objects.s" ]; then
            find Benchmarks/.build -name '*.o' | grep -E '/(TJSON|CYYJSON|CYYJSONControl|tjson[-_]bench)(-[tp])?\.build/' | grep -iv debug | while read -r object; do
                $objdump -d --no-show-raw-insn $syntax "$object" 2> /dev/null
            done > "$tmp/objects.s"
        fi
        if [ "${job#fuse }" != "$job" ]; then
            $python Benchmarks/Scratch/linuxprof/fuse.py "$tmp/objects.s" ${job#fuse }
        else
            for name in ${job#dump }; do
                awk -v name="$name" '{ sub(/\r$/, "") } /^[0-9a-f]+ <.*>:$/ { show = index($0, name) > 0 } show' "$tmp/objects.s" > "$tmp/dump.s"
                cat "$tmp/dump.s"
                if [ ! -s "$tmp/dump.s" ]; then
                    echo "no function matches $name; $(grep -c '>:' "$tmp/objects.s") functions in:"
                    find Benchmarks/.build -name '*.o' | grep -E '/(TJSON|CYYJSON|CYYJSONControl|tjson[-_]bench)(-[tp])?\.build/' | grep -iv debug
                    grep '>:' "$tmp/objects.s" | grep -i build | head -n 40
                fi
            done
        fi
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
        $python Benchmarks/Scratch/linuxprof/instr.py "$tmp/cg.out" "$bin/tjson-bench" $syntax
    else
        sampler
        env PROF_OUT="$tmp/prof.out" "$preload=$tmp/libprof.so" "$bin/tjson-bench" "$data" "$2" "$3"
        $python Benchmarks/Scratch/linuxprof/hot.py "$tmp/prof.out" "$tmp/bench.s" "$top" 2
    fi
done
