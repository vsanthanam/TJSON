import sys, re, os
bad = 0
for root in sys.argv[1:]:
    for dp, dn, fn in os.walk(root):
        if '.build' in dp: continue
        for f in sorted(fn):
            if not f.endswith('.swift'): continue
            p = os.path.join(dp, f)
            lines = open(p).read().split('\n')
            for i, l in enumerate(lines):
                s = l.strip()
                if re.match(r'(@\w+(\([^)]*\))?\s+)*public\b', s) and not s.startswith('public extension'):
                    j = i - 1
                    while j >= 0 and lines[j].strip().startswith('@'):
                        j -= 1
                    if not lines[j].strip().startswith('///'):
                        bad += 1
                        print(f'{p}:{i+1}: {s[:110]}')
print('public declarations without docs:', bad)
