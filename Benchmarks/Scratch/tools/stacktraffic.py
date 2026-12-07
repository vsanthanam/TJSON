import collections,re,subprocess,sys
# usage: stacktraffic.py <tjson-bench> <data-dir> [group] [symbol-parts] [-v] : per dataset, the instructions the
# functions whose names contain one of the |-separated parts execute in one group (read= by default; the
# parts default to readRoot), and how many of them load from or store to the frame, counted by callgrind.
# -v adds the twelve most executed of those loads and stores. Compare two builds line by line: the same
# sources placed differently give the same counts, and a change that makes the compiler keep a value of
# the reader in memory shows as more loads and stores on documents that never reach the changed code.
args=[a for a in sys.argv[1:] if a!='-v']; verbose='-v' in sys.argv
binary,data=args[0],args[1]
group=args[2] if len(args)>2 else 'read='
parts=(args[3] if len(args)>3 else 'readRoot').split('|')
import os,tempfile
ins={};start={};cur=None;on=False
for l in subprocess.run(['objdump','-d','--no-show-raw-insn',binary],capture_output=True,text=True).stdout.split('\n'):
    m=re.match(r'^([0-9a-f]+) <(.*)>:$',l)
    if m:
        on=any(p in m.group(2) for p in parts); cur=int(m.group(1),16); continue
    if on:
        m=re.match(r'^\s*([0-9a-f]+):\s+(.*)$',l.rstrip())
        if m: ins[int(m.group(1),16)]=(m.group(2),cur)
for name in sorted(os.listdir(data)):
    if not name.endswith('.json'): continue
    with tempfile.TemporaryDirectory() as tmp:
        os.symlink(os.path.abspath(os.path.join(data,name)),os.path.join(tmp,name))
        out=os.path.join(tmp,'callgrind.out')
        subprocess.run(['valgrind','--tool=callgrind','--dump-instr=yes','--callgrind-out-file='+out,binary,tmp,'0.001',group],capture_output=True)
        cnt=collections.Counter();addr=0;callee=False
        for l in open(out):
            if l.startswith('calls='): callee=True; continue
            m=re.match(r'^(0x[0-9a-f]+|[+-]\d+|\*)\s+\S+\s+(\d+)',l)
            if not m: continue
            a=m.group(1)
            if a.startswith('0x'): addr=int(a,16)
            elif a!='*': addr+=int(a)
            if callee: callee=False; continue
            if addr in ins: cnt[addr]+=int(m.group(2))
    stack=[(c,a) for a,c in cnt.items() if re.search(r'\((%rsp|%rbp)\)|\[(sp|x29|fp)[,\]]',ins[a][0])]
    total=sum(cnt.values())
    print('%-22s instructions %11d  frame loads and stores %9d  %5.2f%%'%(name,total,sum(c for c,_ in stack),100*sum(c for c,_ in stack)/max(total,1)))
    if verbose:
        for c,a in sorted(stack,reverse=True)[:12]: print('    %9d  +%05x  %s'%(c,a-ins[a][1],ins[a][0]))
