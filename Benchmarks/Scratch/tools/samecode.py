import re,subprocess,sys,collections
# usage: samecode.py <binary-a> <binary-b> [symbol-regex] : compares, function by function, the instructions of two builds with addresses removed
def load(path):
    out=subprocess.run(['objdump','-d','--no-show-raw-insn','-M','intel',path],capture_output=True,text=True).stdout
    fns=collections.OrderedDict();cur=None;start={}
    for l in out.split('\n'):
        m=re.match(r'^([0-9a-f]+) <(.+)>:$',l)
        if m: cur=m.group(2);fns[cur]=[];start[cur]=int(m.group(1),16);continue
        m=re.match(r'^\s*([0-9a-f]+):\s+(.*)$',l)
        if m and cur is not None:
            ins=m.group(2).strip()
            ins=re.sub(r'\b[0-9a-f]+ (<[^>]+>)',r'\1',ins)
            ins=re.sub(r'\s*# [0-9a-f]+ ',' # ',ins)
            ins=re.sub(r'\[rip\+0x[0-9a-f]+\]','[rip+X]',ins)
            fns[cur].append(ins)
    return fns,start
def strip(xs):
    xs=list(xs)
    while xs and re.match(r'^(nop|int3|cs nop|data16|xchg\s+ax,ax)',xs[-1]): xs.pop()
    return xs
a,sa=load(sys.argv[1]);b,sb=load(sys.argv[2]);pat=re.compile(sys.argv[3] if len(sys.argv)>3 else '.')
same=diff=n=0;bad=[]
for k in a:
    if not pat.search(k) or k not in b: continue
    x=strip(a[k]);y=strip(b[k])
    if x!=y:
        nop=re.compile(r'^(nop|int3|cs nop|data16|xchg\s+ax,ax)')
        x2=[i for i in x if not nop.match(i)];y2=[i for i in y if not nop.match(i)]
        if len(y2)==len(x2)+1 and y2[-1].startswith('jmp') and y2[:-1]==x2: y=x
        elif len(x2)==len(y2)+1 and x2[-1].startswith('jmp') and x2[:-1]==y2: y=x
        elif len(x)<60 and re.search(r'V(w|M)|Wl|Ma$|WO',k): continue
    if x==y: same+=1;n+=len(x)
    else: diff+=1;bad.append(k)
print('functions compared',same+diff,'identical',same,'instructions',n,'different',diff)
for k in bad[:10]:
    x=strip(a[k]);y=strip(b[k]);i=next((i for i,(p,q) in enumerate(zip(x,y)) if p!=q),min(len(x),len(y)))
    print('  ',k[:70],len(x),len(y),'|',x[i] if i<len(x) else '-','|',y[i] if i<len(y) else '-')
for k in sys.argv[4:]:
    if k=='--big':
        for q in sorted((q for q in a if pat.search(q) and q in b),key=lambda q:-len(a[q]))[:25]:
            print('  %6d %s %s  %s -> %s (mod 64: %d -> %d)'%(len(strip(a[q])),'same' if strip(a[q])==strip(b[q]) else 'DIFF',q[:60],hex(sa[q]),hex(sb[q]),sa[q]%64,sb[q]%64))
        continue
    print(k[:60],'starts at',hex(sa[k]),'and',hex(sb[k]),'| mod 64:',sa[k]%64,sb[k]%64)
