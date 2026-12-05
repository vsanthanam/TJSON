import bisect, collections, re, sys

prof, asm, top = sys.argv[1], sys.argv[2], int(sys.argv[3])
starts, names, order, insn, src = [], [], [], {}, {}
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
        insn[a] = re.sub(r'\s*<.*', '', m.group(2)).strip()
        src[a] = cursrc
        order.append(a)
base = 0x100000000 if starts and min(starts) >= 0x100000000 else 0
by, per, lines = collections.Counter(), collections.Counter(), collections.Counter()
total = 0
for l in open(prof):
    c, f, off = l.rstrip('\n').split('\t')
    c = int(c); total += c
    if 'tjson-bench' not in f:
        by[f.split('/')[-1]] += c
        continue
    a = int(off, 16) + base
    i = bisect.bisect_right(starts, a) - 1
    by[names[i] if i >= 0 else '?'] += c
    per[a] += c
    lines[src.get(a, '?')] += c
print('samples', total)
print('-- functions')
for n, c in by.most_common(6):
    print('%7d %5.1f%%  %s' % (c, 100.0 * c / total, n[:90]))
print('-- source lines')
for n, c in lines.most_common(top):
    print('%7d %5.1f%%  %s' % (c, 100.0 * c / total, n))
print('-- instructions (sample count lands on or just after the slow one)')
for a, c in per.most_common(top):
    i = bisect.bisect_left(order, a)
    for j in range(max(0, i - 2), min(len(order), i + 1)):
        b = order[j]
        print('%7s  %x  %-52s %s' % (per.get(b, ''), b, insn[b][:52], src.get(b, '')))
    print()
