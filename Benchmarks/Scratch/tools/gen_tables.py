import re, sys

src = open(sys.argv[1]).read()
out_path = sys.argv[2]

def strip_comments(s):
    return re.sub(r'/\*.*?\*/', '', s, flags=re.S)

def find_table(name):
    m = re.search(r'static const [\w ]+?\b' + re.escape(name) + r'\s*\[[^\]]*\]\s*=\s*\{', src)
    if not m:
        raise SystemExit('table not found: ' + name)
    i = m.end()
    depth = 1
    j = i
    while depth:
        c = src[j]
        if c == '{': depth += 1
        elif c == '}': depth -= 1
        j += 1
    return strip_comments(src[i:j-1])

def split_top(body):
    items, depth, cur, i = [], 0, '', 0
    while i < len(body):
        c = body[i]
        if c == "'":
            k = i + 1
            if body[k] == '\\': k += 1
            k += 1
            assert body[k] == "'", body[i:i+6]
            cur += body[i:k+1]
            i = k + 1
            continue
        if c in '({': depth += 1
        elif c in ')}': depth -= 1
        if c == ',' and depth == 0:
            items.append(cur.strip()); cur = ''
        else:
            cur += c
        i += 1
    if cur.strip(): items.append(cur.strip())
    return items

ESC = {'n': 10, 't': 9, 'r': 13, 'b': 8, 'f': 12, '\\': 92, "'": 39, '"': 34, '0': 0}

def ev(tok):
    tok = tok.strip()
    m = re.fullmatch(r'U64\(\s*0x([0-9A-Fa-f]+)\s*,\s*0x([0-9A-Fa-f]+)\s*\)', tok)
    if m: return (int(m.group(1), 16) << 32) | int(m.group(2), 16)
    if tok.startswith("'"):
        inner = tok[1:-1]
        if inner.startswith('\\'): return ESC[inner[1]]
        assert len(inner) == 1, tok
        return ord(inner)
    return int(tok, 0)

def ints(name):
    return [ev(t) for t in split_top(find_table(name))]

def emit(name, typ, vals, per, fmt):
    lines = ['private let %s: [%s] = [' % (name, typ)]
    for i in range(0, len(vals), per):
        lines.append('    ' + ', '.join(fmt % v for v in vals[i:i+per]) + ',')
    lines.append(']')
    return '\n'.join(lines)

parts = []
def table(cname, sname, typ, n, per, fmt):
    v = ints(cname)
    assert len(v) == n, (cname, len(v), n)
    parts.append(emit(sname, typ, v, per, fmt))

table('char_table1', 'charTable1', 'UInt8', 256, 16, '0x%02X')
table('char_table2', 'charTable2', 'UInt8', 256, 16, '0x%02X')
table('char_table3', 'charTable3', 'UInt8', 256, 16, '0x%02X')
table('hex_conv_table', 'hexConvTable', 'UInt8', 256, 16, '0x%02X')
parts.append('private let f64Pow10Table: [Double] = [\n    ' + ',\n    '.join(', '.join('1e%d' % e for e in range(s, min(s + 8, 23))) for s in range(0, 23, 8)) + ',\n]')
table('u64_pow10_table', 'u64Pow10Table', 'UInt64', 20, 4, '0x%016X')
table('pow10_sig_table', 'pow10SigTable', 'UInt64', 668 * 2, 2, '0x%016X')
table('digit_table', 'digitTable', 'UInt8', 200, 20, '0x%02X')
table('dec_trailing_zero_table', 'decTrailingZeroTable', 'UInt8', 100, 20, '%d')

div = split_top(find_table('div_pow10_table'))
assert len(div) == 20
flat = []
for d in div:
    f = split_top(d.strip()[1:-1])
    assert len(f) == 4
    flat += [ev(f[0]), ev(f[1]), ev(f[2]), ev(f[3])]
