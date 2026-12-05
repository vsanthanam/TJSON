#!/bin/sh
set -eu

cd "$(dirname "$0")"

./bootstrap.sh
swift build -c release
bin="$(swift build -c release --show-bin-path)"
json=Upstream/yyjson/test/data/json
num=Upstream/yyjson/test/data/num
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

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

if [ "${1:-}" = "bench" ]; then
    "$bin/tjson-bench" Data "${2:-1}"
fi
