import sys

out_path = sys.argv[1]

intg = []
for i in range(1, 19):
    intg.append(f"            num = (UInt64(cur[{i}]) &- 0x30)")
    intg.append(f"            if _fastPath(num <= 9) {{ sig = num &+ sig &* 10 }} else {{ st = .sepr{i}; continue }}")
INTG = "\n".join(intg)

sepr = []
for i in range(1, 19):
    sepr.append(f"""        case .sepr{i}:
            if _fastPath(!charIsFP(t, cur[{i}])) {{
                cur += {i}
                numSetInt(val, sign, sig)
                ptr = cur
                return true
            }}
            dotPos = UInt(bitPattern: cur + {i})
            if _fastPath(cur[{i}] == 0x2E) {{ st = .frac{i}; continue }}
            cur += {i}
            sigEnd = UInt(bitPattern: cur)
            st = .expMore
            continue""")
SEPR = "\n".join(sepr)

frac = []
for i in range(1, 19):
    frac.append(f"""        case .frac{i}:
            num = (UInt64(cur[{i + 1}]) &- 0x30)
            if _fastPath(num <= 9) {{ sig = num &+ sig &* 10 }} else {{ cur += {i + 1}; st = .fracEnd; continue }}""")
    if i < 18:
        frac.append("            fallthrough")
FRAC = "\n".join(frac)

cases = ["    case intg"]
cases += [f"    case sepr{i}" for i in range(1, 19)]
cases += [f"    case frac{i}" for i in range(1, 19)]
cases += ["    case intgMore", "    case fracMore", "    case fracEnd", "    case expMore", "    case expFinish"]
CASES = "\n".join(cases)

tmpl = open(sys.argv[2]).read()
tmpl = tmpl.replace("@@CASES@@", CASES).replace("@@INTG@@", INTG).replace("@@SEPR@@", SEPR).replace("@@FRAC@@", FRAC)
open(out_path, "w").write(tmpl)
print("ok")
