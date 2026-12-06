import sys,re
# usage: fnnorm.py <objdump.s> <symbol part> : prints the function's instructions with addresses replaced by offsets from its start
src, part = sys.argv[1], sys.argv[2]
on=False; base=0
for l in open(src):
    m=re.match(r'^([0-9a-f]+) <(.*)>:$', l)
    if m:
        on = part in m.group(2) and 'Formatted' not in m.group(2) if len(sys.argv)<4 else part in m.group(2)
        base=int(m.group(1),16); continue
    if not on: continue
    m=re.match(r'^\s*([0-9a-f]+):\s+(.*)$', l.rstrip())
    if not m: continue
    ins=m.group(2)
    ins=re.sub(r'\s+',' ',ins)
    def rel(mm):
        a=int(mm.group(1),16)
        return 'L%x'%(a-base) if 0<=a-base<0x4000 else 'EXT'
    ins=re.sub(r'\b([0-9a-f]{4,}) <[^>]*>', rel, ins)
    ins=re.sub(r'\[rip ?[+-] ?0x[0-9a-f]+\]( *#.*)?','[rip+X]',ins)
    ins=re.sub(r'#.*$','',ins).strip()
    print(ins)
