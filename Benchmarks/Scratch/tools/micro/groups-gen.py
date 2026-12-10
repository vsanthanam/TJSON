#!/usr/bin/env python3
# usage: groups-gen.py > groups.S
# Writes the loops of groups.S: one, two, three or four chains of register additions (c, e and E, a and A,
# b: eight additions a chain in a pass, ten for E and A, six for b), padded with three-byte no-ops to a
# pass of 30 to 48 instructions, with 0 to 15 of the no-ops before the additions and the rest after them.
chains = [('c', ['rax'], 8), ('e', ['rax', 'rbx'], 8), ('E', ['rax', 'rbx'], 10), ('a', ['rax', 'rbx', 'rcx'], 8), ('A', ['rax', 'rbx', 'rcx'], 10), ('b', ['rax', 'rbx', 'rcx', 'rdx'], 6)]
lengths = [30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 42, 45, 48]
nop = '    .byte 0x0f, 0x1f, 0x00'
out = ['# Written by groups-gen.py. What does an instruction\'s place in the group it enters the out-of-order',
       '# engine with do to it? Each loop is chains of additions, every one able to run on any arithmetic',
       '# port, and no-ops that make its pass a chosen number of instructions; the subtraction and the jump',
       '# that close a pass count as one. Moving a no-op from behind the additions to before them moves every',
       '# addition one place on. Where the length of a pass is a multiple of the group, each addition keeps',
       '# its place in a group from pass to pass; where it is not, the places rotate. r8 is 1; rdi is the',
       '# number of passes. clock_chain is four multiplications a pass, twelve cycles of the clock.',
       '    .intel_syntax noprefix', '    .text']
for name, registers, each in chains:
    additions = ['    add %s, r8' % register for _ in range(each) for register in registers]
    for length in lengths:
        nops = length - len(additions) - 1
        if nops < 1: continue
        for lead in range(min(nops, 15) + 1):
            symbol = 'g_%s_%d_%d' % (name, length, lead)
            out += ['    .globl ' + symbol, '    .type %s, @function' % symbol, '    .p2align 6', symbol + ':',
                    '    push rbx', '    xor eax, eax', '    xor ebx, ebx', '    xor ecx, ecx', '    xor edx, edx', '    mov r8d, 1',
                    '    jmp 1f', '    .p2align 6', '1:']
            out += [nop] * lead + additions + [nop] * (nops - lead)
            out += ['    sub rdi, 1', '    jnz 1b', '    add rax, rbx', '    add rax, rcx', '    add rax, rdx', '    pop rbx', '    ret',
                    '    .size %s, .-%s' % (symbol, symbol),
                    '    .pushsection loops, "aw"', '    .quad 2f', '    .quad ' + symbol, '    .quad %d' % length, '    .quad %d' % lead,
                    '    .quad %d' % (each * len(registers)), '    .popsection',
                    '    .pushsection .rodata', '2:  .asciz "%s"' % name, '    .popsection']
out += ['    .globl clock_chain', '    .type clock_chain, @function', '    .p2align 6', 'clock_chain:', '    mov eax, 3', '1:',
        '    imul rax, rax', '    imul rax, rax', '    imul rax, rax', '    imul rax, rax', '    dec rdi', '    jne 1b', '    ret',
        '    .size clock_chain, .-clock_chain', '    .section .note.GNU-stack, "", @progbits']
print('\n'.join(out))
