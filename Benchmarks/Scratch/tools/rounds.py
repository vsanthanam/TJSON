import re, sys, collections
# usage: rounds.py <bench log> [threshold]
# Reads a log that holds several rounds of tjson-bench output and prints each group's geometric
# mean per round, the rows whose best ratio stays under the threshold (98 by default) in every
# round, and the control rows that stay over 200 minus the threshold in every round.
thr = float(sys.argv[2]) if len(sys.argv) > 2 else 98.0
rows = collections.OrderedDict(); geo = collections.OrderedDict()
for l in open(sys.argv[1], errors='replace'):
    m = re.match(r'^(\S+)\s+(.*?)\s+[\d.]+ (?:GB/s|ns/op)\s+[\d.]+ (?:GB/s|ns/op)\s+([\d.]+)%\s+([\d.]+)%\s*$', l.rstrip())
    if m: rows.setdefault((m.group(1), m.group(2).strip()), []).append(float(m.group(4)))
    m = re.match(r'^(\S+)\s+geometric mean TJSON/yyjson speed: ([\d.]+)%', l)
    if m: geo.setdefault(m.group(1), []).append(float(m.group(2)))
print('rows', len(rows), 'rounds', max(len(v) for v in rows.values()))
print('-- group geomeans per round')
for g, v in geo.items(): print('  %-22s %s' % (g, ' '.join('%6.1f' % x for x in v)))
print('-- rows under %.0f%% in every round' % thr)
for (g, d), v in rows.items():
    if max(v) < thr: print('  %-22s %-24s %s' % (g, d, ' '.join('%6.1f' % x for x in v)))
print('-- rows over %.0f%% in every round (control only)' % (200 - thr))
for (g, d), v in rows.items():
    if g.startswith('control') and min(v) > 200 - thr: print('  %-22s %-24s %s' % (g, d, ' '.join('%6.1f' % x for x in v)))
