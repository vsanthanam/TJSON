#!/bin/sh
# usage: jumpboard.sh <tjson-bench> <data-dir> <work-dir> [document ...]
# For each document as it is, minified (min-) and indented (pre-), runs the group "read" alone
# under callgrind and prints the taken jumps and the instructions of TJSON's readers as a
# percentage of yyjson's. The counts are deterministic and do not depend on the machine; four
# profiles run at a time and the whole board takes a few minutes. Needs valgrind and python3. The
# profiles stay in the work directory for jumps.py and jdiff.py.
set -eu
bench="$1"; data="$2"; work="$3"; shift 3
here="$(cd "$(dirname "$0")" && pwd)"
if [ $# -eq 0 ]; then set -- twitter apache_builds citm_catalog github_events update-center random mesh numbers canada marine_ik instruments gsoc-2018; fi
mkdir -p "$work"
cases=""
for name in "$@"; do
    for kind in as min pre; do
        mkdir -p "$work/$kind-$name"
        python3 - "$data/$name.json" "$work/$kind-$name/$name.json" "$kind" <<'PY'
import json, shutil, sys
source, target, kind = sys.argv[1:]
if kind == 'as':
    shutil.copyfile(source, target)
else:
    document = json.load(open(source, encoding='utf-8'))
    text = json.dumps(document, ensure_ascii=False, separators=(',', ':')) if kind == 'min' else json.dumps(document, ensure_ascii=False, indent=4)
    open(target, 'w', encoding='utf-8').write(text)
PY
        cases="$cases $kind-$name"
    done
done
running=0
for case in $cases; do
    valgrind --tool=callgrind --collect-jumps=yes --dump-instr=yes --callgrind-out-file="$work/$case.out" \
        "$bench" "$work/$case" 0.02 read= > /dev/null 2>&1 &
    running=$((running + 1))
    if [ $((running % 4)) -eq 0 ]; then wait; fi
done
wait
for case in $cases; do
    python3 "$here/taken.py" "$work/$case.out" readRoot yyjson_read_opts | awk -v name="$case" '
        $3 > 1000000 { if ($1 ~ /^yyjson/) { cj = $NF; ci = $3 } else { sj += $NF; si += $3 } }
        END { if (cj) printf "%-22s taken jumps %9d against %9d  %6.1f%%   instructions %6.1f%%\n", name, sj, cj, 100 * sj / cj, 100 * si / ci }'
done
