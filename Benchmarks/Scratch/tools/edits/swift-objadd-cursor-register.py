import re
import sys

path = sys.argv[1]
lines = open(path).read().split("\n")
start = next((i for i, l in enumerate(lines) if re.match(r"\$s\S*0B5Build\S*yyXEfU4_:", l)), None)
if start is None:
    sys.exit(0)
end = next(i for i in range(start, len(lines)) if lines[i].startswith("\t.size\t"))
assert not any("%r11" in lines[i] for i in range(start, end))
header = next(i for i in range(start, end) if re.match(r"\.LBB\d+_\d+:.*=>This Inner Loop Header", lines[i]))
stores = [i for i in range(header, end) if lines[i] == "\tmovq\t%rax, 80(%rdi)"]
assert len(stores) == 2, stores
targets = set()
for s in stores:
    label = max(i for i in range(header, s) if lines[i].startswith(".LBB"))
    targets.add(lines[label].split(":")[0])
    lines[s] = "\tmovq\t%rax, (%r11)"
load = "\tleaq\t80(%rdi), %r11"
result = []
returns = 0
for i, l in enumerate(lines):
    if start <= i < end and l.startswith("\tjmp\t") and l.split("\t")[2].split()[0] in targets:
        result.append(load)
        returns += 1
    result.append(l)
    if i == header:
        result.append(load)
assert returns == 2, returns
open(path, "w").write("\n".join(result))
sys.stderr.write("edit: swift-objadd-cursor-register\n")
