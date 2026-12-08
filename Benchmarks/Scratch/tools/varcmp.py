import sys,re,collections,statistics,os
# varcmp.py <logs...>: per system and processor, every variant build against the default build on the same machines:
# per group the median over rows and machines of (variant median - default median), and rows under 100 in every round of a build
def system(name):
    for p,s in (('ubuntu-24.04-arm','Linux arm64'),('ubuntu','Linux x86_64'),('macos-15-intel','macOS x86_64'),('macos','macOS arm64'),('windows-11-arm','Windows arm64'),('windows','Windows x86_64')):
        if name.startswith(p): return s
def short(v):
    v=v.replace('-Xswiftc','').replace('-Xllvm','')
    return ' '.join(v.split()) or 'default'
kinds=collections.defaultdict(list)
for f in sys.argv[1:]:
    cpu='';var='default';rows=collections.defaultdict(lambda: collections.defaultdict(list))
    for l in open(f,errors='replace'):
        l=l.rstrip()
        if not cpu and 'echo' not in l:
            m=re.search(r'(EPYC \w+|Xeon\(R\) \d\w+|PLATINUM \w+|Platinum \w+|Neoverse-\w+|Apple M\d|Cobalt \d+|i7-\w+)',l)
            if m and 'require' not in l.lower() and 'BENCH' not in l: cpu=m.group(1).replace('PLATINUM','Platinum')
        m=re.match(r'^==== variant (.*)',l)
        if m: var=short(m.group(1))
        m=re.match(r'^(\S+)\s+(\S+\.json)\s+[\d.]+ \S+\s+[\d.]+ \S+\s+([\d.]+)%\s+([\d.]+)%',l)
        if m and not m.group(1).startswith('control'): rows[var][(m.group(1),m.group(2))].append(float(m.group(4)))
    if rows: kinds[(system(os.path.basename(f)),cpu)].append((os.path.basename(f),rows))
for k in sorted(kinds):
    ms=kinds[k]
    print('## %s | %s | machines %d'%(k[0],k[1],len(ms)))
    vars_=[]
    for _,rows in ms:
        for v in rows:
            if v not in vars_: vars_.append(v)
    for v in vars_:
        if v=='default': continue
        groups=collections.defaultdict(list); gs=[]
        for _,rows in ms:
            if v not in rows or 'default' not in rows: continue
            for r,b in rows[v].items():
                if r in rows['default']:
                    dlt=statistics.median(b)-statistics.median(rows['default'][r]); groups[r[0]].append(dlt)
                    if 'gsoc' in r[1]: gs.append(dlt)
        print('  variant %-40s'%v+' | '.join('%s %+.1f [%+.1f,%+.1f]'%(g.replace('write','w').replace('minify','min').replace('pretty','pre'),statistics.median(x),min(x),max(x)) for g,x in sorted(groups.items())))
        if gs: print('      gsoc rows: median %+.1f min %+.1f'%(statistics.median(gs),min(gs)))
    for name,rows in ms:
        for v in vars_:
            if v not in rows: continue
            bad=[(r,max(b)) for r,b in rows[v].items() if max(b)<100]
            for r,b in bad:
                others=' '.join('%s:%.1f'%(o[:28],max(rows[o][r])) for o in vars_ if o!=v and o in rows and r in rows[o])
                print('    under 100 every round: %-28s %-34s %-16s %-20s best %.1f | %s'%(name[:28],v[:34],r[0],r[1][:20],b,others))
