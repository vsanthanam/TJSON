# usage: fuse.py <objdump -d --x86-asm-syntax=intel output> [function-substring ...]
# Counts, per function, the cmp/test instructions that compare memory with an immediate and are
# followed by a conditional jump, and how many of them an AMD processor cannot fuse with that jump
# because the instruction also carries a displacement: one written in the operand, a rip-relative
# address, or the zero displacement byte that the encoding forces when the base register is r13
# or rbp.
import re, sys
want = sys.argv[2:]
name = None
rows = []
def flush():
    if name is None or not rows or (want and not any(w in name for w in want)): return
    pairs = total = written = forced = 0
    for k in range(len(rows) - 1):
        op = rows[k].split()[0]
        nxt = rows[k + 1].split()[0]
        if op not in ('cmp', 'test') or not nxt.startswith('j') or nxt.startswith('jmp'): continue
        pairs += 1
        m = re.search(r'\[([^\]]*)\], (-?(0x)?[0-9a-f]+)\s*$', rows[k])
        if not m: continue
        total += 1
        inner = m.group(1)
        base = inner.split()[0]
        if 'rip' in inner or re.search(r'[+-] (0x)?[0-9a-f]+$', inner): written += 1
        elif base in ('r13', 'rbp'): forced += 1
    if total or want:
        print('%-90s  compare+jump %5d  memory,immediate %5d  displacement %4d  r13/rbp base %4d' % (name[:90], pairs, total, written, forced))
for l in open(sys.argv[1], errors='replace'):
    m = re.match(r'^[0-9a-f]+ <(.*)>:$', l)
    if m:
        flush(); name = m.group(1); rows = []
        continue
    m = re.match(r'^\s*[0-9a-f]+:\s+(?:(?:[0-9a-f]{2} )+\s*)?([a-z].*)$', l)
    if m:
        rows.append(m.group(1).strip())
flush()
