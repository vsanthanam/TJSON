# Prints every instruction of the yyjson function and of the TJSON function that executed the
# most instructions in a callgrind profile taken with --dump-instr=yes, each with its execution
# count.
# usage: instr.py <callgrind.out> <binary> [objdump syntax flags...]
# With INSTR_FUNCTIONS set to space-separated parts of symbol names, prints the functions whose
# name contains one of them instead.
import collections
import os
import re
import subprocess
import sys

counts = collections.defaultdict(collections.Counter)
names = {}
files = {}
origin = {}
function = None
source = ''
address = 0
skip = False


def resolve(token, table=names):
    m = re.match(r'\((\d+)\)(?: (.*))?$', token)
    if not m:
        return token
    if m.group(2):
        table[m.group(1)] = m.group(2)
    return table.get(m.group(1), '?')


for line in open(sys.argv[1]):
    line = line.rstrip('\n')
    if line.startswith('fl='):
        source = resolve(line[3:], files)
    elif line.startswith(('fi=', 'fe=', 'cfi=', 'cfl=')):
        resolve(line[4:] if line[0] == 'c' else line[3:], files)
    elif line.startswith('fn='):
        function = resolve(line[3:])
        origin[function] = source
    elif line.startswith('cfn='):
        resolve(line[4:])
    elif line.startswith('calls='):
        skip = True
    elif re.match(r'^(0x[0-9a-f]+|\+\d+|-\d+|\*) ', line):
        parts = line.split()
        token = parts[0]
        if token.startswith('0x'):
            address = int(token, 16)
        elif token[0] == '+':
            address += int(token[1:])
        elif token[0] == '-':
            address -= int(token[1:])
        if skip:
            skip = False
        elif function and len(parts) > 2:
            counts[function][address] += int(parts[2])

ranked = []
for marker in ('CYYJSON', 'Sources/TJSON/'):
    group = [f for f in counts if marker in origin.get(f, '')]
    if group:
        ranked.append(max(group, key=lambda f: sum(counts[f].values())))
wanted = os.environ.get('INSTR_FUNCTIONS', '').split()
if wanted:
    ranked = sorted((f for f in counts if any(w in f for w in wanted)), key=lambda f: -sum(counts[f].values()))
for top in ranked:
    table = counts[top]
    print('function', top[:100])
    print('instructions executed', sum(table.values()))
    histogram = collections.Counter()
    for value in table.values():
        histogram[value] += 1
    print('-- execution count x instructions at that count')
    for value, n in sorted(histogram.items(), key=lambda kv: -kv[0] * kv[1])[:30]:
        print('%12d x %3d' % (value, n))
    print('-- instructions')
    dump = subprocess.run(
        ['llvm-objdump', '-d', '--no-show-raw-insn', *sys.argv[3:],
         '--start-address=%s' % hex(min(table)), '--stop-address=%s' % hex(max(table) + 8), sys.argv[2]],
        capture_output=True, text=True).stdout
    for line in dump.split('\n'):
        m = re.match(r'^\s*([0-9a-f]+):\s+(.*)$', line)
        if m and int(m.group(1), 16) in table:
            print('%12d  %s  %s' % (table[int(m.group(1), 16)], m.group(1), re.sub(r'\s*<[^>]*>', '', m.group(2))))
    print()
