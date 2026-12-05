# usage: jcc.py <objdump -d output> [function-substring ...]
# Lists conditional jumps (and the cmp/test/add/sub/and/inc/dec they fuse with) that cross or end
# on a 32-byte boundary: the cases the Skylake JCC erratum microcode keeps out of the uop cache.
import re, sys
fusable = ('cmp', 'test', 'add', 'sub', 'and', 'inc', 'dec')
want = sys.argv[2:]
name = None
rows = []
def flush():
    if name is None or (want and not any(w in name for w in want)): return
    hits = []
    for k, (a, n, text) in enumerate(rows):
        op = text.split()[0] if text else ''
        if not (op.startswith('j') and op not in ('jmp', 'jmpq')): continue
        lo, hi = a, a + n
        if k and rows[k-1][2].split()[0].rstrip('lqwb') in fusable and rows[k-1][0] + rows[k-1][1] == a:
            lo = rows[k-1][0]
        if lo // 32 != (hi - 1) // 32 or hi % 32 == 0:
            hits.append('%x  %s' % (a, text))
    print('%s: %d of %d conditional jumps' % (name[:80], len(hits), sum(1 for r in rows if r[2].split()[:1] and r[2].split()[0].startswith('j') and not r[2].startswith('jmp'))))
    for h in hits if want else []:
        print('   ', h)
for l in open(sys.argv[1], errors='replace'):
    m = re.match(r'^([0-9a-f]+) <(.*)>:$', l)
    if m:
        flush(); name = m.group(2); rows = []
        continue
    m = re.match(r'^\s*([0-9a-f]+):\s+((?:[0-9a-f]{2} )+)\s*(.*)$', l)
    if m:
        rows.append((int(m.group(1), 16), len(m.group(2).split()), m.group(3).strip()))
flush()
