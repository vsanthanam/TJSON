import re, sys, subprocess, collections
# usage: fndiff.py <binary A> <binary B>: disassembles both and lists the functions whose instructions differ once addresses are taken out.
def funcs(path):
    out = subprocess.run(['llvm-objdump', '-d', '--no-show-raw-insn', '--no-leading-addr', path], capture_output=True, text=True).stdout
    f = collections.OrderedDict(); cur = None
    for l in out.splitlines():
        m = re.match(r'^<(.*)>:$', l)
        if m: cur = m.group(1); f[cur] = []; continue
        if cur is None or not l.strip(): continue
        s = l.strip()
        s = re.sub(r'0x[0-9a-f]+ <([^>]*)>', r'<\1>', s)
        s = re.sub(r'\s*#\s*0x[0-9a-f]+', ' #', s)
        s = re.sub(r'-?0x[0-9a-f]+\(%rip\)', 'X(%rip)', s)
        s = re.sub(r'\s+', ' ', s)
        s = re.sub(r'^(nop|int3|xchgw\s+%ax, %ax|data16.*|cs\s+nopw.*)\b.*$', 'PAD', s)
        if s == 'PAD' or s.startswith('nop'): continue
        f[cur].append(s)
    return f
a = funcs(sys.argv[1]); b = funcs(sys.argv[2])
same = [k for k in a if k in b and a[k] == b[k]]
diff = [k for k in a if k in b and a[k] != b[k]]
print('functions in A %d, in B %d, in both %d, same instructions %d, different %d, only in A %d, only in B %d' % (len(a), len(b), len(same) + len(diff), len(same), len(diff), len([k for k in a if k not in b]), len([k for k in b if k not in a])))
for k in diff: print('  differs: %s (%d and %d instructions)' % (k, len(a[k]), len(b[k])))
for k in a:
    if k not in b: print('  only in A:', k)
for k in b:
    if k not in a: print('  only in B:', k)
