import re,os,sys
# usage: cycle.py <trace> <addr> [-v] : one cycle between two visits of addr: instructions, jumps, taken jumps
p,at=sys.argv[1],sys.argv[2]
rows=[l.rstrip('\n').split('\t') for l in open(p)]
idx=[i for i,(a,_) in enumerate(rows) if a==at]
if len(idx)<2: print('no cycle',len(rows)); sys.exit()
a,b=idx[0],idx[1]
cyc=rows[a:b]; taken=0; out=[]
for k,(ad,ins) in enumerate(cyc):
    nxt=rows[a+k+1][0]; t=''
    if re.match(r'j\w+|call|ret',ins):
        d=int(nxt,16)-int(ad,16)
        if d<0 or d>15: t='  <== taken'; taken+=1
    out.append('%s %s%s'%(ad, re.sub(r'<.*>','',ins)[:60], t))
print('instructions',len(cyc),'jumps',sum(1 for _,i in cyc if re.match(r'j\w+|call|ret',i)),'taken',taken)
if '-v' in sys.argv: print('\n'.join(o for o in out if 'taken' in o or '-vv' in sys.argv))
