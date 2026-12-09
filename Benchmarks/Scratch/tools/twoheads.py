import re, sys, collections, os, statistics
# usage: twoheads.py [-c regex] <logs of commit A> -- <logs of commit B> : the default build's ratio (best round) of each
# row per kind of processor at each commit, for the rows whose median over machines is under 100 at either. A row whose
# "group name" matches the regex is marked as one whose TJSON side changed between the two (fndiff.py on the two binaries
# says which functions did); the default is the rows 0d2ac2a changed against 1a1680c.
changed = r'^patch |^build (array append|prepend)'
if sys.argv[1] == '-c': changed = sys.argv[2]; del sys.argv[1:3]
def load(logs):
    d=collections.defaultdict(lambda: collections.defaultdict(list))
    for log in logs:
        variant=None; cpu=''; t=collections.defaultdict(list); first=None
        for l in open(log, errors='replace'):
            s=l.strip()
            m=re.match(r'^(Model name:\s*|cpu: |machdep.cpu.brand_string: )?((Intel\(R\)|INTEL\(R\)|AMD EPYC|Neoverse|Apple M|Cobalt|Ampere).*)$', s)
            if m and not cpu: cpu=re.sub(r'\s+',' ',m.group(2).strip())
            m=re.match(r'^==== (?:variant|placement) (.*)$', l.rstrip())
            if m:
                variant=m.group(1)
                if first is None: first=variant
                continue
            m=re.match(r'^(\S+)\s+(.*?)\s+[\d.]+ (?:GB/s|ns/op)\s+[\d.]+ (?:GB/s|ns/op)\s+([\d.]+)%\s+([\d.]+)%\s*$', l.rstrip())
            if m and variant is None: variant='default'; first=variant
            if m and variant==first: t[(m.group(1), m.group(2).strip().replace('.json',''))].append(float(m.group(4)))
        cpu=re.sub(r'Intel\(R\) Xeon\(R\) Platinum |INTEL\(R\) XEON\(R\) PLATINUM |Intel\(R\) Xeon\(R\) |Intel\(R\) Core\(TM\) |AMD | \d+-Core Processor| CPU @.*','',cpu)
        for k,v in t.items():
            if k[0].startswith('phases') or k[0].startswith('control-'): continue
            d[cpu][k].append(max(v))
    return d
i=sys.argv.index('--'); A=load(sys.argv[1:i]); B=load(sys.argv[i+1:])
for cpu in sorted(set(A)&set(B)):
    print('## %s | machines %d and %d'%(cpu,max(len(v) for v in A[cpu].values()),max(len(v) for v in B[cpu].values())))
    for k in A[cpu]:
        if k not in B[cpu]: continue
        a=A[cpu][k]; b=B[cpu][k]; ma=statistics.median(a); mb=statistics.median(b)
        if ma<100 or mb<100:
            print('  %-18s %-30s A %5.1f..%5.1f median %5.1f | B %5.1f..%5.1f median %5.1f | %s'%(k[0],k[1],min(a),max(a),ma,min(b),max(b),mb,'TJSON side changed' if re.search(changed, k[0]+' '+k[1]) else 'same instructions at both'))
