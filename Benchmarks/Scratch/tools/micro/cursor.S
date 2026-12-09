# The chain through a pool cursor that `build object add` runs, by itself: each pass loads the
# cursor, adds, stores it, writes two words where it pointed, and does that twice. The variants
# differ only in how the two loads and the two stores address the cursor (the document is in
# rdi, the cursor at 0x50, the pool's end at 0x58; r12 holds the cursor's address). FILL adds
# four times that many independent instructions to a pass, so that the pass is bound by how many
# instructions the processor takes in and not by the chain, and OFFSET starts the loop that many
# bytes after a 64-byte boundary.
    .intel_syntax noprefix
    .text
.macro CHAIN name, l1, s1, l2, s2, recompute, fill, offset=0
    .globl \name
    .type \name, @function
    .p2align 6
\name:
    push rbx
    push r12
    push r14
    push r15
    lea r12, [rdi + 0x50]
    mov rcx, rsi
    mov r9d, 5
    xor r14d, r14d
    .p2align 6
    .if \offset
    .skip \offset, 0x90
    .endif
1:
    mov r15, qword ptr \l1
    cmp qword ptr [rdi + 0x58], r15
    je 2f
    lea rax, [r15 + 0x18]
    .if \recompute
    lea r11, [rdi + 0x50]
    .endif
    mov qword ptr \s1, rax
    test r15, r15
    je 2f
    mov qword ptr [r15], r9
    mov qword ptr [r15 + 8], r14
    mov rdx, qword ptr \l2
    cmp qword ptr [rdi + 0x58], rdx
    je 2f
    lea rax, [rdx + 0x18]
    mov qword ptr \s2, rax
    test rdx, rdx
    je 2f
    mov qword ptr [rdx], 4
    mov qword ptr [rdx + 8], r14
    .rept \fill
    mov r8d, 1
    mov r10d, 2
    mov esi, 3
    mov ebx, 4
    .endr
    inc r14
    dec rcx
    jne 1b
2:
    pop r15
    pop r14
    pop r12
    pop rbx
    ret
    .size \name, .-\name
.endm

CHAIN chain_yy_0, [rdi+0x50], [r12], [rdi+0x50], [r12], 0, 0
CHAIN chain_f5_0, [rdi+0x50], [rdi+0x50], [rdi+0x50], [rdi+0x50], 0, 0
CHAIN chain_dc_0, [rdi+0x50], [r12], [r12], [r12], 0, 0
CHAIN chain_ed_0, [rdi+0x50], [r11], [rdi+0x50], [r11], 1, 0
CHAIN chain_pp_0, [r12], [r12], [r12], [r12], 0, 0
CHAIN chain_yy_8, [rdi+0x50], [r12], [rdi+0x50], [r12], 0, 8
CHAIN chain_f5_8, [rdi+0x50], [rdi+0x50], [rdi+0x50], [rdi+0x50], 0, 8
CHAIN chain_dc_8, [rdi+0x50], [r12], [r12], [r12], 0, 8
CHAIN chain_ed_8, [rdi+0x50], [r11], [rdi+0x50], [r11], 1, 8
CHAIN chain_pp_8, [r12], [r12], [r12], [r12], 0, 8
CHAIN chain_yy_8_24, [rdi+0x50], [r12], [rdi+0x50], [r12], 0, 8, 24
CHAIN chain_f5_8_24, [rdi+0x50], [rdi+0x50], [rdi+0x50], [rdi+0x50], 0, 8, 24
CHAIN chain_dc_8_24, [rdi+0x50], [r12], [r12], [r12], 0, 8, 24
CHAIN chain_yy_8_40, [rdi+0x50], [r12], [rdi+0x50], [r12], 0, 8, 40
CHAIN chain_f5_8_40, [rdi+0x50], [rdi+0x50], [rdi+0x50], [rdi+0x50], 0, 8, 40
CHAIN chain_dc_8_40, [rdi+0x50], [r12], [r12], [r12], 0, 8, 40
    .section .note.GNU-stack, "", @progbits
