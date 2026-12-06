#!/bin/sh
# usage: writerboard.sh <data-dir> <work-dir> <tjson-bench>... : runs the four writer groups (or those in BOARD_GROUPS) under
# callgrind for the twelve documents and prints, for each build, the instructions and the taken jumps of TJSON's writers
# as a percentage of yyjson's. Profiles are kept in the work directory under the build's position, so a rerun only
# prints.
set -eu
data="$1"; work="$2"; shift 2
here="$(cd "$(dirname "$0")" && pwd)"
docs="twitter canada marine_ik mesh numbers citm_catalog apache_builds github_events instruments random update-center gsoc-2018"
groups="${BOARD_GROUPS:-write-minify mut-write-minify write-pretty mut-write-pretty}"
mkdir -p "$work"
running=0
for d in $docs; do
  mkdir -p "$work/one-$d"; [ -s "$work/one-$d/$d.json" ] || cp "$data/$d.json" "$work/one-$d/"
  for g in $groups; do
    n=0
    for b in "$@"; do
      n=$((n + 1))
      if [ ! -s "$work/$n-$g-$d.out" ]; then
        valgrind --tool=callgrind --collect-jumps=yes --dump-instr=yes --callgrind-out-file="$work/$n-$g-$d.out" "$b" "$work/one-$d" 0.02 "$g=" > /dev/null 2>&1 &
        running=$((running + 1)); if [ $((running % 4)) -eq 0 ]; then wait; fi
      fi
    done
  done
done
wait
for g in $groups; do
  echo "== $g"
  for d in $docs; do
    printf "%-14s" "$d"
    n=0
    for b in "$@"; do
      n=$((n + 1))
      python3 "$here/taken.py" "$work/$n-$g-$d.out" riteRoot Numbers writeF64Raw writeF32Raw write_root write_f64_raw write_f32_raw | awk '/^(mut_)?write_/{ci+=$3; cj+=$NF} /^\$s/{si+=$3; sj+=$NF} END{printf "  i %5.1f%% j %5.1f%%", 100*si/ci, 100*sj/cj}'
    done
    echo
  done
done
