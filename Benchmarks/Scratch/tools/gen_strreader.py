import sys

out_path = sys.argv[1]
tmpl = open(sys.argv[2]).read()

def skip(fn, state_end, indent, self_state):
    lines = []
    for i in range(16):
        adv = f"src += {i}; " if i else ""
        lines.append(f"{indent}if _slowPath(!{fn}(t, src[{i}])) {{ {adv}st = {state_end}; continue }}")
    lines.append(f"{indent}src += 16")
    lines.append(f"{indent}st = {self_state}")
    lines.append(f"{indent}continue")
    return "\n".join(lines)

def copy(fn, state_utf8, indent, self_state):
    lines = []
    for i in range(16):
        if i == 0:
            body = f"st = {state_utf8}; continue"
        else:
            body = f"moveForward(dst, src, {i}); dst += {i}; src += {i}; st = {state_utf8}; continue"
        lines.append(f"{indent}if _slowPath(!{fn}(t, src[{i}])) {{ {body} }}")
    lines.append(f"{indent}copy16(dst, src)")
    lines.append(f"{indent}dst += 16")
    lines.append(f"{indent}src += 16")
    lines.append(f"{indent}st = {self_state}")
    lines.append(f"{indent}continue")
    return "\n".join(lines)

ind4 = " " * 16
ind3 = " " * 12
tmpl = tmpl.replace("@@SKIP_DQ@@", skip("charIsAsciiSkip", ".skipAsciiEnd", ind4, ".skipAscii"))
tmpl = tmpl.replace("@@SKIP_SQ@@", skip("charIsAsciiSkipSQ", ".skipAsciiEnd", ind4, ".skipAscii"))
tmpl = tmpl.replace("@@COPY_DQ@@", copy("charIsAsciiSkip", ".copyUTF8", ind4, ".copyAscii"))
tmpl = tmpl.replace("@@COPY_SQ@@", copy("charIsAsciiSkipSQ", ".copyUTF8", ind4, ".copyAscii"))
tmpl = tmpl.replace("@@SKIP_ID@@", skip("charIsIDAscii", ".skipAsciiEnd", ind3, ".skipAscii"))
tmpl = tmpl.replace("@@COPY_ID@@", copy("charIsIDAscii", ".copyUTF8", ind3, ".copyAscii"))
open(out_path, "w").write(tmpl)
print("ok")
