import re,sys,subprocess,collections
# usage: looporder.py <callgrind.out> <binary> <symbol-suffix> [count] : the instructions of one function that ran at least count times a call (1000), in address order, with runs per call and taken jumps (T), from a profile taken with --collect-jumps=yes --dump-instr=yes
out,binary,suffix=sys.argv[1:4]
names={}; cur=None; pos=0; ir=collections.defaultdict(collections.Counter); jt=collections.defaultdict(collections.Counter); calls=collections.Counter()
def nm(tok):
    m=re.match(r'\((\d+)\)(?: (.*))?',tok)
    if m.group(2): names[m.group(1)]=m.group(2)
    return m.group(1)
def p(tok):
    global pos
    if tok=='*': return pos
    if tok[0] in '+-': pos+=int(tok); return pos
    pos=int(tok,16); return pos
state=None; cfn=None
for l in open(out):
    l=l.rstrip('\n')
    if l.startswith('fn='): cur=nm(l[3:]); continue
    if l.startswith('cfn='): cfn=nm(l[4:]); continue
    if l.startswith(('jfn=','cob=','cfi=','cfl=','fl=','fi=','fe=','ob=','jfi=')):
        if l.startswith('jfn='): nm(l[4:])
        continue
    if l.startswith('calls='):
        calls[cfn]+=int(l[6:].split()[0]); state='call'; continue
    if l.startswith('jump=') or l.startswith('jcnd='):
        a=l.split('=')[1].split(); cnt=int(a[0].split('/')[0]); state=('jump',cnt,a[1]); continue
    m=re.match(r'^(0x[0-9a-f]+|\+\d+|-\d+|\*)(?: (\S+))?(?: (\d+))?',l)
    if m and cur:
        a=p(m.group(1))
        if state=='call': state=None; continue
        if isinstance(state,tuple): jt[cur][a]+=state[1]; state=None; continue
        if m.group(3): ir[cur][a]+=int(m.group(3))
fid=[i for i,n in names.items() if n.endswith(suffix)][0]
n=calls[fid]
dis=subprocess.run(['llvm-objdump','-d','--no-show-raw-insn','--x86-asm-syntax=intel','--start-address=%#x'%min(ir[fid]),'--stop-address=%#x'%(max(ir[fid])+16),binary],capture_output=True,text=True).stdout
text={}
for l in dis.split('\n'):
    m=re.match(r'\s+([0-9a-f]+):\s+(.*)',l)
    if m: text[int(m.group(1),16)]=re.sub(r'<[^>]*\+(0x[0-9a-f]+)>',r'<+\1>',m.group(2)).replace('\t',' ')
base=min(a for a in text) if text else 0
thr=float(sys.argv[4]) if len(sys.argv)>4 else 1000
for a in sorted(ir[fid]):
    if ir[fid][a]/n>=thr:
        print('%6x %9.0f %s %s'%(a,ir[fid][a]/n,('T%-8.0f'%(jt[fid][a]/n)) if jt[fid][a]/n>=thr else ' '*9,text.get(a,'?')))
