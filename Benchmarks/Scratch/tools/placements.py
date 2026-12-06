import re, sys, collections, statistics
# usage: placements.py <log> [rows]
# Reads a log of the Bench workflow that holds several builds of one source on one machine (the
# hand_build variants plain, shift16, shift32 and shift48, or the variants input) and prints how
# far one row moves between the builds, how many rows are under 98% in each build, and the rows
# that are under 98% in every build. A row counts with the best of its rounds. With "rows" it also
# lists the rows that are under 98% in the first build only.
log = sys.argv[1]; show = len(sys.argv) > 2
variant = None; table = collections.OrderedDict(); variants = []; cpu = ''
for l in open(log, errors='replace'):
    m = re.match(r'^(Model name:\s*|cpu: )?((Apple M|Intel\(R\)|INTEL\(R\)|AMD EPYC|Cobalt|Neoverse).*)$', l.strip())
    if m and not cpu: cpu = m.group(2).strip()
    m = re.match(r'^==== variant (.*)$', l.rstrip())
    if m:
        variant = m.group(1).split()[-1].lstrip('-')
        if variant not in variants: variants.append(variant)
        continue
    m = re.match(r'^(\S+)\s+(.*?)\s+[\d.]+ (?:GB/s|ns/op)\s+[\d.]+ (?:GB/s|ns/op)\s+([\d.]+)%\s+([\d.]+)%\s*$', l.rstrip())
    if m and variant:
        table.setdefault((m.group(1), m.group(2).strip()), collections.defaultdict(list))[variant].append(float(m.group(4)))
rows = {k: {v: max(r[v]) for v in variants if v in r} for k, r in table.items()}
rows = {k: r for k, r in rows.items() if len(r) == len(variants)}
print('cpu: %s | variants: %s | rows: %d' % (cpu, ' '.join(variants), len(rows)))
spread = [max(r.values()) - min(r.values()) for r in rows.values()]
print('spread of one row over the placements: median %.1f, 90th percentile %.1f, largest %.1f points' % (statistics.median(spread), sorted(spread)[int(len(spread) * 0.9)], max(spread)))
for v in variants:
    under = [k for k, r in rows.items() if r[v] < 98]
    print('  %-8s rows under 98%%: %3d' % (v, len(under)))
plain_under = [k for k, r in rows.items() if r[variants[0]] < 98]
rescued = [k for k in plain_under if max(rows[k].values()) >= 98]
rescued100 = [k for k in plain_under if max(rows[k].values()) >= 100]
always = [k for k, r in rows.items() if max(r.values()) < 98]
any_under = [k for k, r in rows.items() if min(r.values()) < 98]
print('under 98%% in %s: %d; of those at 98%% or more in another placement: %d (at 100%% or more: %d)' % (variants[0], len(plain_under), len(rescued), len(rescued100)))
print('under 98%% in at least one placement: %d; under 98%% in every placement: %d' % (len(any_under), len(always)))
for k in always: print('  always under: %-18s %-24s %s' % (k[0], k[1].replace('.json', ''), ' '.join('%.1f' % rows[k][v] for v in variants)))
if show:
    for k in plain_under:
        if k not in always: print('  moves:        %-18s %-24s %s' % (k[0], k[1].replace('.json', ''), ' '.join('%.1f' % rows[k][v] for v in variants)))
