import re, sys, collections
# Counts the jumps a function took: unconditional jumps, and conditional jumps taken out of those
# executed. Two implementations of one algorithm can execute the same instructions and differ in
# how many of their jumps are taken, which the instruction count does not show and which costs
# time on its own (section 10 of RESUME.md, taken jumps).
# usage: taken.py <callgrind.out> <part of a symbol name>...
# The profile needs --collect-jumps=yes --dump-instr=yes, for example
#   valgrind --tool=callgrind --collect-jumps=yes --dump-instr=yes --callgrind-out-file=cg.out \
#       tjson-bench <directory with one dataset> 0.02 read=
names = {}; function = None
tot = collections.defaultdict(lambda: [0, 0, 0, 0])   # jmp, jcc taken, jcc executed, instructions
skip = False
def resolve(token):
    m = re.match(r'\((\d+)\)(?: (.*))?$', token)
    if not m: return token
    if m.group(2): names[m.group(1)] = m.group(2)
    return names.get(m.group(1), '?')
for line in open(sys.argv[1]):
    line = line.rstrip('\n')
    if line.startswith('fn='): function = resolve(line[3:])
    elif line.startswith('cfn='): resolve(line[4:])
    elif line.startswith('calls='): skip = True
    elif line.startswith('jump='):
        tot[function][0] += int(line[5:].split()[0])
    elif line.startswith('jcnd='):
        a, b = line[5:].split()[0].split('/')
        tot[function][1] += int(a); tot[function][2] += int(b)
    elif re.match(r'^(0x[0-9a-f]+|\+\d+|-\d+|\*) ', line):
        if skip: skip = False
        elif function and len(line.split()) > 2: tot[function][3] += int(line.split()[2])
for want in sys.argv[2:]:
    for f, t in tot.items():
        if want in f and t[3] > 100000:
            print('%-50s instructions %9d  jmp %8d  jcc taken %8d of %8d  taken total %8d' % (f[:50], t[3], t[0], t[1], t[2], t[0] + t[1]))
