bin="$1"; size="$2"; n="$3"
for mode in orig cc ss same-c same-s swap; do
    i=0
    while [ $i -lt $n ]; do
        "$bin/tjson-bench" iterslot $mode $size 0.15
        i=$((i+1))
    done
done
