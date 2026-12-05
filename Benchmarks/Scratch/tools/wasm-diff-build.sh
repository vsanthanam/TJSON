set -eu
cd /src
rm -rf /work/Sources /work/Tests /work/Benchmarks/Sources
cp -R Package.swift Sources Tests /work/
cp Benchmarks/Package.swift /work/Benchmarks/
cp -R Benchmarks/Sources /work/Benchmarks/
cd /work/Benchmarks
swift build -c release --swift-sdk swift-6.4.3-RELEASE_wasm --scratch-path /work/Benchmarks/.build-wasm --product tjson-diff 2>&1 | sed "s/\x1b\[[0-9;]*m//g" | grep -E "error|Build complete" | grep -v "^ *|" | cut -c1-260 | sort | uniq -c | sort -rn | head -40
find .build-wasm -name "tjson-diff*.wasm" | grep -v Intermediates | head -3
