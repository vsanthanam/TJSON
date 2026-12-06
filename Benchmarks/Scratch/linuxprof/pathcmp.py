import re, sys
# usage: pathcmp.py <trace> <float fn start hex> <float fn end hex> : for the instructions between two visits of the float writer, prints per distinct path its length and how many of its instructions load from or store to the stack
rows=[l.rstrip('\n').split('\t') for l in open(sys.argv[1])]
lo=int(sys.argv[2],16); hi=int(sys.argv[3],16)
segs=[]; cur=[]; infn=False
for a,ins in rows:
    x=int(a,16)
    if lo<=x<hi:
        if not infn: segs.append(cur); cur=[]; infn=True
        continue
    infn=False; cur.append(ins)
seen={}
for s in segs[1:]:
    loads=sum(1 for i in s if re.search(r',\s*(BYTE|WORD|DWORD|QWORD) PTR \[r[sb]p', i) or re.match(r'(test|cmp)\s+(BYTE|WORD|DWORD|QWORD) PTR \[r[sb]p', i))
    stores=sum(1 for i in s if re.match(r'mov\w*\s+(BYTE|WORD|DWORD|QWORD) PTR \[r[sb]p', i))
    jumps=sum(1 for i in s if re.match(r'(j\w+|call|ret)\b', i))
    seen[(len(s),loads,stores)]=seen.get((len(s),loads,stores),0)+1
for (n,l,st),c in sorted(seen.items()):
    print('   path of %3d instructions, %d stack loads, %d stack stores  (seen %d times)'%(n,l,st,c))
