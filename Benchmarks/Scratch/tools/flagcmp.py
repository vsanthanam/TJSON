import sys,re,collections,statistics,os
# usage: flagcmp.py <text> <log>... [-v] : per system and processor, compares the builds whose variant line has <text> with the builds
# that do not, on the same machines: per group the difference of the means over both alignments, and the rows under 100 in every round of each pair
def system(name):
    for p,s in (('ubuntu-24.04-arm','Linux arm64'),('ubuntu','Linux x86_64'),('macos-15-intel','macOS x86_64'),('macos','macOS arm64'),('windows-11-arm','Windows arm64'),('windows','Windows x86_64')):
        if name.startswith(p): return s
mark=sys.argv[1]
kinds=collections.defaultdict(list)
for f in [a for a in sys.argv[2:] if a!='-v']:
    cpu='';var='default';rows=collections.defaultdict(lambda: collections.defaultdict(list))
    for l in open(f,errors='replace'):
        l=l.rstrip()
        if not cpu and 'echo' not in l:
            m=re.search(r'(EPYC \w+|Xeon\(R\) \d\w+|PLATINUM \w+|Platinum \w+|Neoverse-\w+|Apple M\d|Cobalt \d+|i7-\w+)',l)
            if m and 'require' not in l.lower() and 'BENCH' not in l: cpu=m.group(1)
        m=re.match(r'^==== variant (.*)',l)
        if m: var=m.group(1)
        m=re.match(r'^(\S+)\s+(\S+\.json)\s+[\d.]+ \S+\s+[\d.]+ \S+\s+([\d.]+)%\s+([\d.]+)%',l)
        if m and not m.group(1).startswith('control'):
            flag='F' if mark in var else 'N'
            al='6' if 'align' in var else 'd'
            rows[(m.group(1),m.group(2))][flag+al].append(float(m.group(4)))
    if rows: kinds[(system(os.path.basename(f)),cpu)].append(rows)
for k in sorted(kinds):
    ms=kinds[k]
    print('## %s | %s | machines %d'%(k[0],k[1],len(ms)))
    groups=collections.defaultdict(list); worseN=[];worseF=[]
    for rows in ms:
        for r,b in rows.items():
            if not all(x in b for x in ('Nd','N6','Fd','F6')): continue
            n=max(b['Nd']+b['N6']); f=max(b['Fd']+b['F6'])
            groups[r[0]].append((statistics.mean(b['Fd']+b['F6'])-statistics.mean(b['Nd']+b['N6']), statistics.mean(b['Fd'])-statistics.mean(b['Nd'])))
            if n<100: worseN.append((r,n,f))
            if f<100: worseF.append((r,n,f))
    for g in sorted(groups):
        v=[x[0] for x in groups[g]]; d=[x[1] for x in groups[g]]
        print('   %-18s mean of both builds: median %+5.1f min %+5.1f max %+5.1f | default build only: median %+5.1f'%(g,statistics.median(v),min(v),max(v),statistics.median(d)))
    print('   rows under 100 in every round of both builds: without %d, with %d'%(len(worseN),len(worseF)))
    for r,n,f in worseN: print('      without: %-16s %-22s best %.1f (with %.1f)'%(r[0],r[1],n,f))
    for r,n,f in worseF: print('      with:    %-16s %-22s best %.1f (without %.1f)'%(r[0],r[1],f,n))
