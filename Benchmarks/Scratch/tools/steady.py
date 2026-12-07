import re,sys,collections
# usage: steady.py <log>... : per machine, how far yyjson's speed on one row moves between the rounds and builds of a job
# (the same C function on the same document every time): the largest ratio of fastest to slowest reading over all rows,
# the number of rows where it exceeds 1.25, and the median ratio
for f in sys.argv[1:]:
    cpu='';sp=collections.defaultdict(list)
    for l in open(f,errors='replace'):
        l=l.rstrip()
        if re.search(r'EPYC|Xeon|XEON|Neoverse|Apple M|Cobalt|i7-',l) and not cpu and 'echo' not in l: cpu=re.sub(r'Model name: *','',l.strip())
        m=re.match(r'^(control-)?(\S+)\s+(.+?)\s+([\d.]+) (\S+)\s+([\d.]+) \S+\s+([\d.]+)%\s+([\d.]+)%',l)
        if m and m.group(2)!='group': sp[(m.group(2),m.group(3))].append(float(m.group(4)))
    if not sp: continue
    r=sorted(max(v)/min(v) for v in sp.values() if min(v)>0 and len(v)>1)
    k=max(sp,key=lambda k:max(sp[k])/min(sp[k]) if min(sp[k])>0 else 0)
    print('%-34s %-26s rows %3d  median %.3f  over 1.25: %3d  largest %.2f (%s %s: %.2f to %.2f)'%(f.split('/')[-1][:34],cpu[:26],len(r),r[len(r)//2],sum(1 for x in r if x>1.25),r[-1],k[0],k[1][:22],min(sp[k]),max(sp[k])))
