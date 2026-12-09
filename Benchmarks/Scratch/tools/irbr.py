import re,sys
# usage: irbr.py <bench.ll> <closure suffix>... : the conditional branches of the closures of the build group in the
# benchmark's LLVM IR, in order, each with its condition, its two targets and its branch weights ("-" for none). A closure
# that only calls a merged function is followed into it. The compiler orders a loop's blocks by these weights, so where two
# closures hold the same loop and their blocks sit in different orders, this shows which branch carries a hint on one side
# only. The suffixes are the ends of the mangled names (U_SiTf3pSi1000000_n and U0_SiTf3pSi1000000_n for the two sides of
# array append). The IR comes from the swiftc line of hand-build.sh for the benchmark with -emit-ir and one thread.
ll=open(sys.argv[1]).read()
prof=dict(re.findall(r'^(!\d+) = !\{!"branch_weights",(.*)\}$',ll,re.M))
def body(name):
    m=re.search(r'^define [^\n]*@"?'+re.escape(name)+r'"?\([^\n]*\{\n(.*?)^\}',ll,re.M|re.S)
    return m.group(1) if m else None
def show(name):
    b=body(name)
    if b is None: print('no',name); return
    t=re.search(r'tail call swiftcc void @"([^"]*Tm)"',b)
    if t and b.count('\n')<6: print('  -> merged into',t.group(1)[-40:]); return show(t.group(1))
    n=0
    for l in b.split('\n'):
        m=re.match(r'\s*br i1 (\S+), label %("[^"]*"|[^,\s]+), label %("[^"]*"|[^,\s]+)',l)
        if m:
            n+=1; pm=re.search(r'!prof (!\d+)',l); w=prof.get(pm.group(1),'?') if pm else '-'
            w=re.sub(r' !"expected",','',w).replace('i32 ','').strip()
            print('   %2d  %-34s %-40s -> %-40s  [%s]'%(n,m.group(1)[:34],m.group(2)[:40],m.group(3)[:40],w))
        if 'switch ' in l: print('   switch',l.strip()[:80])
pre='$s11tjson_bench0B5Build33_327F7F0E6D18A37151F4FE32BBC1E0EBLL6budgetySd_tFyyXEf'
for s in sys.argv[2:]:
    print('==',s); show(pre+s)
