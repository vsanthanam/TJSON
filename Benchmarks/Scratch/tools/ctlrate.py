import re, sys, collections, os
# usage: ctlrate.py [-q|-m] <log>... : per processor, how many rows (one per machine) are under 100 in every build of the job
# (best round of each build), for TJSON against yyjson and for yyjson's second copy against yyjson, over the rows that
# have a control; then each such row with its builds' ratios (-q leaves those out). It is the test of evidence.py applied
# to the control: what it reports for C against C is what the test reports with no difference in the code at all.
# -m prints instead one line for each machine that has such a row of TJSON's: its rows, and how many of the control's
# rows the same test finds on that same machine.
tj=collections.Counter(); ct=collections.Counter(); ntj=collections.Counter(); nct=collections.Counter()
flag_t=collections.defaultdict(list); flag_c=collections.defaultdict(list)
quiet='-q' in sys.argv
machines='-m' in sys.argv
def system(name):
    if name.startswith('ubuntu-24.04-arm'): return 'Linux arm64'
    if name.startswith('ubuntu'): return 'Linux x86_64'
    if name.startswith('macos-15-intel'): return 'macOS x86_64'
    if name.startswith('macos'): return 'macOS arm64'
    if name.startswith('windows-11-arm'): return 'Windows arm64'
    if name.startswith('windows'): return 'Windows x86_64'
    return name
for log in [a for a in sys.argv[1:] if a not in ('-q','-m')]:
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
    cpu=system(os.path.basename(log))+' '+cpu
    order=[v for v in order if any(v in r for r in t.values())]
    mine=[]; theirs=0; controls=0
    for k,r in t.items():
        if k[0].startswith('phases'): continue
        if len(r)<len(order): continue
        allunder=all(max(r[v])<100 for v in order)
        if k[0].startswith('control-'):
            nct[cpu]+=1; controls+=1
            if allunder: ct[cpu]+=1; theirs+=1; flag_c[cpu].append((k,[max(r[v]) for v in order]))
        else:
            if ('control-'+k[0],k[1]) not in t: continue
            ntj[cpu]+=1
            if allunder: tj[cpu]+=1; mine.append((k,[max(r[v]) for v in order])); flag_t[cpu].append(mine[-1])
    if machines and mine:
        print('%-26s %-36s control: %2d of %d rows under 100 in every build'%(cpu,os.path.basename(log),theirs,controls))
        for k,v in mine: print('      T  %-20s %-30s %s'%(k[0],k[1],' '.join('%.1f'%x for x in v)))
if machines: sys.exit(0)
for cpu in sorted(ntj):
    print('%-26s TJSON against yyjson: %4d rows, %2d under 100 in every build | yyjson\'s copy against yyjson: %4d rows, %3d under 100 in every build'%(cpu,ntj[cpu],tj[cpu],nct[cpu],ct[cpu]))
    if quiet: continue
    for k,v in flag_t[cpu]: print('      T  %-20s %-30s %s'%(k[0],k[1],' '.join('%.1f'%x for x in v)))
    for k,v in flag_c[cpu]: print('      C  %-20s %-30s %s'%(k[0],k[1],' '.join('%.1f'%x for x in v)))
