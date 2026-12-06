#!/bin/sh
# usage: hand-build.sh <out-dir> [pad-swift] [pad-c] [swap-base] [table-base]
# Builds tjson-bench without SwiftPM, through assembly, so that an assembler of our choosing lays
# the code out. With pad-swift or pad-c, that side's functions start on 32-byte boundaries and
# $MC (an llvm-mc that honours --x86-branches-within-32B-boundaries for the object format) keeps
# every conditional jump off those boundaries. That is the mitigation for Intel's Skylake jump
# erratum, which the Swift 6.4 toolchain applies to ELF but silently skips for Mach-O. Used to
# test whether a gap on an Intel Mac is that erratum: pad one side and see whether the gap moves.
# With swap-base, every byte test or compare of TJSON that has an immediate and addresses memory
# as r13 plus an index register is rewritten to use the index register as the base. r13 as a base
# needs a displacement byte, and AMD processors do not fuse a compare that has both a displacement
# and an immediate with the jump after it; the rewritten instruction has none. Used to test
# whether a gap on Zen is that missing fusion.
# With table-base, every such test whose base is a scratch register and whose index is rbx, r12,
# r14 or r15 (the registers a table pointer lives in across calls) gets the two exchanged, so the
# table becomes the base. Nothing else in the instruction changes, not even its length. Used to
# test whether the order of base and index alone matters to a processor.
set -eu
out="$1"
shift
pad_swift=""
pad_c=""
swap_base=""
table_base=""
for arg in "$@"; do
    case "$arg" in
        pad-swift) pad_swift=1 ;;
        pad-c) pad_c=1 ;;
        swap-base) swap_base=1 ;;
        table-base) table_base=1 ;;
    esac
done
cd "$(dirname "$0")/../../.."
mkdir -p "$out/maps/CYYJSON" "$out/maps/CYYJSONControl"
mc="${MC:-llvm-mc}"
cc="$(dirname "$(command -v swiftc)")/clang"
if [ ! -x "$cc" ]; then cc=clang; fi
triple="$(swiftc -print-target-info | sed -n 's/.*"triple": "\(.*\)",/\1/p' | head -1)"
src="Benchmarks/Sources"

assemble() {
    if [ -n "$2" ]; then
        "$mc" -filetype=obj -triple "$triple" --x86-branches-within-32B-boundaries "$1.s" -o "$1.o"
    else
        "$mc" -filetype=obj -triple "$triple" "$1.s" -o "$1.o"
    fi
}

swift_flags="-O -wmo -parse-as-library -module-name TJSON -swift-version 6 -D DifferentialTesting"
if [ -n "$pad_swift" ]; then swift_flags="$swift_flags -Xllvm -align-all-functions=5"; fi
find Sources/TJSON -name '*.swift' > "$out/tjson.files"
swiftc $swift_flags @"$out/tjson.files" -emit-module -emit-module-path "$out/TJSON.swiftmodule" -emit-assembly -o "$out/TJSON.s"
if [ -n "$swap_base" ]; then
    sed -E -i.orig 's/^([[:space:]]+(test|cmp)b[[:space:]]+\$[^,]+, )\(%r13,%(r[a-ds][a-z]|r[89]|r1[0-24-5])\)$/\1(%\3,%r13)/' "$out/TJSON.s"
    echo "swap-base: rewrote $(diff "$out/TJSON.s.orig" "$out/TJSON.s" | grep -c '^>') instructions"
fi
if [ -n "$table_base" ]; then
    sed -E -i.plain 's/^([[:space:]]+(test|cmp)b[[:space:]]+\$[^,]+, )\(%(r[acd]x|r[sd]i|r[89]|r1[01]),%(rbx|r12|r14|r15)\)$/\1(%\4,%\3)/' "$out/TJSON.s"
    echo "table-base: rewrote $(diff "$out/TJSON.s.plain" "$out/TJSON.s" | grep -c '^>') instructions"
fi
assemble "$out/TJSON" "$pad_swift"

c_flags="-O3"
if [ -n "$pad_c" ]; then c_flags="$c_flags -falign-functions=32"; fi
"$cc" $c_flags -I "$src/CYYJSON/include" -S "$src/CYYJSON/yyjson.c" -o "$out/yyjson.s"
"$cc" $c_flags -I "$src/CYYJSON/include" -S "$src/CYYJSONControl/yyjson_control.c" -o "$out/yyjson_control.s"
assemble "$out/yyjson" "$pad_c"
assemble "$out/yyjson_control" "$pad_c"

printf 'module CYYJSON {\n    umbrella "%s"\n    export *\n}\n' "$PWD/$src/CYYJSON/include" > "$out/maps/CYYJSON/module.modulemap"
printf 'module CYYJSONControl {\n    umbrella "%s"\n    export *\n}\n' "$PWD/$src/CYYJSONControl/include" > "$out/maps/CYYJSONControl/module.modulemap"
swiftc -O -wmo -swift-version 5 -module-name tjson_bench -I "$out" -I "$out/maps/CYYJSON" -I "$out/maps/CYYJSONControl" \
    "$src"/tjson-bench/*.swift "$out/TJSON.o" "$out/yyjson.o" "$out/yyjson_control.o" -o "$out/tjson-bench"
echo "$out/tjson-bench"
