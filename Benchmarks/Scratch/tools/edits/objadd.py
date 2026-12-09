import re
import sys

CLOSURE = r"\$s\S*0B5Build\S*yyXEfU4_:"


def closure(path):
    lines = open(path).read().split("\n")
    start = next((i for i, l in enumerate(lines) if re.match(CLOSURE, l)), None)
    if start is None:
        return None
    end = next(i for i in range(start, len(lines)) if lines[i].startswith("\t.size\t"))
    header = next(i for i in range(start, end) if re.match(r"\.LBB\d+_\d+:.*=>This Inner Loop Header", lines[i]))
    return lines, start, end, header


def at_header(path, inserted, name, scratch=None):
    found = closure(path)
    if found is None:
        return
    lines, start, end, header = found
    assert scratch is None or not any(scratch in lines[i] for i in range(start, end)), scratch + " is in use"
    lines[header + 1:header + 1] = inserted
    open(path, "w").write("\n".join(lines))
    sys.stderr.write("edit: %s\n" % name)


def second_load_direct(path, name):
    found = closure(path)
    if found is None:
        return
    lines, start, end, header = found
    sites = []
    for i in range(header, end):
        if lines[i] != "\tmovq\t(%r12), %rcx":
            continue
        following = next(l for l in lines[i + 1:end] if re.match(r"\t[a-z]", l) and not l.startswith("\t."))
        if following == "\tcmpq\t%rcx, 88(%rax)":
            sites.append(i)
    assert len(sites) == 1, "expected one load of the cursor through r12 before the compare, found %d" % len(sites)
    assert any(lines[i] == "\tleaq\t80(%rax), %r12" for i in range(start, header)), "r12 is not the cursor's address"
    lines[sites[0]] = "\tmovq\t80(%rax), %rcx"
    open(path, "w").write("\n".join(lines))
    sys.stderr.write("edit: %s\n" % name)
