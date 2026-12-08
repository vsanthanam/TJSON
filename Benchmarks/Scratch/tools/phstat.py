import sys,re,collections,statistics
# phstat.py <logs>: per cpu, medians of each phase row (best ratio) and the C side's ns per op
d=collections.defaultdict(lambda: collections.defaultdict(list)); t=collections.defaultdict(lambda: collections.defaultdict(list)); n=collections.Counter()
for f in sys.argv[1:]:
    txt=open(f,errors='replace').read()
    pl=re.search(r'^(?:Model name:|AMD EPYC|Intel\(R\) Xeon|INTEL\(R\)).*$',txt,re.M); m=re.search(r'(EPYC \w+|PLATINUM \w+|Platinum \w+|Xeon\(R\) \d\w+)',pl.group(0) if pl else txt); cpu=(m.group(1) if m else '?')+(' Windows' if 'windows' in f.split('/')[-1] else ' Linux')
    n[cpu]+=1
    for l in txt.split('\n'):
        m=re.match(r'^(phases\S*|build|control-build)\s+((?:control kept |control shared |kept |shared )?(?:create|append 1M uint|free|whole)|array append 1M uint)\s+([\d.]+) ns/op\s+([\d.]+) ns/op\s+([\d.]+)%\s+([\d.]+)%',l)
        if m:
            k=m.group(1)+' '+m.group(2); d[cpu][k].append(float(m.group(6))); t[cpu][k].append((float(m.group(3)),float(m.group(4))))
for cpu in sorted(d):
    print('##',cpu,'machines',n[cpu])
    for k in d[cpu]:
        v=d[cpu][k]; c=[x[0] for x in t[cpu][k]]; s=[x[1] for x in t[cpu][k]]
        print('   %-36s rounds %2d median %6.1f min %6.1f max %6.1f >=100: %2d | C median %10.2f  Swift median %10.2f'%(k,len(v),statistics.median(v),min(v),max(v),sum(x>=100 for x in v),statistics.median(c),statistics.median(s)))
