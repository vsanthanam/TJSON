set -eu
cd /work/Benchmarks
swift build -c release 2>&1 | tail -1
bin="$(swift build -c release --show-bin-path)"
"$bin/tjson-bench" /src/Benchmarks/Data 0.4
