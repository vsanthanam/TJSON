import re,glob,collections,sys
# usage: rowtab.py <cpu-regex> <group> <dataset> <log>... : per machine and build, the best-of column of one row and of its control, and both sides' speeds
cpure,group,ds=sys.argv[1:4]
for f in sorted(sys.argv[4:]):
    cpu='';var='default';rows=collections.OrderedDict()
    for l in open(f,errors='replace'):
        l=l.rstrip()
        if re.search(r'EPYC|Xeon|XEON|Neoverse|Apple M|Cobalt|i7-',l) and not cpu and 'echo' not in l: cpu=l.strip()
        m=re.match(r'^==== variant (.*)',l)
        if m: var=m.group(1).replace('-Xswiftc -Xllvm -Xswiftc ','').replace('-Xswiftc ','')
        m=re.match(r'^(control-)?'+re.escape(group)+r'\s+'+re.escape(ds)+r'\s+([\d.]+) \S+\s+([\d.]+) \S+\s+([\d.]+)%\s+([\d.]+)%',l)
        if m: rows.setdefault((var,'C' if m.group(1) else 'T'),[]).append((float(m.group(5)),float(m.group(2)),float(m.group(3))))
    if not re.search(cpure,cpu,re.I) or not rows: continue
    print(f.split('-')[-1][:12])
    for (v,g),xs in rows.items():
        print('   %-28s %s  %s   c:%s t:%s'%(v[:28],g,' '.join('%5.1f'%x[0] for x in xs),'/'.join('%.2f'%x[1] for x in xs),'/'.join('%.2f'%x[2] for x in xs)))
