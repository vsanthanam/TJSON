#!/usr/bin/env python3
"""Writes Benchmarks/Sources/CYYJSONControl/replica_loops.c: the sixteen-byte skip loop of the
string readers in hand-written encodings that differ only in the register that holds the
string pointer (rbp or rbx) and in the length of one element (14 or 16 bytes).

usage: replica.py > Benchmarks/Sources/CYYJSONControl/replica_loops.c
"""

VARIANTS = [("rbp14", "rbp", 0), ("rbp16", "rbp", 1), ("rbx14", "rbx", 0), ("rbx16", "rbx", 1)]


def function(name, base, rex):
    fn = f"tjson_replica_{name}"
    modrm = "0x55" if base == "rbp" else "0x53"
    out = [f".globl {fn}", ".p2align 6", f"{fn}:", f"push %{base}"]
    out += ["#ifdef _WIN32", f"mov %rcx, %{base}", "mov %rdx, %rcx", "#else", f"mov %rdi, %{base}", "mov %rsi, %rcx", "#endif"]
    out += [".p2align 6", f"{fn}_top:"]
    prefix = "0x40, " if rex else ""
    for k in range(16):
        out.append(f".byte {prefix}0x0f, 0xb6, {modrm}, {k}")
        out.append(f".byte {prefix}0xf6, 0x04, 0x0a, 0x01")
        out.append(f"je {fn}_x{k}")
    out += [f"add $16, %{base}", f"jmp {fn}_top"]
    for k in range(1, 16):
        out.append(f"{fn}_x{k}:")
        out.append(f"add ${k}, %{base}")
        if k != 15:
            out.append(f"jmp {fn}_x0")
    out += [f"{fn}_x0:", f"mov %{base}, %rax", f"pop %{base}", "ret"]
    return out


print("#include <stddef.h>")
print("#include <stdint.h>")
print("#include <stdlib.h>")
print()
print("#if defined(TJSON_BENCH_REPLICA) && defined(__x86_64__)")
print()
print("typedef uint8_t *(*replica_skip)(uint8_t *, const uint8_t *);")
for name, _, _ in VARIANTS:
    print(f"uint8_t *tjson_replica_{name}(uint8_t *, const uint8_t *);")
print()
print("__asm__(")
print('    ".text\\n"')
for name, base, rex in VARIANTS:
    for text in function(name, base, rex):
        if text.startswith("#"):
            print(text)
        else:
            print(f'    "{text}\\n"')
print(");")
print()
print("static uint8_t replica_table[256];")
print(f"static const replica_skip replica_skips[{len(VARIANTS)}] = {{{', '.join('tjson_replica_' + v[0] for v in VARIANTS)}}};")
print("""
size_t tjson_replica_parse(int variant, uint8_t *p, uint64_t *vals) {
    replica_skip skip = replica_skips[variant];
    size_t n = 0;
    if (!replica_table['a']) {
        for (int i = 0x20; i < 0x80; i++) replica_table[i] = i != '"' && i != '\\\\';
    }
    p++;
    for (;;) {
        if (*p != '"') abort();
        p++;
        uint8_t *q = skip(p, replica_table);
        if (*q != '"') abort();
        *q = 0;
        vals[2 * n] = ((uint64_t)(q - p) << 8) | 5;
        vals[2 * n + 1] = (uint64_t)(uintptr_t)p;
        n++;
        p = q + 1;
        if (*p != ',') break;
        p++;
    }
    return n;
}

#endif""")
