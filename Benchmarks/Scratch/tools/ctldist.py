import re, sys, collections, os, statistics
# usage: ctldist.py <log>... : per processor and system, how the default build's ratios (best round of each row on each
# machine) are spread, for TJSON against yyjson and for yyjson's second copy against yyjson (the control groups), over the
# rows that have a control. The second line is what one C library reads against itself from its place alone.
T=collections.defaultdict(list); C=collections.defaultdict(list)
def system(name):
    if name.startswith('ubuntu-24.04-arm'): return 'Linux arm64'
    if name.startswith('ubuntu'): return 'Linux x86_64'
    if name.startswith('macos-15-intel'): return 'macOS x86_64'
    if name.startswith('macos'): return 'macOS arm64'
    if name.startswith('windows-11-arm'): return 'Windows arm64'
    if name.startswith('windows'): return 'Windows x86_64'
    return name
for log in sys.argv[1:]:
    variant=None; t=collections.OrderedDict(); cpu=''; order=[]
    for l in open(log, errors='replace'):
        s=l.strip()
        m=re.match(r'^(Model name:\s*|cpu: |machdep.cpu.brand_string: )?((Intel\(R\)|INTEL\(R\)|AMD EPYC|Neoverse|Apple M|Cobalt|Ampere).*)$', s)
        if m and not cpu: cpu=re.sub(r'\s+',' ',m.group(2).strip())
        m=re.match(r'^==== (?:variant|placement) (.*)$', l.rstrip())
        if m:
            variant=m.group(1)
            if variant not in order: order.append(variant)
            continue
        m=re.match(r'^(\S+)\s+(.*?)\s+[\d.]+ (?:GB/s|ns/op)\s+[\d.]+ (?:GB/s|ns/op)\s+([\d.]+)%\s+([\d.]+)%\s*$', l.rstrip())
        if m and not variant: variant='default'; order.append(variant)
        if m and variant: t.setdefault((m.group(1), m.group(2).strip().replace('.json','')), collections.defaultdict(list))[variant].append(float(m.group(4)))
    if not order: continue
    cpu=re.sub(r'Intel\(R\) Xeon\(R\) Platinum |INTEL\(R\) XEON\(R\) PLATINUM |Intel\(R\) Xeon\(R\) |Intel\(R\) Core\(TM\) |AMD | \d+-Core Processor| CPU @.*','',cpu)
    key=system(os.path.basename(log))+' '+cpu
    first=order[0]
    for k,r in t.items():
        if k[0].startswith('phases') or first not in r: continue
        if k[0].startswith('control-'): C[key].append(max(r[first]))
        elif ('control-'+k[0],k[1]) in t: T[key].append(max(r[first]))
def line(v):
    n=len(v); v=sorted(v)
    q=lambda p: v[min(n-1,int(p*n))]
    return 'n %5d  <100 %5.1f%%  <99 %5.1f%%  <98 %5.1f%%  <95 %4.1f%%  p1 %5.1f p5 %5.1f p25 %5.1f median %5.1f'%(n,100*sum(x<100 for x in v)/n,100*sum(x<99 for x in v)/n,100*sum(x<98 for x in v)/n,100*sum(x<95 for x in v)/n,q(.01),q(.05),q(.25),q(.5))
for key in sorted(T):
    print(key); print('   TJSON / yyjson        ',line(T[key])); print('   yyjson copy / yyjson  ',line(C[key]))
