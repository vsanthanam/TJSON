import sys, re, os
bad = 0
for root in sys.argv[1:]:
    for dp, dn, fn in os.walk(root):
        if '.build' in dp: continue
        for f in fn:
            if not f.endswith('.swift'): continue
            p = os.path.join(dp, f)
            lines = open(p).read().split('\n')
            i = 0
            while i < len(lines):
                if lines[i].strip().startswith('///'):
                    j = i
                    while j < len(lines) and (lines[j].strip().startswith('///') or lines[j].strip().startswith('@') and not re.search(r'\b(func|var|let|struct|class|enum|init|subscript|typealias|case|extension|protocol)\b', lines[j])):
                        j += 1
                    decl = lines[j].strip() if j < len(lines) else ''
                    if not (re.search(r'\bpublic\b', decl) or decl.startswith('case ')):
                        bad += 1
                        print(f'{p}:{j+1}: {decl[:110]}')
                    i = j + 1
                else:
                    i += 1
print('undocumentable declarations with docs:', bad)
