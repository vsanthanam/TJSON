# Prints every instruction of the function that executed the most instructions in a callgrind
# profile taken with --dump-instr=yes, each with its execution count.
# usage: instr.py <callgrind.out> <binary> [objdump syntax flags...]
import collections
import re
import subprocess
import sys

counts = collections.defaultdict(collections.Counter)
names = {}
function = None
address = 0
skip = False


def resolve(token):
    m = re.match(r'\((\d+)\)(?: (.*))?$', token)
    if not m:
        return token
    if m.group(2):
        names[m.group(1)] = m.group(2)
    return names.get(m.group(1), '?')


for line in open(sys.argv[1]):
    line = line.rstrip('\n')
    if line.startswith('fn='):
        function = resolve(line[3:])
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

top = max(counts, key=lambda f: sum(counts[f].values()))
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
