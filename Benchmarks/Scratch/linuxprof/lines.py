import re, sys, bisect, collections
prof, asm = sys.argv[1], sys.argv[2]
want = sys.argv[3] if len(sys.argv) > 3 else None
starts, names = [], []
insn = {}
order = []
src = {}
cursrc = ''
for l in open(asm, errors='replace'):
    m = re.match(r'^([0-9a-f]+) <(.*)>:$', l)
    if m:
        starts.append(int(m.group(1), 16)); names.append(m.group(2))
        continue
    m = re.match(r'^; (\S+):(\d+)$', l)
    if m:
        cursrc = m.group(1).split('/')[-1] + ':' + m.group(2)
        continue
    m = re.match(r'^\s*([0-9a-f]+):\s+(.*)$', l)
    if m:
        a = int(m.group(1), 16)
        insn[a] = re.sub(r'<.*', '', m.group(2)).strip()
        src[a] = cursrc
        order.append(a)
by = collections.Counter()
per = collections.defaultdict(collections.Counter)
total = 0
for l in open(prof):
    c, f, off = l.rstrip('\n').split('\t')
    c = int(c); total += c
    if 'tjson-bench' not in f:
        by[f.split('/')[-1]] += c
        continue
    a = int(off, 16)
    i = bisect.bisect_right(starts, a) - 1
    n = names[i] if i >= 0 else '?'
    by[n] += c
    per[n][a] += c
print('total', total)
for n, c in by.most_common(10):
    print('%7d %5.1f%%  %s' % (c, 100.0 * c / total, n[:100]))
if want:
    for n in per:
        if want in n:
            print('==', n[:80], sum(per[n].values()))
            lo = starts[names.index(n)]
            hi = starts[names.index(n) + 1] if names.index(n) + 1 < len(starts) else lo + 65536
            for a in order[bisect.bisect_left(order, lo):bisect.bisect_left(order, hi)]:
                print('%6s  %x  %-60s %s' % (per[n].get(a, '') or '', a, insn[a][:60], src.get(a, '')))
