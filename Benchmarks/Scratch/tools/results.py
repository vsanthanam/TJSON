import sys, re, os, collections
# usage: results.py <prefix> <out-dir> <log>... : writes one results file per machine, named by system and processor
prefix, out = sys.argv[1], sys.argv[2]
def system(name):
    for p, s in (('ubuntu-24.04-arm', 'linux-aarch64'), ('ubuntu', 'linux-x86_64'), ('macos-15-intel', 'macos-x86_64'), ('macos', 'macos-arm64'), ('windows-11-arm', 'windows-arm64'), ('windows', 'windows-x86_64')):
        if name.startswith(p): return s
def slug(cpu):
    c = cpu.lower()
    for pat, s in ((r'epyc (\w+)', 'epyc-%s'), (r'xeon\(r\) (\d\w+)', 'xeon-%s'), (r'platinum (\w+)', 'xeon-%s'), (r'i7-(\w+)', 'i7-%s'), (r'neoverse-(\w+)', 'neoverse-%s'), (r'apple (m\d)', '%s'), (r'cobalt (\d+)', 'cobalt-%s')):
        m = re.search(pat, c)
        if m: return s % m.group(1)
    return 'unknown'
seen = collections.Counter()
for log in sorted(sys.argv[3:]):
    cpu = ''; lines = []
    for l in open(log, errors='replace'):
        s = l.rstrip('\n')
        m = re.match(r'^(Model name:\s*|cpu: |machdep.cpu.brand_string: )?((Intel\(R\)|INTEL\(R\)|AMD EPYC|Neoverse|Apple M|Cobalt|Ampere).*)$', s.strip())
        if m and not cpu: cpu = re.sub(r'\s+', ' ', m.group(2).strip())
        if re.match(r'^== round|^==== (variant|placement)|^benchmark +dataset', s) or re.search(r'(GB/s|ns/op)\s+[\d.]+ (GB/s|ns/op)|geometric mean', s) or s.startswith('probe-'):
            if 'echo ' in s or 'tee ' in s or s.lstrip().startswith('"'): continue
            lines.append(s)
    if not lines: continue
    name = '%s-%s-%s' % (prefix, system(os.path.basename(log)), slug(cpu))
    seen[name] += 1
    if seen[name] > 1 and os.environ.get('ONE'): continue
    if seen[name] > 1: name += '-%d' % seen[name]
    open(os.path.join(out, name + '.txt'), 'w').write('cpu: %s\n' % cpu + '\n'.join(lines) + '\n')
    print(name, len(lines))
