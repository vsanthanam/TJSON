set -eu
cd /src
rm -rf /work/Sources /work/Tests /work/Benchmarks/Sources
cp -R Package.swift Sources Tests /work/
cp Benchmarks/Package.swift /work/Benchmarks/
cp -R Benchmarks/Sources /work/Benchmarks/
cd /work/Benchmarks
swift build -c release --swift-sdk swift-6.4.3-RELEASE_wasm --scratch-path /work/Benchmarks/.build-wasm --product tjson-diff -Xlinker -z -Xlinker stack-size=134217728 2>&1 | sed "s/\x1b\[[0-9;]*m//g" | grep -E "error|Build complete" | grep -v "^ *|" | cut -c1-260 | sort -u | head -20
W=.build-wasm/out/Products/Release-webassembly-wasm32/tjson-diff.wasm
json=/src/Benchmarks/Upstream/yyjson/test/data/json
num=/src/Benchmarks/Upstream/yyjson/test/data/num
mkdir -p /tmp/wasm-misc
run() {
    echo "== $*"
    start=$(date +%s)
    wasmkit run --stack-size 1073741824 --dir /src --dir /tmp --dir /work $W "$@" 2>&1 | tail -${TAILN:-1} | cut -c1-300
    echo "   elapsed $(( $(date +%s) - start ))s"
}
for suite in $SUITES; do
    case $suite in
        read) run read "$json" ${READ_N:-3} ;;
        write) run write "$json" ${WRITE_N:-15} ;;
        mutwrite) run mutwrite "$json" ;;
        numbers) run numbers "$num" ${NUM_N:-2000} ;;
        incr) run incr "$json" ;;
        misc) run misc "$json" "$num" /tmp/wasm-misc ;;
        mut) run mut "$json" ;;
        ptr) run ptr "$json" ;;
        patch) run patch "$json" ;;
    esac
done
