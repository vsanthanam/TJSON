import re, sys, collections
# Lists the jumps of one function by how often they were taken, with source and target address:
# "jump" is unconditional, "jcnd" conditional with taken/executed. Compare the list for a yyjson
# function with the list for its TJSON counterpart to find the jumps one side has and the other
# does not.
# usage: jumps.py <callgrind.out> <part of a symbol name> [rows]
# The profile needs --collect-jumps=yes --dump-instr=yes (see taken.py).
names = {}; function = None; address = 0; arcs = collections.defaultdict(list)
def resolve(token):
    m = re.match(r'\((\d+)\)(?: (.*))?$', token)
    if not m: return token
    if m.group(2): names[m.group(1)] = m.group(2)
    return names.get(m.group(1), '?')
def pos(tok, base):
    if tok.startswith('0x'): return int(tok, 16)
    if tok[0] == '+': return base + int(tok[1:])
    if tok[0] == '-': return base - int(tok[1:])
    return base
pending = None
for line in open(sys.argv[1]):
    line = line.rstrip('\n')
    if line.startswith('fn='): function = resolve(line[3:])
    elif line.startswith('cfn='): resolve(line[4:])
    elif line.startswith(('jump=', 'jcnd=')):
        p = line[5:].split()
        pending = (line[:4], p[0], p[1])
    elif re.match(r'^(0x[0-9a-f]+|\+\d+|-\d+|\*) ', line) or re.match(r'^(0x[0-9a-f]+|\+\d+|-\d+|\*)$', line.split(' ')[0]):
        tok = line.split()[0]
        address = pos(tok, address)
        if pending:
            kind, cnt, tgt = pending
            target = pos(tgt, address) if tgt != '*' else address
            arcs[function].append((kind, cnt, address, target))
            pending = None
for f, a in arcs.items():
    if sys.argv[2] in f and len(a) > 5:
        rows = []
        for kind, cnt, src, tgt in a:
            taken = int(cnt.split('/')[0])
            rows.append((taken, kind, cnt, src, tgt))
        rows.sort(reverse=True)
        print(f[:60])
        for taken, kind, cnt, src, tgt in rows[:int(sys.argv[3]) if len(sys.argv) > 3 else 40]:
            print('  %8d  %s %-14s %x -> %x' % (taken, kind, cnt, src, tgt))
