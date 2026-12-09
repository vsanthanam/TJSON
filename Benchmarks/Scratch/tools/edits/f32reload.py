import re
import sys


def edit(path, function, name):
    lines = open(path).read().split("\n")
    start = next((i for i, l in enumerate(lines) if re.match(function, l)), None)
    if start is None:
        return
    end = next(i for i in range(start, len(lines)) if lines[i].startswith("\t.size\t"))
    sites = []
    for i in range(start, end):
        m = re.match(r"\tmovq\t\((%r\w+),(%r\w+)\), (%r\w+)$", lines[i])
        if not m:
            continue
        following = [l for l in lines[i + 1:end] if re.match(r"\t[a-z]", l) and not l.startswith("\t.")][:8]
        for l in following:
            if re.match(r"\tmovq\t" + m.group(3) + r", \(%r\w+,%r\w+\)$", l):
                sites.append(i)
                break
            if l.rstrip().endswith(m.group(3)):
                break
    assert len(sites) == 1, "expected one reload of the digits, found %d" % len(sites)
    lines[sites[0]] = lines[sites[0]].replace("\tmovq\t", "\tleaq\t", 1)
    open(path, "w").write("\n".join(lines))
    sys.stderr.write("edit: %s\n" % name)
