import re,collections,sys
# instrhist.py <callgrind.out with --dump-instr=yes> <name-regex>...: per function, calls, instructions per call, and how many instructions run on which share of the calls
names={}; cur=None; cfn=None; expect=False; ir=collections.defaultdict(collections.Counter); calls=collections.Counter(); last=0
def nm(tok):
    m=re.match(r'\((\d+)\)(?: (.*))?',tok)
    if m.group(2): names[m.group(1)]=m.group(2)
    return m.group(1)
for l in open(sys.argv[1]):
    l=l.rstrip('\n')
    if l.startswith('fn='): cur=nm(l[3:]); continue
    if l.startswith('cfn='): cfn=nm(l[4:]); continue
    if l.startswith('calls='): calls[cfn]+=int(l[6:].split()[0]); expect=True; continue
    m=re.match(r'^(0x[0-9a-f]+|\+\d+|-\d+|\*) (\S+) (\d+)',l)
    if m:
        a=m.group(1)
        addr=int(a,16) if a.startswith('0x') else (last if a=='*' else last+int(a))
        last=addr
        if expect: expect=False; continue
        ir[cur][addr]+=int(m.group(3))
for i,n in names.items():
    if any(re.search(p,n) for p in sys.argv[2:]) and calls[i]:
        c=calls[i]; tot=sum(ir[i].values())
        print('%s\n   calls %d, instructions per call %.2f'%(n,c,tot/c))
        h=collections.Counter(round(v/c,3) for v in ir[i].values())
        for share in sorted(h,reverse=True):
            if share>=0.001: print('   %4d instructions on %5.1f%% of the calls'%(h[share],share*100))
