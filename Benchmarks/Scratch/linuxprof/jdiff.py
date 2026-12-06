import sys, subprocess, collections, re
# usage: jdiff.py <callgrind.out> <part of one function name> <part of another>
# The taken jumps of two functions that do the same work (jumps.py lists them), with the counts
# that both have removed: what is left on each side is where one compilation takes jumps the other
# does not.
def load(fn):
    out = subprocess.run(['python3', sys.argv[0].replace('jdiff.py', 'jumps.py'), sys.argv[1], fn], capture_output=True, text=True).stdout
    rows = []
    for l in out.splitlines()[1:]:
        p = l.split()
        if len(p) >= 5: rows.append((int(p[0]), l.strip()))
    return rows
a = load(sys.argv[2]); b = load(sys.argv[3])
ca = collections.Counter(n for n, _ in a); cb = collections.Counter(n for n, _ in b)
only_a = ca - cb; only_b = cb - ca
print('only in', sys.argv[2], 'total', sum(n * k for n, k in only_a.items()))
for n, l in a:
    if only_a[n] > 0 and n > 2000: print('   ', l); only_a[n] -= 1
print('only in', sys.argv[3], 'total', sum(n * k for n, k in only_b.items()))
for n, l in b:
    if only_b[n] > 0 and n > 2000: print('   ', l); only_b[n] -= 1
