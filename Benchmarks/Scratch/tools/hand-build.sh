#!/bin/sh
# usage: hand-build.sh <out-dir> [pad-swift] [pad-c] [swap-base] [table-base] [phaseN] [benchphaseN] [benchalign] [benchunalign] [placeSUFFIX@BYTES] [editNAME] [shiftN] [baseN] [defineNAME] [blocksF-LO-HI] [cblocks-LO-HI] [insertF-B-HEX] [cinsert-B-HEX] [teditNAME] [ceditNAME] [benchfalignN]
# Builds tjson-bench without SwiftPM, through assembly, so that the assembly can be edited and an
# assembler of our choosing lays the code out. It passes the options SwiftPM passes for a release
# build (debug information, frame pointers, one object per source file, the same order of files and
# objects, position-independent C), so the plain build has the same instructions as the SwiftPM
# build, function for function; check with llvm-objdump before relying on that after a toolchain
# change.
# With pad-swift or pad-c, that side's functions start on 32-byte boundaries and $MC (an llvm-mc
# that honours --x86-branches-within-32B-boundaries for the object format) keeps every conditional
# jump off those boundaries. That is the mitigation for Intel's Skylake jump erratum, which the
# Swift 6.4 toolchain applies to ELF but silently skips for Mach-O. Used to test whether a gap on
# an Intel Mac is that erratum: pad one side and see whether the gap moves.
# With swap-base, every byte test or compare of TJSON that has an immediate and addresses memory
# as r13 plus an index register is rewritten to use the index register as the base. r13 as a base
# needs a displacement byte, and AMD processors do not fuse a compare that has both a displacement
# and an immediate with the jump after it; the rewritten instruction has none. Used to test
# whether a gap on Zen is that missing fusion.
# With table-base, every such test whose base is a scratch register and whose index is rbx, r12,
# r14 or r15 (the registers a table pointer lives in across calls) gets the two exchanged, so the
# table becomes the base. Nothing else in the instruction changes, not even its length. Used to
# test whether the order of base and index alone matters to a processor.
# With phase0, phase16, phase32 or phase48 (ELF only), the functions of TJSON whose mangled name
# starts with one of the prefixes in PHASE_FUNCTIONS (writeF32Raw and writeF64Raw by default) start
# that many bytes after a 64-byte boundary, and the code after each of them resumes on a 64-byte
# boundary, so every other function keeps its place relative to the cache lines whatever the
# number is. Used to test whether a row depends on where one function sits: compare the four.
# Compare them with each other and not with the plain build. These options, benchphase and place
# raise the alignment of the whole text to 64 or 4096 bytes, and where the plain build's text does
# not start on such a boundary (on the hosted runners it starts 16 bytes short of one, and every
# function with it) every function of yyjson, TJSON and the benchmark moves by the difference.
# Read addresses with the `addr` job of ci-prof.sh on the machine that measures, never from a
# build made elsewhere.
# With benchphase0 to benchphase48 the same is done to the functions of the benchmark whose mangled
# name starts with one of the prefixes in BENCH_PHASE_FUNCTIONS, and the benchmark goes through
# assembly like TJSON. The closures of the build and obj-iter groups hold the loops those rows
# time, so this is the test for one of those rows.
# With benchalign, the block named in BENCH_ALIGN_BLOCK as <prefix of a mangled name>:<block number>
# gets the 16-byte alignment the compiler gives some blocks (.p2align 4 before .LBB<n>_<block>),
# and with benchunalign the block named the same way in BENCH_UNALIGN_BLOCK loses the one it has.
# Used when two closures are the same instructions and differ in one such directive.
# With placeSUFFIX@BYTES (ELF only), the function of the benchmark whose mangled name ends in
# SUFFIX starts BYTES bytes after a 4096-byte boundary, and the code after it resumes on a 64-byte
# boundary. It can be given several times. Used to exchange the places of two closures that hold
# the same loop, one calling yyjson and one TJSON: if the row follows the place and not the
# closure, the place is the cause.
# With editNAME, the program edits/NAME.py or edits/NAME.awk rewrites the benchmark's assembly
# before any place option is applied. It can be given several times. Used when two closures hold
# the same instructions and differ in one detail the compiler chose: give one side the other's
# form and see whether the row follows it. c-cursor-direct makes yyjson's `array append 1M uint`
# loop store the pool cursor through the document pointer and a displacement, as TJSON's does,
# swift-cursor-register makes TJSON's store it through a register that holds the cursor's address,
# as yyjson's does, and swift-rotate gives TJSON's loop yyjson's order of blocks, so that with both
# Swift edits the two loops are the same instructions in the same order with the same lengths.
# With shift16, shift32 or shift48, that many bytes of padding precede the code of TJSON, so that
# together with the plain build every function of TJSON is seen at each of the four offsets a
# function can have within a 64-byte cache line, with the same instructions and the same distances
# between them. yyjson and the benchmark stay where the plain build has them. Used to separate the
# rows that are slow in every placement from the rows that are slow in the one placement the
# linker happened to choose.
# With baseN, that many bytes of padding precede the code of yyjson, which moves yyjson, its control
# copy and TJSON together and leaves the benchmark in place. A multiple of 64 keeps every function
# of both libraries at its offset within a cache line and changes only where they sit within a
# page and which address bits they have in common with other code. Used to test whether a row that
# is slow at every shift is slow at every address.
# swift-objadd-load-direct, swift-objadd-stack-load and swift-objadd-nop4 are for TJSON's loop of
# build object add once valPoolGrow has yyjson's parameters: the first gives the second load of
# the pool cursor yyjson's address form (through the document's register and a displacement, where
# the compiler loads through the register that holds the cursor's address; the two encodings are
# the same length), the second adds a load from the stack to every pass, as yyjson's loop has for
# a flag, and the third adds a four-byte no-op in the same place.
# With defineNAME, TJSON is compiled with -D NAME, for a source that keeps two forms of some code
# under #if while they are being compared: build each form at each shift on one machine.
# With blocksF-LO-HI (ELF only), the basic blocks numbered LO to HI, counted from the top of the
# function, of the function of TJSON whose mangled name starts with prefix number F (from 0) of
# ALIGN_FUNCTIONS (writeF32Raw and writeRootMinify by default) start on 16-byte
# boundaries, as -align-all-blocks=4 would start them, and nothing else changes. It can be given
# several times. Used to find which blocks a row that answers to -align-all-blocks answers to.
# With cblocks-LO-HI (ELF only), the same is done to the basic blocks LO to HI of the function
# named in C_ALIGN_FUNCTION (write_f32_raw by default) in yyjson's control copy, and yyjson itself
# stays as it is. The control group of a row then sets yyjson's code against the same code with
# that padding, which is the test of whether a row that answers to padding in TJSON answers to it
# in C as well.
# With insertF-B-HEX (ELF only), the bytes HEX are put at the start of basic block B of that
# function of TJSON, as instructions that run whenever the block does, and with cinsert-B-HEX at
# the start of block B of C_ALIGN_FUNCTION in the control copy. The caller chooses bytes that are
# harmless there. Used to tell which decoder a function runs from: 66a93412 is `test ax, 0x1234`,
# whose operand-size prefix changes the length of the instruction and stalls the predecoder for
# about three cycles when the instruction is decoded and costs nothing when it comes from the
# decoded cache, and a8126690 is `test al, 0x12` and a two-byte no-op, the same four bytes and
# the same flags without such a prefix. Both are harmless where the flags are dead.
# With teditNAME the program edits/NAME.py rewrites each file of TJSON's assembly before any
# padding option is applied, and with ceditNAME it rewrites yyjson's assembly and leaves the
# control copy alone, so the control group then sets yyjson as built against yyjson with the
# edit. swift-f32-val-xmm and c-f32-val-xmm keep a copy of the value pointer in xmm7 across the
# minifying writer's call of the 32-bit float writer and take it back from there, where the
# compiler has it come back through the callee's push and pop of a callee-saved register;
# swift-f32-val-nop and c-f32-val-nop put two no-ops of the same lengths in the same places.
# Used to test whether a row answers to the next number's pointer waiting on that pop.
# swift-f32-reload-lea and c-f32-reload-lea turn the 32-bit float writer's load of the eight
# bytes of digits it has just stored (the copy that makes room for the decimal point) into an
# address computation of the same length, so the function keeps every instruction's place and
# loses that one load; the digits after the point come out wrong, which the benchmark does not
# read. Used to test whether a row that answers to the writer's place answers through that load.
# With benchfalignN the benchmark is compiled with -align-all-functions=N, which puts its
# closures where the SwiftPM build with that option has them, so that an edit can be tried at the
# placement one of the standard builds measured.
set -eu
out="$1"
shift
pad_swift=""
pad_c=""
swap_base=""
table_base=""
phase=""
bench_phase=""
bench_align=""
bench_unalign=""
bench_place=""
bench_edits=""
tjson_edits=""
c_edits=""
bench_falign=""
shift_by=""
base_by=""
defines=""
block_specs=""
c_block_specs=""
insert_specs=""
c_insert_specs=""
for arg in "$@"; do
    case "$arg" in
        pad-swift) pad_swift=1 ;;
        pad-c) pad_c=1 ;;
        swap-base) swap_base=1 ;;
        table-base) table_base=1 ;;
        benchalign) bench_align=1 ;;
        benchunalign) bench_unalign=1 ;;
        place*) bench_place="$bench_place ${arg#place}" ;;
        tedit*) tjson_edits="$tjson_edits ${arg#tedit}" ;;
        cedit*) c_edits="$c_edits ${arg#cedit}" ;;
        edit*) bench_edits="$bench_edits ${arg#edit}" ;;
        benchfalign*) bench_falign="${arg#benchfalign}" ;;
        benchphase*) bench_phase="${arg#benchphase}" ;;
        phase*) phase="${arg#phase}" ;;
        shift*) shift_by="${arg#shift}" ;;
        base*) base_by="${arg#base}" ;;
        cinsert-*) c_insert_specs="$c_insert_specs ${arg#cinsert-}" ;;
        insert*) insert_specs="$insert_specs ${arg#insert}" ;;
        cblocks-*) c_block_specs="$c_block_specs ${arg#cblocks-}" ;;
        blocks*) block_specs="$block_specs ${arg#blocks}" ;;
        define*) defines="$defines -D ${arg#define}" ;;
    esac
