import re,sys,collections,os
# usage: forms.py <log>... : per processor and form (a flag, at the default placement and with f5), rows whose best round is under 100 on some machine at both placements, with the range of best rounds over machines
def system(name):
    for p,s in (('ubuntu-24.04-arm','Linux arm64'),('ubuntu','Linux x86_64'),('macos-15-intel','macOS x86_64'),('macos','macOS arm64'),('windows-11-arm','Windows arm64'),('windows','Windows x86_64')):
        if name.startswith(p): return s
data=collections.defaultdict(lambda: collections.defaultdict(lambda: collections.defaultdict(dict)))
for log in sys.argv[1:]:
    cpu='';var=None
    t=collections.defaultdict(lambda: collections.defaultdict(list))
    for l in open(log,errors='replace'):
        s=l.strip()
        m=re.match(r'^(Model name:\s*|cpu: |machdep.cpu.brand_string: )?((Intel\(R\)|INTEL\(R\)|AMD EPYC|Neoverse|Apple M|Cobalt|Ampere).*)$', s)
        if m and not cpu: cpu=re.sub(r'\s+',' ',m.group(2))
        m=re.match(r'^==== variant (.*)$', l.rstrip())
        if m:
            v=m.group(1)
            f=re.search(r'-D(\w+)',v); form=f.group(1) if f else 'current'
            pl='f5' if 'align-all-functions=5' in v else 'default'
            var=(form,pl); continue
        m=re.match(r'^(\S+)\s+(.*?)\s+([\d.]+) (?:GB/s|ns/op)\s+([\d.]+) (?:GB/s|ns/op)\s+([\d.]+)%\s+([\d.]+)%\s*$', l.rstrip())
        if m and var and not m.group(1).startswith('control'): t[var][(m.group(1),m.group(2).strip().replace('.json',''))].append(float(m.group(6)))
    key=(system(os.path.basename(log)),re.sub(r' (\d+-Core Processor|CPU @.*|\(Virtual\))','',cpu))
    for var,rows in t.items():
        for k,x in rows.items(): data[key][var[0]][k].setdefault(var[1],[]).append(max(x))
for key in sorted(data):
    forms=data[key]; n=max(len(v.get('default',[])) for v in forms['current'].values())
    print('## %s | %s | %d machines'%(key[0],key[1],n))
    for form in forms:
        out=[]
        for k,pl in forms[form].items():
            d=pl.get('default',[]); f=pl.get('f5',[])
            under=[i for i in range(len(d)) if d[i]<100 and (i>=len(f) or f[i]<100)]
            if under: out.append('%s %s %.1f-%.1f/f5 %.1f-%.1f (%d of %d)'%(k[0],k[1],min(d),max(d),min(f) if f else 0,max(f) if f else 0,len(under),len(d)))
        print('   %-8s %s'%(form,'; '.join(out) if out else '-'))
