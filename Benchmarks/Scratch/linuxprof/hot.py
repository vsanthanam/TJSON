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
by, per, lines, own = collections.Counter(), collections.Counter(), collections.Counter(), collections.Counter()
via = collections.Counter()
total = 0
for l in open(prof):
    c, f, off = l.rstrip('\n').split('\t')
    c = int(c)
    if f.startswith('@'):
        i = bisect.bisect_right(starts, int(off, 16) + base) - 1
        via[names[i] if i >= 0 else '?'] += c
        continue
    total += c
    if 'tjson-bench' not in f:
        by[f.split('/')[-1]] += c
        continue
    a = int(off, 16) + base
    i = bisect.bisect_right(starts, a) - 1
    by[names[i] if i >= 0 else '?'] += c
    own[i] += c
    per[a] += c
    lines[src.get(a, '?')] += c
print('samples', total)
print('-- functions')
for n, c in by.most_common(6):
    print('%7d %5.1f%%  %s' % (c, 100.0 * c / total, n[:90]))
if via:
    print('-- samples outside tjson-bench, by the nearest tjson-bench return address on the stack')
    for n, c in via.most_common(8):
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
if len(sys.argv) > 4:
    for i, c in own.most_common(int(sys.argv[4])):
        lo = starts[i]
        hi = starts[i + 1] if i + 1 < len(starts) else lo + (1 << 30)
        body = [a for a in order[bisect.bisect_left(order, lo):bisect.bisect_left(order, hi)]]
        keep = set()
        for k, a in enumerate(body):
            if per.get(a):
                keep.update(range(max(0, k - 6), min(len(body), k + 3)))
        print('-- every sampled instruction of %s (%d samples)' % (names[i][:70], c))
        last = -1
        for k in sorted(keep):
            if k != last + 1:
                print('    ...')
            a = body[k]
            print('%7s  %x  %-52s %s' % (per.get(a, ''), a, insn[a][:52], src.get(a, '')))
            last = k
