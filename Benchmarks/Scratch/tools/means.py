import re, sys, collections, os
# usage: means.py [-r regex] <log>... : per processor/system and row (filtered), mean over machines of best ratio per build, and deltas vs first build
args=sys.argv[1:]; rx=None
if args[0]=='-r': rx=re.compile(args[1]); args=args[2:]
def system(name):
    for p,s in (('ubuntu-24.04-arm','Linux arm64'),('ubuntu','Linux x86_64'),('macos-15-intel','macOS x86_64'),('macos','macOS arm64'),('windows-11-arm','Windows arm64'),('windows','Windows x86_64')):
        if name.startswith(p): return s
agg=collections.defaultdict(lambda: collections.OrderedDict()); orders={}
for log in args:
    variant=None; t=collections.OrderedDict(); cpu=''; order=[]
    for l in open(log, errors='replace'):
        s=l.strip()
        m=re.match(r'^(Model name:\s*|cpu: |machdep.cpu.brand_string: )?((Intel\(R\)|INTEL\(R\)|AMD EPYC|Neoverse|Apple M|Cobalt|Ampere).*)$', s)
        if m and not cpu: cpu=re.sub(r'\s+',' ',m.group(2))
        m=re.match(r'^==== variant (.*)$', l.rstrip())
        if m:
            variant=m.group(1)
            if variant not in order: order.append(variant)
            continue
        m=re.match(r'^(\S+)\s+(.*?)\s+([\d.]+) (?:GB/s|ns/op)\s+([\d.]+) (?:GB/s|ns/op)\s+([\d.]+)%\s+([\d.]+)%\s*$', l.rstrip())
        if m and variant: t.setdefault((m.group(1), m.group(2).strip().replace('.json','')), collections.defaultdict(list))[variant].append(float(m.group(6)))
    if len(order)<2: continue
    key=(system(os.path.basename(log)),cpu); orders[key]=order
    for k,r in t.items():
        if rx and not rx.search(k[0]+' '+k[1]): continue
        if all(v in r for v in order): agg[key].setdefault(k,[]).append([max(r[v]) for v in order])
for key in sorted(agg):
    n=max(len(v) for v in agg[key].values())
    print('## %s | %s | machines %d | %s' % (key[0],key[1],n,' ; '.join(x.replace('-Xswiftc ','') for x in orders[key])))
    for k,v in agg[key].items():
        means=[sum(m[i] for m in v)/len(v) for i in range(len(v[0]))]
        print('  %-17s %-14s %6.1f  %s' % (k[0],k[1][:14],means[0],'  '.join('%+5.1f' % (x-means[0]) for x in means[1:])))
