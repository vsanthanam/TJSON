import re, sys, collections, statistics
# usage: ab.py <log> <marker> [group prefix] [-v]
# For a log of the Bench workflow that holds several builds on one machine, two forms of some code
# each at several placements: the builds whose name contains the marker are B, the others A. Prints
# the rows where every A build beats every B build or the reverse, and the rows under 98% in all
# builds of a side, each with its range over the builds of each side (a build counts with its best
# round), then the mean of each group. With -v every row is printed.
log = sys.argv[1]; marker = sys.argv[2]; pre = sys.argv[3] if len(sys.argv) > 3 else ''
variant = None; t = collections.OrderedDict(); cpu = ''
for l in open(log, errors='replace'):
    m = re.match(r'^(Model name:\s*|cpu: )?((Intel\(R\)|INTEL\(R\)|AMD EPYC|Neoverse|Apple|Cobalt).*)$', l.strip())
    if m and not cpu: cpu = m.group(2).strip()
    m = re.match(r'^==== variant (.*)$', l.rstrip())
    if m: variant = m.group(1); continue
    m = re.match(r'^(\S+)\s+(.*?)\s+[\d.]+ (?:GB/s|ns/op)\s+[\d.]+ (?:GB/s|ns/op)\s+([\d.]+)%\s+([\d.]+)%\s*$', l.rstrip())
    if m and variant: t.setdefault((m.group(1), m.group(2).strip()), collections.defaultdict(list))[variant].append(float(m.group(4)))
print('cpu:', cpu)
ga = collections.defaultdict(list); gb = collections.defaultdict(list)
for k, r in t.items():
    if not k[0].startswith(pre): continue
    a = [max(v) for n, v in r.items() if marker not in n]; b = [max(v) for n, v in r.items() if marker in n]
    if not a or not b: continue
    ga[k[0]].append(statistics.mean(a)); gb[k[0]].append(statistics.mean(b))
    flag = ''
    if min(a) > max(b): flag = 'A>B'
    if max(a) < min(b): flag = 'B>A'
    under = ('  A<98 always' if max(a) < 98 else '') + ('  B<98 always' if max(b) < 98 else '')
    if '-v' in sys.argv or flag or under:
        print('  %-17s %-22s A %5.1f-%-5.1f  B %5.1f-%-5.1f  %s%s' % (k[0], k[1].replace('.json', ''), min(a), max(a), min(b), max(b), flag, under))
for g in ga: print('  group %-17s A mean %6.2f  B mean %6.2f' % (g, statistics.mean(ga[g]), statistics.mean(gb[g])))
