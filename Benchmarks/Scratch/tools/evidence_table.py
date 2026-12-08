import re, sys, collections, os
# usage: evidence_table.py <log>... : one markdown table row per system and processor for job logs with a first build and others:
# machines, lowest group mean of the first build, rows under 100 in every round of the first build, and of those under 100 in every build
def system(name):
    for p,s in (('ubuntu-24.04-arm','Linux arm64'),('ubuntu','Linux x86_64'),('macos-15-intel','macOS x86_64'),('macos','macOS arm64'),('windows-11-arm','Windows arm64'),('windows','Windows x86_64')):
        if name.startswith(p): return s
    return name
machines = collections.defaultdict(list)
for log in sys.argv[1:]:
    variant = None; t = collections.OrderedDict(); cpu = ''; order = []
    for l in open(log, errors='replace'):
        s = l.strip()
        m = re.match(r'^(Model name:\s*|cpu: |machdep.cpu.brand_string: )?((Intel\(R\)|INTEL\(R\)|AMD EPYC|Neoverse|Apple M|Cobalt|Ampere).*)$', s)
        if m and not cpu: cpu = re.sub(r'\s+', ' ', m.group(2).strip())
        m = re.match(r'^==== (?:variant|placement) (.*)$', l.rstrip())
        if m:
            variant = m.group(1)
            if variant not in order: order.append(variant)
            continue
        m = re.match(r'^(\S+)\s+(.*?)\s+[\d.]+ (?:GB/s|ns/op)\s+[\d.]+ (?:GB/s|ns/op)\s+([\d.]+)%\s+([\d.]+)%\s*$', l.rstrip())
        if m and not variant: variant = 'default'; order.append(variant)
        if m and variant: t.setdefault((m.group(1), m.group(2).strip().replace('.json', '')), collections.defaultdict(list))[variant].append(float(m.group(4)))
    if order: machines[(system(os.path.basename(log)), cpu or '?')].append((order, t))
print('| System | CPU (machines) | rows | lowest group mean | rows under 100% in every round of the first build | of those under 100% in every build |')
print('| --- | --- | --- | --- | --- | --- |')
for key in sorted(machines):
    lows = []; unders = []; nevers = []; nrows = 0
    for order, t in machines[key]:
        first = order[0]; groups = collections.defaultdict(list); u = 0; n = 0; rows = 0
        for k, r in t.items():
            if k[0].startswith('control-') or k[0].startswith('phases') or first not in r: continue
            rows += 1
            best = max(r[first]); groups[k[0]].append(best)
            if best < 100:
                u += 1
                others = [max(r[v]) for v in order[1:] if v in r]
                if not others or max(others) < 100: n += 1
        g, v = min(((g, sum(v) / len(v)) for g, v in groups.items()), key=lambda x: x[1])
        lows.append('`%s` %.1f%%' % (g, v)); unders.append(str(u)); nevers.append(str(n)); nrows = rows
    print('| %s | %s (%d) | %d | %s | %s | %s |' % (key[0], key[1], len(machines[key]), nrows, ', '.join(lows), ', '.join(unders), ', '.join(nevers)))
