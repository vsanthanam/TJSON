set -eu
mkdir -p /work
cd /src
rm -rf /work/Sources /work/Tests /work/Benchmarks/Sources
cp -R Package.swift Sources Tests /work/
mkdir -p /work/Benchmarks
cp Benchmarks/Package.swift /work/Benchmarks/
cp -R Benchmarks/Sources /work/Benchmarks/
cd /work
echo "== swift build (library, debug)"
swift build 2>&1 | tail -3
echo "== swift test"
swift test 2>&1 | tail -4
cd /work/Benchmarks
echo "== swift build -c release (harness)"
swift build -c release 2>&1 | tail -3
bin="$(swift build -c release --show-bin-path)"
json=/src/Benchmarks/Upstream/yyjson/test/data/json
num=/src/Benchmarks/Upstream/yyjson/test/data/num
tmp="$(mktemp -d)"
run() {
    echo "== $*"
    "$bin/tjson-diff" "$@" | tail -1
}
run read "$json" 300
run write "$json" 1500
run mutwrite "$json"
run numbers "$num" 200000
run incr "$json"
run misc "$json" "$num" "$tmp"
run mut "$json"
run ptr "$json"
run patch "$json"
echo "== done"