done
cd "$(dirname "$0")/../../.."
rm -rf "$out/asm" "$out/bench"
mkdir -p "$out/asm" "$out/bench" "$out/maps/CYYJSON" "$out/maps/CYYJSONControl"
mc="${MC:-llvm-mc}"
cc="$(dirname "$(command -v swiftc)")/clang"
if [ ! -x "$cc" ]; then cc=clang; fi
triple="$(swiftc -print-target-info | sed -n 's/.*"triple": "\(.*\)",/\1/p' | head -1)"
src="Benchmarks/Sources"
common="-O -wmo -g -Xcc -fno-omit-frame-pointer -num-threads 4 -D SWIFT_PACKAGE"

assemble() {
    if [ -n "$2" ]; then
        "$mc" -filetype=obj -triple "$triple" --x86-branches-within-32B-boundaries "$1.s" -o "$1.o"
    else
        "$mc" -filetype=obj -triple "$triple" "$1.s" -o "$1.o"
    fi
}

file_map() {
    printf '{\n'
    while read -r file; do
        printf '"%s": {"%s": "%s/%s.%s"},\n' "$file" "$2" "$3" "$(basename "$file" .swift)" "$4"
    done < "$1"
    printf '"": {}\n}\n'
}

rewritten() {
    diff -r "$out/asm.before" "$out/asm" | grep -c '^>' || true
}

