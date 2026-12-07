import re,sys,collections
# usage: abrule.py <flag> <log>... : for an A/B whose variants pair every placement with and without -D<flag>, applies the
# rule of section 5 to each form on each machine (under 100 in every round of its first build, then 100 in some round of
# another of its builds) and prints the rows that fail it in either form, then per CPU and row the range of the best round
flag=sys.argv[1]
fails=collections.defaultdict(list);tab=collections.defaultdict(lambda: collections.defaultdict(list));machines=collections.Counter()
for f in sys.argv[2:]:
    cpu='';form='base';place='default';per=collections.defaultdict(list)
    for l in open(f,errors='replace'):
        l=l.rstrip()
        if re.search(r'EPYC|Xeon|XEON|Neoverse|Apple M|Cobalt|i7-',l) and not cpu and 'echo' not in l: cpu=re.sub(r'Model name: *','',l.strip())
        m=re.match(r'^==== variant (.*)',l)
        if m:
            v=m.group(1); form='new' if '-D'+flag in v else 'base'
            place='f5' if 'functions=5' in v else 'f6' if 'functions=6' in v else 'nf' if 'nofallthru' in v else 'default'
        m=re.match(r'^(control-)?(\S+)\s+(\S+)\.json\s+([\d.]+) \S+\s+([\d.]+) \S+\s+([\d.]+)%\s+([\d.]+)%',l)
        if m and not m.group(1): per[(m.group(2),m.group(3),form,place)].append(float(m.group(7)))
    if not per: continue
    cpu=re.sub(r' (64|80|96)-Core Processor| CPU @.*|\(R\)|\(TM\)','',cpu).strip()
    osn=re.sub(r'-\d+\.log$','',f.split('/')[-1]); key=osn+' '+cpu; machines[key]+=1
    for (g,d) in sorted(set((k[0],k[1]) for k in per)):
        for form in ('base','new'):
            first=per.get((g,d,form,'default'),[])
            others=[max(per[(g,d,form,p)]) for p in ('f5','f6','nf') if (g,d,form,p) in per]
            tab[(key,g,d)][form].append((max(first),max(others) if others else 0))
            if first and max(first)<100 and (not others or max(others)<100):
                fails[(key,g,d,form)].append('%.1f/%.1f'%(max(first),max(others) if others else 0))
for k,n in sorted(machines.items()): print(n,k)
print('rows under 100 in every build of a form on some machine:')
for (key,g,d,form),v in sorted(fails.items()): print('  %-44s %-18s %-14s %-4s on %d of %d: %s'%(key[:44],g,d,form,len(v),machines[key],' '.join(v)))
if '-v' in sys.argv: sys.exit()
print('first build, range over machines of the best round: base | new')
for (key,g,d),v in sorted(tab.items()):
    b=[x[0] for x in v['base']];n=[x[0] for x in v['new']]
    print('  %-40s %-18s %-14s %5.1f-%5.1f | %5.1f-%5.1f  %+5.1f'%(key[:40],g,d,min(b),max(b),min(n),max(n),sum(n)/len(n)-sum(b)/len(b)))
