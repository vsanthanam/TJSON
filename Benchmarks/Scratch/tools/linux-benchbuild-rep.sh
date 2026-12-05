set -eu
cd /work/Benchmarks
bin="$(swift build -c release --show-bin-path)"
for rep in 1 2 3; do
    "$bin/tjson-bench" benchbuild ${BUDGET:-1} | head -${ROWS:-4}
done
