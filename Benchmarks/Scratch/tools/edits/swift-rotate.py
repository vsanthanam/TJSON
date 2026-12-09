import re
import sys

path = sys.argv[1]
lines = open(path).read().split("\n")
start = next((i for i, l in enumerate(lines) if re.match(r"\$s\S*0B5Build\S*yyXEfU0_SiTf3pSi1000000_n:", l)), None)
if start is None:
    sys.exit(0)
end = next(i for i in range(start, len(lines)) if lines[i].startswith("\t.size\t"))


def find(first, test):
    return next(i for i in range(first, end) if test(lines[i]))


zero = find(start, lambda l: l == "\txorl\t%r14d, %r14d")
entry_test = find(zero, lambda l: l == "\ttestq\t%rax, %rax")
entry_jump = find(entry_test, lambda l: l.startswith("\tje\t"))
top = find(entry_jump, lambda l: l.startswith(".LBB"))
increment = find(top, lambda l: l == "\tincq\t%r14")
increment_label = max(i for i in range(top, increment) if lines[i].startswith(".LBB"))
leave = max(i for i in range(top, increment_label) if lines[i].startswith("\tje\t"))
back_test = find(increment, lambda l: l == "\ttestq\t%rax, %rax")
back_jump = find(back_test, lambda l: l.startswith("\tjne\t"))
label = lines[increment_label].split(":")[0]
empty = lines[entry_jump].split("\t")[2]
out = lines[leave].split("\t")[2]
assert lines[back_jump].split("\t")[2] == lines[top].split(":")[0]
head = [label + ":", "\tincq\t%r14", ".Lrotated_head:", "\ttestq\t%rax, %rax", "\tje\t" + empty]
removed = {entry_jump, increment_label, increment, back_test, back_jump}
result = []
for i, l in enumerate(lines):
    if i in removed:
        continue
    if i == entry_test:
        result.append("\tjmp\t.Lrotated_head")
    elif i == top:
        result.extend(head)
        result.append(l)
    elif i == leave:
        result.append("\tjne\t" + label)
        result.append("\tjmp\t" + out)
    else:
        result.append(l)
open(path, "w").write("\n".join(result))
print("edit: swift-rotate", file=sys.stderr)
