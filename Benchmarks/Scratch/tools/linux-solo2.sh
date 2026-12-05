set -eu
cd /src
rm -rf /work/Sources /work/Benchmarks/Sources
cp -R Package.swift Sources /work/
cp Benchmarks/Package.swift /work/Benchmarks/
cp -R Benchmarks/Sources /work/Benchmarks/
cd /work/Benchmarks
swift build -c release 2>&1 | sed "s/\x1b\[[0-9;]*m//g" | grep -E "error|Build complete" | cut -c1-200 | sort -u
bin="$(swift build -c release --show-bin-path)"
for kind in uint strncpy prepend; do
    for rep in 1 2 3; do
        for impl in c s; do
            "$bin/tjson-bench" solobuild $impl 150 $kind
        done
    done
done
