import re, sys, collections, statistics
# usage: phvar.py <log>... : for job logs of the phase diagnostic with several builds (the variants input), per processor and
# build the best round of each append row on each machine, and how many machines reach 100 in some build
rows = ['append 1M uint', 'kept append 1M uint', 'shared append 1M uint', 'control kept append 1M uint', 'control shared append 1M uint']
data = collections.defaultdict(lambda: collections.defaultdict(lambda: collections.defaultdict(list)))
machines = collections.defaultdict(list)
for f in sorted(sys.argv[1:]):
    cpu = None; variant = None; cur = collections.defaultdict(lambda: collections.defaultdict(list))
    for l in open(f, errors='replace'):
        l = l.rstrip()
        m = re.match(r'^(AMD EPYC \w+|INTEL\(R\) XEON\(R\) PLATINUM \w+|Intel\(R\) Xeon\(R\) (?:Platinum )?\w+)', l)
        if m and not cpu: cpu = m.group(1).split()[-1]
        m = re.match(r'^==== variant (.*)$', l)
        if m: variant = m.group(1).replace('-Xswiftc -DTJSON_BENCH_EXTRA', '').replace('-Xswiftc -Xllvm -Xswiftc ', '').strip() or 'default'; continue
        m = re.match(r'^phases\s+((?:control kept |control shared |kept |shared )?append 1M uint)\s+[\d.]+ ns/op\s+[\d.]+ ns/op\s+[\d.]+%\s+([\d.]+)%', l)
        if m and variant: cur[variant][m.group(1)].append(float(m.group(2)))
    if not cur: continue
    for v in cur:
        for r in cur[v]: data[cpu][v][r].append(max(cur[v][r]))
    machines[cpu].append(cur)
for cpu in data:
    print('##', cpu, 'machines', len(machines[cpu]))
    for v in data[cpu]:
        print('  ', v)
        for r in rows:
            x = data[cpu][v].get(r, [])
            if x: print('      %-30s best round per machine: median %5.1f min %5.1f max %5.1f, machines at 100 or more: %d of %d' % (r, statistics.median(x), min(x), max(x), sum(a >= 100 for a in x), len(x)))
    for r in rows[:3]:
        n = sum(1 for cur in machines[cpu] if max(max(cur[v][r]) for v in cur if r in cur[v]) >= 100)
        print('   %s: machines with 100 or more in some build: %d of %d' % (r, n, len(machines[cpu])))
