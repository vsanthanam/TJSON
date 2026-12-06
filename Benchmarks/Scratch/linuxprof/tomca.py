import sys, re
# usage: tomca.py <trace> <period start offset hex> [periods] : prints the instructions of whole periods (from one visit of the start offset to a later one) as assembly for llvm-mca
rows = [l.rstrip('\n').split('\t') for l in open(sys.argv[1])]
start = sys.argv[2].lower(); want = int(sys.argv[3]) if len(sys.argv) > 3 else 0
idx = [i for i, r in enumerate(rows) if r[0] == start]
if len(idx) < 2: sys.exit('start offset seen %d times' % len(idx))
last = idx[want] if want and want < len(idx) else idx[-1]
body = rows[idx[0]:last]
sys.stderr.write('periods %d instructions %d per period %.1f\n' % ((want or len(idx) - 1), len(body), len(body) / (want or len(idx) - 1)))
print('.intel_syntax noprefix'); import atexit; atexit.register(lambda: print('.Lt:'))
for off, ins in body:
    ins = re.sub(r'<[^>]*>', '', ins); ins = re.sub(r'#.*$', '', ins).strip()
    ins = re.sub(r'\b(call|j[a-z]+)\s+0x[0-9a-f]+', lambda m: m.group(1) + ' .Lt', ins)
    ins = re.sub(r'\[rip\s*\+\s*0x[0-9a-f]+\]', '[rip + 0x1000]', ins)
    ins = ins.replace('data16 ', '').replace('cs nop', 'nop')
    if ins.startswith('nop') or ins == 'ret' or ins.startswith('ret'): 
        if ins.startswith('ret'): print('ret'); 
        continue
    print(ins)
