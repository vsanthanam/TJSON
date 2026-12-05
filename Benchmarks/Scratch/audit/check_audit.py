import csv, os, re, collections
ROOT = os.environ['TJSON_REPO'].rstrip('/') + '/'
OUT = os.path.dirname(os.path.abspath(__file__)) + '/'
names = [n.strip() for n in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'api_names.txt')).read().split('\n') if n.strip()]
cache = {}
def line(path, no):
    if path not in cache:
        cache[path] = open(ROOT + path).read().split('\n')
    return cache[path][no - 1]
bad = 0
for fn, ncol in (('audit.tsv', 6), ('constants.tsv', 5)):
    rows = [l.rstrip('\n').split('\t') for l in open(OUT + fn)]
    assert all(len(r) == ncol for r in rows), fn
    body = rows[1:]
    if fn == 'audit.tsv':
        assert [r[0] for r in body] == names
    for r in body:
        status, loc = r[1], r[3]
        if loc == '-':
            assert status in ('NOT_APPLICABLE', 'MISSING'), r[0]
            continue
        for part in loc.split('; '):
            path, no = part.rsplit(':', 1)
            assert os.path.exists(ROOT + path), part
            text = line(path, int(no))
            # An enum case cannot carry `public`; it is public when its enum is.
            ok = ('public ' in text or bool(re.match(r'\s*case\b', text))) if status == 'PUBLIC' else bool(re.search(r'\b(func|let|var|struct)\b', text))
            if not ok:
                bad += 1
                print('CHECK', fn, r[0], status, part, '=>', text.strip()[:90])
    print(fn, len(body), collections.Counter(r[1] for r in body))
print('suspicious locations:', bad)
