import re
import sys

path = sys.argv[1]
lines = open(path).read().split("\n")
start = next((i for i, l in enumerate(lines) if re.match(r"\$s\S*0B5Build\S*yyXEfU3_:", l)), None)
if start is None:
    sys.exit(0)
end = next(i for i in range(start, len(lines)) if lines[i].startswith("\t.size\t"))
header = next(i for i in range(start, end) if re.match(r"\.LBB\d+_\d+:.*=>This Inner Loop Header", lines[i]))
edits = 0
for i in range(header, end):
    m = re.fullmatch(r"\tmovq\t(%rcx|%rdx), \(%r12\)", lines[i])
    if m:
        lines[i] = "\tmovq\t" + m.group(1) + ", 80(%rax)"
        edits += 1
assert edits == 2, edits
open(path, "w").write("\n".join(lines))
sys.stderr.write("edit: c-objadd-cursor-direct\n")
