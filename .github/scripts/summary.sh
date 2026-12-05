#!/bin/sh
set -u

echo "## $1"
echo
echo '```'
if [ -f results/environment.txt ]; then
    head -3 results/environment.txt
fi
if [ -f results/unit-tests.txt ]; then
    grep -E "Test run with|error:" results/unit-tests.txt | tail -5
fi
if [ -f results/verify.txt ]; then
    grep -E "^== |^checks:|MISMATCH|error:" results/verify.txt | head -80
fi
echo '```'
if [ -f results/bench.txt ]; then
    echo
    echo "### Benchmark (TJSON speed as a percentage of yyjson)"
    echo
    echo '```'
    grep "geometric mean" results/bench.txt
    echo
    echo "Rows under 99%:"
    awk '/GB\/s/ { r = $NF; sub("%", "", r); if (r + 0 < 99) print }' results/bench.txt
    echo '```'
fi
