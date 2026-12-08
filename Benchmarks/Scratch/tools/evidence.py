import re, sys, collections, os
# usage: evidence.py [-t threshold] [-v] <log>... : groups the logs by processor and system and, for every row that is under the
# threshold (default 100) in the first build on some machine, prints per machine the best ratio of the first build, the
# best of any other build of that job, and the row's control (yyjson against yyjson) in the first build. The rows of the
# phases diagnostic are left out (phstat.py reads them): its create and free rows time one call at the clock's resolution.
args = sys.argv[1:]; thr = 100.0; verbose = False
while args and args[0].startswith('-'):
    if args[0] == '-t': thr = float(args[1]); args = args[2:]
    elif args[0] == '-v': verbose = True; args = args[1:]
def system(name):
    if name.startswith('ubuntu-24.04-arm'): return 'Linux arm64'
    if name.startswith('ubuntu'): return 'Linux x86_64'
    if name.startswith('macos-15-intel'): return 'macOS x86_64'
    if name.startswith('macos'): return 'macOS arm64'
    if name.startswith('windows-11-arm'): return 'Windows arm64'
    if name.startswith('windows'): return 'Windows x86_64'
    return name
machines = collections.defaultdict(list)
for log in args:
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
    if not order: continue
    name = os.path.basename(log)
    machines[(system(name), cpu or '?')].append((name, order, t))
for key in sorted(machines):
    logs = machines[key]
    rows = collections.OrderedDict()
    total = 0
    for name, order, t in logs:
        first = order[0]
        for k, r in t.items():
            if k[0].startswith('control-') or k[0].startswith('phases') or first not in r: continue
            rows.setdefault(k, [])
            best = max(r[first]); others = [max(r[v]) for v in order[1:] if v in r]
            c = t.get(('control-' + k[0], k[1]))
            control = max(c[first]) if c and first in c else None
            rows[k].append((best, max(others) if others else None, control))
    under = [(k, v) for k, v in rows.items() if any(b < thr for b, o, c in v)]
    never = [(k, v) for k, v in under if any(b < thr and (o is None or o < thr) for b, o, c in v)]
    print('## %s | %s | machines %d | builds %s' % (key[0], key[1], len(logs), ' ; '.join(logs[0][1])))
    print('   rows %d | under %g in the first build on some machine: %d | of those under %g in every build on some machine: %d' % (len(rows), thr, len(under), thr, len(never)))
    for k, v in (under if verbose else never):
        mark = '!' if (k, v) in never else ' '
        cells = []
        for b, o, c in v:
            cells.append('%5.1f/%s%s' % (b, '%5.1f' % o if o is not None else '    -', ' c%5.1f' % c if c is not None else ''))
        print('  %s %-18s %-28s %s' % (mark, k[0], k[1], '  '.join(cells)))