lines = ['private let divPow10Table: [UInt64] = [']
for i in range(0, len(flat), 4):
    lines.append('    0x%016X, 0x%016X, %d, %d,' % tuple(flat[i:i+4]))
lines.append(']')
parts.append('\n'.join(lines))

table('enc_table_cpy', 'encTableCpy', 'UInt8', 256, 16, '%d')
table('enc_table_cpy_slash', 'encTableCpySlash', 'UInt8', 256, 16, '%d')
table('enc_table_esc', 'encTableEsc', 'UInt8', 256, 16, '%d')
table('enc_table_esc_slash', 'encTableEscSlash', 'UInt8', 256, 16, '%d')
table('esc_hex_char_table', 'escHexCharTable', 'UInt8', 512, 16, '0x%02X')
table('esc_hex_char_table_lower', 'escHexCharTableLower', 'UInt8', 512, 16, '0x%02X')
table('esc_single_char_table', 'escSingleCharTable', 'UInt8', 512, 16, '0x%02X')

layout = [
    ('char1', 'charTable1', 'UInt8', 256),
    ('char2', 'charTable2', 'UInt8', 256),
    ('char3', 'charTable3', 'UInt8', 256),
    ('hexConv', 'hexConvTable', 'UInt8', 256),
    ('encCpy', 'encTableCpy', 'UInt8', 256),
    ('encCpySlash', 'encTableCpySlash', 'UInt8', 256),
    ('encEsc', 'encTableEsc', 'UInt8', 256),
    ('encEscSlash', 'encTableEscSlash', 'UInt8', 256),
    ('escHexChar', 'escHexCharTable', 'UInt8', 512),
    ('escHexCharLower', 'escHexCharTableLower', 'UInt8', 512),
    ('escSingleChar', 'escSingleCharTable', 'UInt8', 512),
    ('digit', 'digitTable', 'UInt8', 200),
    ('decTrailingZero', 'decTrailingZeroTable', 'UInt8', 100),
    ('f64Pow10', 'f64Pow10Table', 'Double', 23),
    ('u64Pow10', 'u64Pow10Table', 'UInt64', 20),
    ('divPow10', 'divPow10Table', 'UInt64', 80),
    ('pow10Sig', 'pow10SigTable', 'UInt64', 1336),
]
size = {'UInt8': 1, 'UInt64': 8, 'Double': 8}
ofs = 0
fields = []
copies = []
for (field, arr, typ, n) in layout:
    a = size[typ]
    ofs = (ofs + a - 1) // a * a
    fields.append((field, typ, ofs))
    copies.append((arr, typ, ofs, n))
    ofs += n * a
total = (ofs + 63) // 64 * 64

out = []
out.append('struct Tables: @unchecked Sendable {')
out.append('    let base: UnsafeRawPointer')
out.append('')
out.append('    init() {')
out.append('        let mem = UnsafeMutableRawPointer.allocate(byteCount: %d, alignment: 64)' % total)
for (arr, typ, o, n) in copies:
    out.append('        precondition(%s.count == %d)' % (arr, n))
    out.append('        %s.withUnsafeBytes { mem.advanced(by: %d).copyMemory(from: $0.baseAddress.unsafelyUnwrapped, byteCount: $0.count) }' % (arr, o))
out.append('        base = UnsafeRawPointer(mem)')
out.append('    }')
for (field, typ, o) in fields:
    out.append('')
    out.append('    @inline(__always)')
    out.append('    var %s: UnsafePointer<%s> {' % (field, typ))
    if o == 0:
        out.append('        base.assumingMemoryBound(to: %s.self)' % typ)
    else:
        out.append('        base.advanced(by: %d).assumingMemoryBound(to: %s.self)' % (o, typ))
    out.append('    }')
out.append('}')
out.append('')
out.append('let tables = Tables()')
open(out_path, 'w').write('\n'.join(out) + '\n\n' + '\n\n'.join(parts) + '\n')
print('ok', sum(len(p) for p in parts))
