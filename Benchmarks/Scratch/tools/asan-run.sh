set -u
S=${TJSON_SCRATCH:-/tmp/tjson-scratch}
cd ${TJSON_REPO:?set TJSON_REPO to the repository root}/Benchmarks
swift build -c release --sanitize=address --scratch-path $S/asan-build 2>&1 | tail -1
bin=$(swift build -c release --sanitize=address --scratch-path $S/asan-build --show-bin-path)
json=Upstream/yyjson/test/data/json
num=Upstream/yyjson/test/data/num
tmp=$(mktemp -d)
export ASAN_OPTIONS=detect_leaks=0:allocator_may_return_null=1
run() {
    echo "== $*"
    "$bin/tjson-diff" "$@" 2>&1 | tail -2
}
run read "$json" 40
run write "$json" 150
run mutwrite "$json"
run numbers "$num" 20000
run incr "$json"
run misc "$json" "$num" "$tmp"
run mut "$json"
run ptr "$json"
run patch "$json"
echo "== done"