swift_flags="$common -parse-as-library -module-name TJSON -swift-version 6 -D DifferentialTesting$defines"
if [ -n "$pad_swift" ]; then swift_flags="$swift_flags -Xllvm -align-all-functions=5"; fi
find Sources/TJSON -name '*.swift' | LC_ALL=C sort > "$out/tjson.files"
file_map "$out/tjson.files" assembly "$out/asm" s > "$out/tjson.map"
swiftc $swift_flags @"$out/tjson.files" -emit-module -emit-module-path "$out/TJSON.swiftmodule" -emit-assembly -output-file-map "$out/tjson.map"
if [ -n "$swap_base" ]; then
    rm -rf "$out/asm.before" && cp -R "$out/asm" "$out/asm.before"
    sed -E -i.bak 's/^([[:space:]]+(test|cmp)b[[:space:]]+\$[^,]+, )\(%r13,%(r[a-ds][a-z]|r[89]|r1[0-24-5])\)$/\1(%\3,%r13)/' "$out"/asm/*.s
    rm -f "$out"/asm/*.bak
    echo "swap-base: rewrote $(rewritten) instructions"
fi
if [ -n "$table_base" ]; then
    rm -rf "$out/asm.before" && cp -R "$out/asm" "$out/asm.before"
    sed -E -i.bak 's/^([[:space:]]+(test|cmp)b[[:space:]]+\$[^,]+, )\(%(r[acd]x|r[sd]i|r[89]|r1[01]),%(rbx|r12|r14|r15)\)$/\1(%\4,%\3)/' "$out"/asm/*.s
    rm -f "$out"/asm/*.bak
    echo "table-base: rewrote $(rewritten) instructions"
fi
move_functions() {
    for file in "$1"/*.s; do
        awk -v skip="$2" -v names="$3" '
            BEGIN { count = split(names, prefix, " ") }
            /^[^ \t.#][^ \t]*:/ {
                for (k = 1; k <= count; k++) if (index($0, prefix[k]) == 1) {
                    print "\t.p2align\t6, 0x90"
                    if (skip > 0) print "\t.skip\t" skip ", 0x90"
                    inside = 1
                    print "phase " skip ": moved " substr($1, 1, 40) > "/dev/stderr"
                }
            }
            { print }
            inside && /^\t\.size\t/ { print "\t.p2align\t6, 0x90"; inside = 0 }
        ' "$file" > "$file.phased"
        mv "$file.phased" "$file"
    done
}
place_functions() {
    for file in "$1"/*.s; do
        awk -v places="$2" '
            BEGIN { count = split(places, entry, " "); for (k = 1; k <= count; k++) { split(entry[k], part, "@"); suffix[k] = part[1] ":"; at[k] = part[2] } }
            /^[^ \t.#][^ \t]*:/ {
                for (k = 1; k <= count; k++) if (length($1) >= length(suffix[k]) && substr($1, length($1) - length(suffix[k]) + 1) == suffix[k]) {
                    print "\t.p2align\t12"
                    if (at[k] > 0) print "\t.skip\t" at[k]
                    inside = 1
                    print "place: " suffix[k] " at " at[k] > "/dev/stderr"
                }
            }
            { print }
            inside && /^\t\.size\t/ { print "\t.p2align\t6"; inside = 0 }
        ' "$file" > "$file.placed"
        mv "$file.placed" "$file"
    done
}
align_block() {
    for file in "$1"/*.s; do
        awk -v name="${2%:*}" -v block="${2##*:}" -v mode="$3" '
            function flush() { if (held != "") print held; held = "" }
            /^[^ \t.#][^ \t]*:/ { inside = index($0, name) == 1 }
            inside && $0 ~ ("^\\.LBB[0-9]+_" block ":") {
                if (mode == "remove" && held ~ /^\t\.p2align/) { held = ""; print "align: removed before " $1 > "/dev/stderr" }
                if (mode == "add") { flush(); print "\t.p2align\t4"; print "align: added before " $1 > "/dev/stderr" }
            }
            { flush(); held = $0 }
            END { flush() }
        ' "$file" > "$file.aligned"
        mv "$file.aligned" "$file"
    done
}
align_blocks() {
    if [ -d "$1" ]; then set -- "$1/*.s" "$2" "$3" "$4"; fi
    for file in $1; do
        awk -v name="$2" -v lo="$3" -v hi="$4" '
            /^[^ \t.#][^ \t]*:/ { inside = index($0, name) == 1; ordinal = 0 }
            inside && (/^\.LBB[0-9]+_[0-9]+:/ || /^# %bb\.[0-9]+:/) {
                if (ordinal >= lo && ordinal <= hi) { print "\t.p2align\t4, 0x90"; count++ }
                ordinal++
                total++
            }
            { print }
            END { if (count) print "blocks: aligned " count " of " total " in " substr(name, 1, 40) > "/dev/stderr" }
        ' "$file" > "$file.blocks"
        mv "$file.blocks" "$file"
    done
}
insert_bytes() {
    if [ -d "$1" ]; then set -- "$1/*.s" "$2" "$3" "$4"; fi
    for file in $1; do
        awk -v name="$2" -v block="$3" -v hex="$4" '
            /^[^ \t.#][^ \t]*:/ { inside = index($0, name) == 1; ordinal = 0 }
            { print }
            inside && (/^\.LBB[0-9]+_[0-9]+:/ || /^# %bb\.[0-9]+:/) {
                if (ordinal == block) {
                    line = "\t.byte\t"
                    for (k = 1; k < length(hex); k += 2) line = line (k > 1 ? ", " : "") "0x" substr(hex, k, 2)
                    print line
                    print "insert: " hex " at block " block " of " substr(name, 1, 40) > "/dev/stderr"
                }
                ordinal++
            }
        ' "$file" > "$file.inserted"
        mv "$file.inserted" "$file"
    done
}
for edit in $tjson_edits; do
    for file in "$out"/asm/*.s; do
        python3 "Benchmarks/Scratch/tools/edits/$edit.py" "$file"
    done
done
for spec in $insert_specs; do
    index="${spec%%-*}"
    rest="${spec#*-}"
    set -- ${ALIGN_FUNCTIONS:-\$s5TJSON11writeF32Raw \$s5TJSON15writeRootMinify}
    shift "$index"
    insert_bytes "$out/asm" "$1" "${rest%-*}" "${rest#*-}"
done
for spec in $block_specs; do
    index="${spec%%-*}"
    range="${spec#*-}"
    set -- ${ALIGN_FUNCTIONS:-\$s5TJSON11writeF32Raw \$s5TJSON15writeRootMinify}
    shift "$index"
    align_blocks "$out/asm" "$1" "${range%-*}" "${range#*-}"
done
if [ -n "$phase" ]; then
    move_functions "$out/asm" "$phase" "${PHASE_FUNCTIONS:-\$s5TJSON11writeF32Raw \$s5TJSON11writeF64Raw}"
fi
if [ -n "$shift_by" ]; then
    first="$out/asm/$(basename "$(head -1 "$out/tjson.files")" .swift).s"
    { printf '\t.text\n\t.skip\t%s, 0x90\n' "$shift_by"; cat "$first"; } > "$first.shifted"
    mv "$first.shifted" "$first"
fi
objects=""
while read -r file; do
    name="$out/asm/$(basename "$file" .swift)"
    assemble "$name" "$pad_swift"
    objects="$objects $name.o"
done < "$out/tjson.files"
"$cc" -r -nostdlib -o "$out/TJSON.o" $objects

c_flags="-O3 -fPIC -g -fno-omit-frame-pointer"
if [ -n "$pad_c" ]; then c_flags="$c_flags -falign-functions=32"; fi
"$cc" $c_flags -I "$src/CYYJSON/include" -S "$src/CYYJSON/yyjson.c" -o "$out/yyjson.s"
"$cc" $c_flags -I "$src/CYYJSON/include" -S "$src/CYYJSONControl/yyjson_control.c" -o "$out/yyjson_control.s"
if [ -n "$base_by" ]; then
    { printf '\t.text\n\t.skip\t%s, 0x90\n' "$base_by"; cat "$out/yyjson.s"; } > "$out/yyjson.s.based"
    mv "$out/yyjson.s.based" "$out/yyjson.s"
fi
for edit in $c_edits; do
    python3 "Benchmarks/Scratch/tools/edits/$edit.py" "$out/yyjson.s"
done
for spec in $c_insert_specs; do
    insert_bytes "$out/yyjson_control.s" "${C_ALIGN_FUNCTION:-write_f32_raw}:" "${spec%-*}" "${spec#*-}"
done
for spec in $c_block_specs; do
    align_blocks "$out/yyjson_control.s" "${C_ALIGN_FUNCTION:-write_f32_raw}:" "${spec%-*}" "${spec#*-}"
done
assemble "$out/yyjson" "$pad_c"
assemble "$out/yyjson_control" "$pad_c"

printf 'module CYYJSON {\n    umbrella "%s"\n    export *\n}\n' "$PWD/$src/CYYJSON/include" > "$out/maps/CYYJSON/module.modulemap"
printf 'module CYYJSONControl {\n    umbrella "%s"\n    export *\n}\n' "$PWD/$src/CYYJSONControl/include" > "$out/maps/CYYJSONControl/module.modulemap"
find "$src/tjson-bench" -name '*.swift' | LC_ALL=C sort > "$out/bench.files"
bench_flags="$common -swift-version 5 -module-name tjson_bench -I $out -I $out/maps/CYYJSON -I $out/maps/CYYJSONControl"
if [ -n "$bench_falign" ]; then bench_flags="$bench_flags -Xllvm -align-all-functions=$bench_falign"; fi
if [ -n "$bench_phase$bench_align$bench_unalign$bench_place$bench_edits" ]; then
    file_map "$out/bench.files" assembly "$out/bench" s > "$out/bench.map"
    swiftc $bench_flags @"$out/bench.files" -emit-assembly -output-file-map "$out/bench.map"
    if [ -n "$bench_phase" ]; then move_functions "$out/bench" "$bench_phase" "$BENCH_PHASE_FUNCTIONS"; fi
    for edit in $bench_edits; do
        for file in "$out/bench"/*.s; do
            if [ -f "Benchmarks/Scratch/tools/edits/$edit.py" ]; then
                python3 "Benchmarks/Scratch/tools/edits/$edit.py" "$file"
            else
                awk -f "Benchmarks/Scratch/tools/edits/$edit.awk" "$file" > "$file.edited"
                mv "$file.edited" "$file"
            fi
        done
    done
    if [ -n "$bench_place" ]; then place_functions "$out/bench" "$bench_place"; fi
    if [ -n "$bench_align" ]; then align_block "$out/bench" "$BENCH_ALIGN_BLOCK" add; fi
    if [ -n "$bench_unalign" ]; then align_block "$out/bench" "$BENCH_UNALIGN_BLOCK" remove; fi
    while read -r file; do
        assemble "$out/bench/$(basename "$file" .swift)" ""
    done < "$out/bench.files"
else
    file_map "$out/bench.files" object "$out/bench" o > "$out/bench.map"
    swiftc $bench_flags @"$out/bench.files" -c -output-file-map "$out/bench.map"
fi
objects=""
while read -r file; do
    objects="$objects $out/bench/$(basename "$file" .swift).o"
done < "$out/bench.files"
case "$triple" in
    *linux*) dead="-Xlinker --gc-sections" ;;
    *) dead="" ;;
esac
swiftc $objects "$out/yyjson.o" "$out/yyjson_control.o" "$out/TJSON.o" $dead -o "$out/tjson-bench"
echo "$out/tjson-bench"
