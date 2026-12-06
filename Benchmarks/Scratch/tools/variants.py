import re, sys, collections, statistics
# usage: variants.py <log> [threshold] [filter ...]
# Prints one line per row of a log of the Bench workflow that holds several builds on one machine,
# with one column per build and every round in it. With a threshold only the rows that are under it
# in some build are shown; a filter keeps the rows whose "group dataset" contains it.
log = sys.argv[1]; thr = float(sys.argv[2]) if len(sys.argv) > 2 else 0
want = sys.argv[3:]
variant = None; table = collections.OrderedDict(); variants = []; cpu = ''
for l in open(log, errors='replace'):
    m = re.match(r'^(Model name:\s*|cpu: )?((Apple M|Intel\(R\)|INTEL\(R\)|AMD EPYC|Cobalt|Neoverse).*)$', l.strip())
    if m and not cpu: cpu = m.group(2).strip()
    m = re.match(r'^==== variant (.*)$', l.rstrip())
    if m:
        variant = m.group(1).split()[-1].lstrip('-'); variants.append(variant); continue
    m = re.match(r'^(\S+)\s+(\S+\.json)\s+[\d.]+ GB/s\s+[\d.]+ GB/s\s+([\d.]+)%\s+([\d.]+)%', l)
    if m and variant:
        key = (m.group(1), m.group(2))
        if want and not any(w in key[0] + ' ' + key[1] for w in want): continue
        table.setdefault(key, collections.defaultdict(list))[variant].append(float(m.group(4)))
print('cpu:', cpu)
print('%-17s %-20s' % ('group', 'dataset') + ''.join('%26s' % v for v in variants))
groups = collections.OrderedDict()
for (g, d), row in table.items():
    groups.setdefault(g, []).append(row)
    if thr and all(max(row[v]) >= thr for v in variants if v in row): continue
    print('%-17s %-20s' % (g, d[:20]) + ''.join('%26s' % '/'.join('%.1f' % x for x in row[v]) if v in row else '%26s' % '-' for v in variants))
print('-- medians of rows per group')
for g, rows in groups.items():
    print('%-38s' % g + ''.join('%25.1f%%' % statistics.median(statistics.median(r[v]) for r in rows if v in r) for v in variants))
