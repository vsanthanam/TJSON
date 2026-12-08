import sys,re,collections,statistics
# rowstat.py <group> <row-substring> <logs...>: per system/cpu, rounds of the row and of its control twin
grp=sys.argv[1]; sub=sys.argv[2]
d=collections.defaultdict(list); c=collections.defaultdict(list); mach=collections.defaultdict(set)
for f in sys.argv[3:]:
    txt=open(f,errors='replace').read()
    pl=re.search(r'^(?:Model name:|AMD EPYC|Intel\(R\) Xeon|INTEL\(R\)).*$',txt,re.M); m=re.search(r'(EPYC \w+|PLATINUM \w+|Platinum \w+|Xeon\(R\) \d\w+|Neoverse-\w+|Cobalt \d+|Apple M\d|i7-\w+)',pl.group(0) if pl else txt); cpu=m.group(1) if m else '?'
    osn='win' if 'windows' in f.split('/')[-1] else ('mac' if 'macos' in f.split('/')[-1] else 'linux')
    for l in txt.split('\n'):
        m=re.match(r'^(\S+)\s+(.*?)\s+[\d.]+ \S+\s+[\d.]+ \S+\s+([\d.]+)%\s+([\d.]+)%',l)
        if not m: continue
        if sub in m.group(2):
            if m.group(1)==grp: d[(osn,cpu)].append(float(m.group(4))); mach[(osn,cpu)].add(f)
            elif m.group(1)=='control-'+grp: c[(osn,cpu)].append(float(m.group(4)))
for k in sorted(d):
    v=d[k]; cc=c.get(k,[0])
    print('%-6s %-16s machines %2d rounds %3d  median %6.1f  min %6.1f max %6.1f  >=100: %3d | control median %6.1f'%(k[0],k[1],len(mach[k]),len(v),statistics.median(v),min(v),max(v),sum(x>=100 for x in v),statistics.median(cc)))
