import sys,re,collections,statistics
# usage: rowsum.py <cpu-regex> <row-regex> <log>... : for each kind of processor, row and build: machines, rounds, least, median and greatest `best`, rounds at 100% or more, machines where every round and where some round is
want=sys.argv[1]; roww=sys.argv[2]
data=collections.OrderedDict()
for f in sys.argv[3:]:
    txt=open(f,errors='replace').read()
    cpu=re.search(r'^(?:Model name:\s*|cpu: |machdep.cpu.brand_string: )?((?:AMD EPYC|Intel\(R\) Xeon|INTEL\(R\)|Neoverse|Cobalt|Apple M\d|Intel\(R\) Core).*)$',txt,re.M)
    cpu=cpu.group(1).strip() if cpu else '?'
    if not re.search(want,cpu): continue
    var='default'
    for l in txt.split('\n'):
        m=re.match(r'==== variant (.*)',l)
        if m: var=(m.group(1).strip() or 'default').replace('-Xswiftc -Xllvm -Xswiftc ','').replace('-Xswiftc -DTJSON_HINTED_NIL_CHECKS','+hinted'); continue
        m=re.match(r'(\S+)\s+(.*?)\s+[\d.]+ (?:ns/op|MB/s|GB/s)\s+[\d.]+ (?:ns/op|MB/s|GB/s)\s+([\d.]+)%\s+([\d.]+)%\s*$',l)
        if m and re.search(roww,m.group(1)+' '+m.group(2)):
            data.setdefault(cpu,collections.OrderedDict()).setdefault(m.group(1)+' '+m.group(2),collections.OrderedDict()).setdefault(var,collections.OrderedDict()).setdefault(f,[]).append(float(m.group(4)))
for cpu,rows in data.items():
    print('##',cpu)
    for row,vs in rows.items():
        print('  ',row)
        for v,ms in vs.items():
            allv=[x for xs in ms.values() for x in xs]
            print('      %-38s %2d machines %3d rounds  %5.1f %5.1f %5.1f  >=100: %3d rounds, all on %d, some on %d'%(v[:38],len(ms),len(allv),min(allv),statistics.median(allv),max(allv),sum(x>=100 for x in allv),sum(all(x>=100 for x in xs) for xs in ms.values()),sum(any(x>=100 for x in xs) for xs in ms.values())))
