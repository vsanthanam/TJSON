import re, sys
def load(path):
    cur=None; fns={}
    for l in open(path, errors='replace'):
        m=re.match(r'^([0-9a-f]+) <(.*)>:$', l)
        if m: cur=m.group(2); fns[cur]=[]; continue
        m=re.match(r'^\s*([0-9a-f]+):\s+(.*)$', l)
        if m and cur: fns[cur].append((int(m.group(1),16), re.sub(r'\s+',' ',m.group(2).strip())))
    return fns
def show(path, pred, pat, before, after, limit=2):
    fns = load(path)
    for n in fns:
        if not pred(n): continue
        rows=fns[n]
        idx=[i for i,(a,t) in enumerate(rows) if re.search(pat, t)]
        if not idx: continue
        print('==', n[:120], len(rows), len(idx))
        for i in idx[:limit]:
            for a,t in rows[max(0,i-before):i+after]: print('   %x  %s' % (a, re.sub(r'<.*','',t)[:64]))
            print('   --')
if __name__ == '__main__':
    path, sub, pat, before, after = sys.argv[1:6]
    subs = sub.split(',')
    show(path, lambda n: all(x in n for x in subs), pat, int(before), int(after))
