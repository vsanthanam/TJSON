set -eu
cd /src
rm -rf /work/Sources /work/Tests
cp -R Package.swift Sources Tests /work/
cd /work
swift build --build-tests --swift-sdk swift-6.4.3-RELEASE_wasm --scratch-path /work/.build-wasm 2>&1 | sed "s/\x1b\[[0-9;]*m//g" | grep -E "error|warning: |Build complete" | cut -c1-300 | sort -u | head -30
wasmkit run --dir /work --dir /tmp .build-wasm/debug/TJSONTests-test-runner.wasm --testing-library swift-testing 2>&1 | sed "s/\x1b\[[0-9;]*m//g" | grep -vE "^✔ Test|^◇" | head -40
