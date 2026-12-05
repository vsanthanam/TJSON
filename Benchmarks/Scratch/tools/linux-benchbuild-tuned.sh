set -eu
cd /work/Benchmarks
bin="$(swift build -c release --show-bin-path)"
echo "== default allocator settings"
"$bin/tjson-bench" benchbuild ${BUDGET:-1} | head -4
echo "== no trimming, no mmap (memory reused between runs)"
GLIBC_TUNABLES=glibc.malloc.mmap_threshold=4294967296:glibc.malloc.trim_threshold=17179869184:glibc.malloc.top_pad=268435456 "$bin/tjson-bench" benchbuild ${BUDGET:-1} | head -4
echo "== again"
GLIBC_TUNABLES=glibc.malloc.mmap_threshold=4294967296:glibc.malloc.trim_threshold=17179869184:glibc.malloc.top_pad=268435456 "$bin/tjson-bench" benchbuild ${BUDGET:-1} | head -4
