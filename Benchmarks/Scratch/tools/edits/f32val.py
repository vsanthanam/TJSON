import glob
import os
import re
import sys


def edit(path, function, call, register, mode, name):
    lines = open(path).read().split("\n")
    start = next((i for i, l in enumerate(lines) if re.match(function, l)), None)
    if start is None:
        return
    end = next(i for i in range(start, len(lines)) if lines[i].startswith("\t.size\t"))
    body = lines[start:end]
    assert not any("%xmm7" in l for l in body), "xmm7 is in use"
    found = False
    for other in [path] + sorted(glob.glob(os.path.join(os.path.dirname(path), "*.s"))):
        text = open(other).read().split("\n")
        callee = next((i for i, l in enumerate(text) if re.match(call[1], l)), None)
        if callee is None:
            continue
        callee_end = next(i for i in range(callee, len(text)) if text[i].startswith("\t.size\t"))
        assert not any("%xmm7" in l or re.match(r"\tcallq?\t", l) for l in text[callee:callee_end]), "the callee is not a leaf that leaves xmm7 alone"
        found = True
        break
    assert found, "callee not found"
    out = lines[:start]
    sites = 0
    for l in body:
        if re.match(call[0], l):
            if mode == "xmm":
                out += ["\tmovq\t" + register + ", %xmm7", l, "\tmovq\t%xmm7, " + register]
            else:
                out += ["\t.byte\t0x0f, 0x1f, 0x44, 0x00, 0x00", l, "\t.byte\t0x0f, 0x1f, 0x44, 0x00, 0x00"]
            sites += 1
        else:
            out.append(l)
    assert sites >= 1
    open(path, "w").write("\n".join(out + lines[end:]))
    sys.stderr.write("edit: %s at %d call sites\n" % (name, sites))
