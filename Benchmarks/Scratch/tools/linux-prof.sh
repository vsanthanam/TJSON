set -eu
cd /src
rm -rf /work/Sources /work/Benchmarks/Sources
cp -R Package.swift Sources /work/
cp Benchmarks/Package.swift /work/Benchmarks/
cp -R Benchmarks/Sources /work/Benchmarks/
cd /work/Benchmarks
swift build -c release 2>&1 | sed "s/\x1b\[[0-9;]*m//g" | grep -E "error|Build complete" | cut -c1-200 | sort -u
bin="$(swift build -c release --show-bin-path)"
llvm-objdump -d --no-show-raw-insn $bin/tjson-bench > /tmp/bench.s
for impl in c s; do
    PROF_OUT=/tmp/copy-$impl.out LD_PRELOAD=/tmp/libprof.so "$bin/tjson-bench" solocopy /src/Benchmarks/Data/${FILE:-mesh}.json $impl ${ITERS:-6000}
done
