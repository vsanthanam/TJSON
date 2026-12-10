# Both loops of `build object add 200k strn/uint`, byte for byte as the plain hand build of
# c4a36a5 has them (objadd-gen.py made the two macros from its tjson-bench), each started OFFSET
# bytes after a 64-byte boundary, where that build starts both at 0. INSERT puts four bytes where
# yyjson's loop reloads a flag from the stack and TJSON's has nothing: 1 one four-byte no-op,
# 2 four one-byte no-ops, 3 yyjson's load, 4 two two-byte no-ops, 5 one eight-byte no-op. For
# yyjson's loop the four bytes go before its load. THIN 1 puts one no-op of the same length in
# place of each compare and jump of the five checks that follow the second value (the jumps are
# never taken), and THIN 2 does that to every jump of the pass that is never taken, so the bytes
# stay where they were and the pass has fewer jumps. A function is named for its loop, INSERT,
# THIN and OFFSET. objadd.c times every function listed in the section `loops`. clock_chain is
# four multiplications a pass, each waiting for the one before: twelve cycles of the processor's
# clock, by which objadd.c turns its times into cycles.
    .intel_syntax noprefix
    .text
.macro TJ name, offset, insert, thin
    .globl \name
    .type \name, @function
    .p2align 4
\name:
    push rbp
    mov rbp, rsp
    push r15
    push r14
    push r13
    push r12
    push rbx
    sub rsp, 0x38
    mov rax, rdi
    mov r8, rsi
    lea r12, [rax + 0x50]
    mov r13, qword ptr [rax + 0x50]
    lea rcx, [r13 + 0x18]
    mov qword ptr [r12], rcx
    mov qword ptr [r13], 7
    mov r10, qword ptr [rax + 0x60]
    mov r11d, 8
    mov r9d, 0x705
    xor r14d, r14d
    xor r15d, r15d
    mov edi, 1
    mov byte ptr [rbp - 0x29], 1
    jmp .L\name\()_2aaf3
    .p2align 6
    .if \offset
    .skip \offset, 0x90
    .endif
.L\name\()_2aac0:
    .byte 0x48,0x89,0xd7  # mov    rdi,rdx
    .byte 0x48,0x81,0xe7,0x00,0xff,0xff,0xff  # and    rdi,0xffffffffffffff00
    .byte 0x48,0x89,0x71,0x10  # mov    QWORD PTR [rcx+0x10],rsi
    .byte 0x49,0x89,0x4f,0x10  # mov    QWORD PTR [r15+0x10],rcx
    .byte 0x4d,0x89,0x7d,0x08  # mov    QWORD PTR [r13+0x8],r15
    .byte 0x0f,0xb6,0xca  # movzx  ecx,dl
    .byte 0x48,0x01,0xf9  # add    rcx,rdi
    .byte 0x48,0x81,0xc1,0x00,0x01,0x00,0x00  # add    rcx,0x100
    .byte 0x49,0x89,0x4d,0x00  # mov    QWORD PTR [r13+0x0],rcx
    .if \insert == 1
    .byte 0x0f,0x1f,0x40,0x00
    .elseif \insert == 2
    .byte 0x90,0x90,0x90,0x90
    .elseif \insert == 3
    .byte 0x0f,0xb6,0x7d,0xd7
    .elseif \insert == 4
    .byte 0x66,0x90,0x66,0x90
    .elseif \insert == 5
    .byte 0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .endif
.L\name\()_2aae7:
    .byte 0x49,0xff,0xc6  # inc    r14
    .byte 0x4d,0x39,0xf0  # cmp    r8,r14
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
.L\name\()_2aaf3:
    .byte 0x4c,0x89,0xf3  # mov    rbx,r14
    .byte 0x49,0x0f,0xaf,0xdb  # imul   rbx,r11
    .if \thin >= 2
    .byte 0x66,0x0f,0x1f,0x44,0x00,0x00
    .else
    .byte 0x0f,0x80
    .long .L\name\()_exit - . - 4  # jo
    .endif
    .if \thin >= 2
    .byte 0x66,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x48,0x85,0xc0  # test   rax,rax
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .endif
    .byte 0x4c,0x8b,0x78,0x50  # mov    r15,QWORD PTR [rax+0x50]
    .if \thin >= 2
    .byte 0x66,0x2e,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x4c,0x39,0x78,0x58  # cmp    QWORD PTR [rax+0x58],r15
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .endif
    .byte 0x49,0x8d,0x4f,0x18  # lea    rcx,[r15+0x18]
    .byte 0x49,0x89,0x0c,0x24  # mov    QWORD PTR [r12],rcx
    .if \thin >= 2
    .byte 0x66,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x4d,0x85,0xff  # test   r15,r15
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .endif
    .byte 0x4c,0x01,0xd3  # add    rbx,r10
    .byte 0x4d,0x89,0x0f  # mov    QWORD PTR [r15],r9
    .byte 0x49,0x89,0x5f,0x08  # mov    QWORD PTR [r15+0x8],rbx
    .byte 0x49,0x8b,0x0c,0x24  # mov    rcx,QWORD PTR [r12]
    .if \thin >= 2
    .byte 0x66,0x2e,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x48,0x39,0x48,0x58  # cmp    QWORD PTR [rax+0x58],rcx
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .endif
    .byte 0x48,0x8d,0x51,0x18  # lea    rdx,[rcx+0x18]
    .byte 0x49,0x89,0x14,0x24  # mov    QWORD PTR [r12],rdx
    .if \thin >= 2
    .byte 0x66,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x48,0x85,0xc9  # test   rcx,rcx
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .endif
    .byte 0x48,0xc7,0x01,0x04,0x00,0x00,0x00  # mov    QWORD PTR [rcx],0x4
    .byte 0x4c,0x89,0x71,0x08  # mov    QWORD PTR [rcx+0x8],r14
    .if \thin >= 1
    .byte 0x0f,0x1f,0x44,0x00,0x00
    .else
    .byte 0x4d,0x85,0xed  # test   r13,r13
    .byte 0x74
    .byte .L\name\()_2aae7 - . - 1  # je
    .endif
    .if \thin >= 1
    .byte 0x0f,0x1f,0x44,0x00,0x00
    .else
    .byte 0x4d,0x85,0xff  # test   r15,r15
    .byte 0x74
    .byte .L\name\()_2aae7 - . - 1  # je
    .endif
    .byte 0x49,0x8b,0x55,0x00  # mov    rdx,QWORD PTR [r13+0x0]
    .byte 0x89,0xd6  # mov    esi,edx
    .byte 0x83,0xe6,0x07  # and    esi,0x7
    .if \thin >= 1
    .byte 0x66,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x83,0xfe,0x07  # cmp    esi,0x7
    .byte 0x0f,0x85
    .long .L\name\()_2aae7 - . - 4  # jne
    .endif
    .if \thin >= 1
    .byte 0x66,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x48,0x85,0xc9  # test   rcx,rcx
    .byte 0x0f,0x84
    .long .L\name\()_2aae7 - . - 4  # je
    .endif
    .byte 0x49,0x8b,0x37  # mov    rsi,QWORD PTR [r15]
    .byte 0x83,0xe6,0x07  # and    esi,0x7
    .if \thin >= 1
    .byte 0x66,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x83,0xfe,0x05  # cmp    esi,0x5
    .byte 0x0f,0x85
    .long .L\name\()_2aae7 - . - 4  # jne
    .endif
    .byte 0x4c,0x89,0xfe  # mov    rsi,r15
    .byte 0x48,0x81,0xfa,0x00,0x01,0x00,0x00  # cmp    rdx,0x100
    .byte 0x0f,0x82
    .long .L\name\()_2aac0 - . - 4  # jb
    .byte 0x49,0x8b,0x75,0x08  # mov    rsi,QWORD PTR [r13+0x8]
    .byte 0x48,0x8b,0x7e,0x10  # mov    rdi,QWORD PTR [rsi+0x10]
    .byte 0x48,0x8b,0x77,0x10  # mov    rsi,QWORD PTR [rdi+0x10]
    .byte 0x4c,0x89,0x7f,0x10  # mov    QWORD PTR [rdi+0x10],r15
    .byte 0xe9
    .long .L\name\()_2aac0 - . - 4  # jmp
.L\name\()_exit:
    add rsp, 0x38
    pop rbx
    pop r12
    pop r13
    pop r14
    pop r15
    pop rbp
    ret
    .size \name, .-\name
    .pushsection .rodata
.L\name\()_text:
    .asciz "\name"
    .popsection
    .pushsection loops, "aw"
    .quad .L\name\()_text
    .quad \name
    .popsection
.endm

.macro YY name, offset, insert, thin
    .globl \name
    .type \name, @function
    .p2align 4
\name:
    push rbp
    mov rbp, rsp
    push r15
    push r14
    push r13
    push r12
    push rbx
    sub rsp, 0x38
    mov rax, rdi
    mov r8, rsi
    lea r12, [rax + 0x50]
    mov r13, qword ptr [rax + 0x50]
    lea rcx, [r13 + 0x18]
    mov qword ptr [r12], rcx
    mov qword ptr [r13], 7
    mov r10, qword ptr [rax + 0x60]
    mov r11d, 8
    mov r9d, 0x705
    xor r14d, r14d
    xor r15d, r15d
    mov edi, 1
    mov byte ptr [rbp - 0x29], 1
    jmp .L\name\()_2a7f7
    .p2align 6
    .if \offset
    .skip \offset, 0x90
    .endif
.L\name\()_2a7c0:
    .byte 0x48,0x89,0xd7  # mov    rdi,rdx
    .byte 0x48,0x81,0xe7,0x00,0xff,0xff,0xff  # and    rdi,0xffffffffffffff00
    .byte 0x48,0x89,0x71,0x10  # mov    QWORD PTR [rcx+0x10],rsi
    .byte 0x49,0x89,0x4e,0x10  # mov    QWORD PTR [r14+0x10],rcx
    .byte 0x4d,0x89,0x75,0x08  # mov    QWORD PTR [r13+0x8],r14
    .byte 0x0f,0xb6,0xca  # movzx  ecx,dl
    .byte 0x48,0x01,0xf9  # add    rcx,rdi
    .byte 0x48,0x81,0xc1,0x00,0x01,0x00,0x00  # add    rcx,0x100
    .byte 0x49,0x89,0x4d,0x00  # mov    QWORD PTR [r13+0x0],rcx
    .if \insert == 1
    .byte 0x0f,0x1f,0x40,0x00
    .elseif \insert == 2
    .byte 0x90,0x90,0x90,0x90
    .elseif \insert == 3
    .byte 0x0f,0xb6,0x7d,0xd7
    .elseif \insert == 4
    .byte 0x66,0x90,0x66,0x90
    .elseif \insert == 5
    .byte 0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .endif
    .byte 0x0f,0xb6,0x7d,0xd7  # movzx  edi,BYTE PTR [rbp-0x29]
.L\name\()_2a7eb:
    .byte 0x49,0xff,0xc7  # inc    r15
    .byte 0x4d,0x39,0xf8  # cmp    r8,r15
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
.L\name\()_2a7f7:
    .byte 0x4c,0x89,0xfb  # mov    rbx,r15
    .byte 0x49,0x0f,0xaf,0xdb  # imul   rbx,r11
    .if \thin >= 2
    .byte 0x66,0x0f,0x1f,0x44,0x00,0x00
    .else
    .byte 0x0f,0x80
    .long .L\name\()_exit - . - 4  # jo
    .endif
    .if \thin >= 2
    .byte 0x66,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x40,0x84,0xff  # test   dil,dil
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .endif
    .byte 0x4c,0x8b,0x70,0x50  # mov    r14,QWORD PTR [rax+0x50]
    .if \thin >= 2
    .byte 0x66,0x2e,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x4c,0x39,0x70,0x58  # cmp    QWORD PTR [rax+0x58],r14
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .endif
    .byte 0x49,0x8d,0x4e,0x18  # lea    rcx,[r14+0x18]
    .byte 0x49,0x89,0x0c,0x24  # mov    QWORD PTR [r12],rcx
    .if \thin >= 2
    .byte 0x66,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x4d,0x85,0xf6  # test   r14,r14
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .endif
    .byte 0x4c,0x01,0xd3  # add    rbx,r10
    .byte 0x4d,0x89,0x0e  # mov    QWORD PTR [r14],r9
    .byte 0x49,0x89,0x5e,0x08  # mov    QWORD PTR [r14+0x8],rbx
    .byte 0x48,0x8b,0x48,0x50  # mov    rcx,QWORD PTR [rax+0x50]
    .if \thin >= 2
    .byte 0x66,0x2e,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x48,0x39,0x48,0x58  # cmp    QWORD PTR [rax+0x58],rcx
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .endif
    .byte 0x48,0x8d,0x51,0x18  # lea    rdx,[rcx+0x18]
    .byte 0x49,0x89,0x14,0x24  # mov    QWORD PTR [r12],rdx
    .if \thin >= 2
    .byte 0x66,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x48,0x85,0xc9  # test   rcx,rcx
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .endif
    .byte 0x48,0xc7,0x01,0x04,0x00,0x00,0x00  # mov    QWORD PTR [rcx],0x4
    .byte 0x4c,0x89,0x79,0x08  # mov    QWORD PTR [rcx+0x8],r15
    .if \thin >= 1
    .byte 0x0f,0x1f,0x44,0x00,0x00
    .else
    .byte 0x4d,0x85,0xed  # test   r13,r13
    .byte 0x74
    .byte .L\name\()_2a7eb - . - 1  # je
    .endif
    .if \thin >= 1
    .byte 0x0f,0x1f,0x44,0x00,0x00
    .else
    .byte 0x4d,0x85,0xf6  # test   r14,r14
    .byte 0x74
    .byte .L\name\()_2a7eb - . - 1  # je
    .endif
    .byte 0x49,0x8b,0x55,0x00  # mov    rdx,QWORD PTR [r13+0x0]
    .byte 0x89,0xd6  # mov    esi,edx
    .byte 0x83,0xe6,0x07  # and    esi,0x7
    .if \thin >= 1
    .byte 0x66,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x83,0xfe,0x07  # cmp    esi,0x7
    .byte 0x0f,0x85
    .long .L\name\()_2a7eb - . - 4  # jne
    .endif
    .if \thin >= 1
    .byte 0x66,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x48,0x85,0xc9  # test   rcx,rcx
    .byte 0x0f,0x84
    .long .L\name\()_2a7eb - . - 4  # je
    .endif
    .byte 0x49,0x8b,0x36  # mov    rsi,QWORD PTR [r14]
    .byte 0x83,0xe6,0x07  # and    esi,0x7
    .if \thin >= 1
    .byte 0x66,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00
    .else
    .byte 0x83,0xfe,0x05  # cmp    esi,0x5
    .byte 0x0f,0x85
    .long .L\name\()_2a7eb - . - 4  # jne
    .endif
    .byte 0x4c,0x89,0xf6  # mov    rsi,r14
    .byte 0x48,0x81,0xfa,0x00,0x01,0x00,0x00  # cmp    rdx,0x100
    .byte 0x0f,0x82
    .long .L\name\()_2a7c0 - . - 4  # jb
    .byte 0x49,0x8b,0x75,0x08  # mov    rsi,QWORD PTR [r13+0x8]
    .byte 0x48,0x8b,0x7e,0x10  # mov    rdi,QWORD PTR [rsi+0x10]
    .byte 0x48,0x8b,0x77,0x10  # mov    rsi,QWORD PTR [rdi+0x10]
    .byte 0x4c,0x89,0x77,0x10  # mov    QWORD PTR [rdi+0x10],r14
    .byte 0xe9
    .long .L\name\()_2a7c0 - . - 4  # jmp
.L\name\()_exit:
    add rsp, 0x38
    pop rbx
    pop r12
    pop r13
    pop r14
    pop r15
    pop rbp
    ret
    .size \name, .-\name
    .pushsection .rodata
.L\name\()_text:
    .asciz "\name"
    .popsection
    .pushsection loops, "aw"
    .quad .L\name\()_text
    .quad \name
    .popsection
.endm

TJ tj_00_00, 0, 0, 0
TJ tj_10_00, 0, 1, 0
TJ tj_20_00, 0, 2, 0
TJ tj_30_00, 0, 3, 0
TJ tj_01_00, 0, 0, 1
TJ tj_02_00, 0, 0, 2
YY yy_00_00, 0, 0, 0
YY yy_01_00, 0, 0, 1
YY yy_02_00, 0, 0, 2
TJ tj_00_01, 1, 0, 0
TJ tj_10_01, 1, 1, 0
TJ tj_20_01, 1, 2, 0
TJ tj_30_01, 1, 3, 0
TJ tj_01_01, 1, 0, 1
TJ tj_02_01, 1, 0, 2
YY yy_00_01, 1, 0, 0
YY yy_01_01, 1, 0, 1
YY yy_02_01, 1, 0, 2
TJ tj_00_02, 2, 0, 0
TJ tj_10_02, 2, 1, 0
TJ tj_20_02, 2, 2, 0
TJ tj_30_02, 2, 3, 0
TJ tj_01_02, 2, 0, 1
TJ tj_02_02, 2, 0, 2
YY yy_00_02, 2, 0, 0
YY yy_01_02, 2, 0, 1
YY yy_02_02, 2, 0, 2
TJ tj_00_03, 3, 0, 0
TJ tj_10_03, 3, 1, 0
TJ tj_20_03, 3, 2, 0
TJ tj_30_03, 3, 3, 0
TJ tj_01_03, 3, 0, 1
TJ tj_02_03, 3, 0, 2
YY yy_00_03, 3, 0, 0
YY yy_01_03, 3, 0, 1
YY yy_02_03, 3, 0, 2
TJ tj_00_04, 4, 0, 0
TJ tj_10_04, 4, 1, 0
TJ tj_20_04, 4, 2, 0
TJ tj_30_04, 4, 3, 0
TJ tj_01_04, 4, 0, 1
TJ tj_02_04, 4, 0, 2
YY yy_00_04, 4, 0, 0
YY yy_01_04, 4, 0, 1
YY yy_02_04, 4, 0, 2
TJ tj_00_05, 5, 0, 0
TJ tj_10_05, 5, 1, 0
TJ tj_20_05, 5, 2, 0
TJ tj_30_05, 5, 3, 0
TJ tj_01_05, 5, 0, 1
TJ tj_02_05, 5, 0, 2
YY yy_00_05, 5, 0, 0
YY yy_01_05, 5, 0, 1
YY yy_02_05, 5, 0, 2
TJ tj_00_06, 6, 0, 0
TJ tj_10_06, 6, 1, 0
TJ tj_20_06, 6, 2, 0
TJ tj_30_06, 6, 3, 0
TJ tj_01_06, 6, 0, 1
TJ tj_02_06, 6, 0, 2
YY yy_00_06, 6, 0, 0
YY yy_01_06, 6, 0, 1
YY yy_02_06, 6, 0, 2
TJ tj_00_07, 7, 0, 0
TJ tj_10_07, 7, 1, 0
TJ tj_20_07, 7, 2, 0
TJ tj_30_07, 7, 3, 0
TJ tj_01_07, 7, 0, 1
TJ tj_02_07, 7, 0, 2
YY yy_00_07, 7, 0, 0
YY yy_01_07, 7, 0, 1
YY yy_02_07, 7, 0, 2
TJ tj_00_08, 8, 0, 0
TJ tj_10_08, 8, 1, 0
TJ tj_20_08, 8, 2, 0
TJ tj_30_08, 8, 3, 0
TJ tj_01_08, 8, 0, 1
TJ tj_02_08, 8, 0, 2
YY yy_00_08, 8, 0, 0
YY yy_01_08, 8, 0, 1
YY yy_02_08, 8, 0, 2
TJ tj_00_09, 9, 0, 0
TJ tj_10_09, 9, 1, 0
TJ tj_20_09, 9, 2, 0
TJ tj_30_09, 9, 3, 0
TJ tj_01_09, 9, 0, 1
TJ tj_02_09, 9, 0, 2
YY yy_00_09, 9, 0, 0
YY yy_01_09, 9, 0, 1
YY yy_02_09, 9, 0, 2
TJ tj_00_10, 10, 0, 0
TJ tj_10_10, 10, 1, 0
TJ tj_20_10, 10, 2, 0
TJ tj_30_10, 10, 3, 0
TJ tj_01_10, 10, 0, 1
TJ tj_02_10, 10, 0, 2
YY yy_00_10, 10, 0, 0
YY yy_01_10, 10, 0, 1
YY yy_02_10, 10, 0, 2
TJ tj_00_11, 11, 0, 0
TJ tj_10_11, 11, 1, 0
TJ tj_20_11, 11, 2, 0
TJ tj_30_11, 11, 3, 0
TJ tj_01_11, 11, 0, 1
TJ tj_02_11, 11, 0, 2
YY yy_00_11, 11, 0, 0
YY yy_01_11, 11, 0, 1
YY yy_02_11, 11, 0, 2
TJ tj_00_12, 12, 0, 0
TJ tj_10_12, 12, 1, 0
TJ tj_20_12, 12, 2, 0
TJ tj_30_12, 12, 3, 0
TJ tj_01_12, 12, 0, 1
TJ tj_02_12, 12, 0, 2
YY yy_00_12, 12, 0, 0
YY yy_01_12, 12, 0, 1
YY yy_02_12, 12, 0, 2
TJ tj_00_13, 13, 0, 0
TJ tj_10_13, 13, 1, 0
TJ tj_20_13, 13, 2, 0
TJ tj_30_13, 13, 3, 0
TJ tj_01_13, 13, 0, 1
TJ tj_02_13, 13, 0, 2
YY yy_00_13, 13, 0, 0
YY yy_01_13, 13, 0, 1
YY yy_02_13, 13, 0, 2
TJ tj_00_14, 14, 0, 0
TJ tj_10_14, 14, 1, 0
TJ tj_20_14, 14, 2, 0
TJ tj_30_14, 14, 3, 0
TJ tj_01_14, 14, 0, 1
TJ tj_02_14, 14, 0, 2
YY yy_00_14, 14, 0, 0
YY yy_01_14, 14, 0, 1
YY yy_02_14, 14, 0, 2
TJ tj_00_15, 15, 0, 0
TJ tj_10_15, 15, 1, 0
TJ tj_20_15, 15, 2, 0
TJ tj_30_15, 15, 3, 0
TJ tj_01_15, 15, 0, 1
TJ tj_02_15, 15, 0, 2
YY yy_00_15, 15, 0, 0
YY yy_01_15, 15, 0, 1
YY yy_02_15, 15, 0, 2
TJ tj_00_16, 16, 0, 0
TJ tj_10_16, 16, 1, 0
TJ tj_20_16, 16, 2, 0
TJ tj_30_16, 16, 3, 0
TJ tj_01_16, 16, 0, 1
TJ tj_02_16, 16, 0, 2
YY yy_00_16, 16, 0, 0
YY yy_01_16, 16, 0, 1
YY yy_02_16, 16, 0, 2
TJ tj_00_17, 17, 0, 0
TJ tj_10_17, 17, 1, 0
TJ tj_20_17, 17, 2, 0
TJ tj_30_17, 17, 3, 0
TJ tj_01_17, 17, 0, 1
TJ tj_02_17, 17, 0, 2
YY yy_00_17, 17, 0, 0
YY yy_01_17, 17, 0, 1
YY yy_02_17, 17, 0, 2
TJ tj_00_18, 18, 0, 0
TJ tj_10_18, 18, 1, 0
TJ tj_20_18, 18, 2, 0
TJ tj_30_18, 18, 3, 0
TJ tj_01_18, 18, 0, 1
TJ tj_02_18, 18, 0, 2
YY yy_00_18, 18, 0, 0
YY yy_01_18, 18, 0, 1
YY yy_02_18, 18, 0, 2
TJ tj_00_19, 19, 0, 0
TJ tj_10_19, 19, 1, 0
TJ tj_20_19, 19, 2, 0
TJ tj_30_19, 19, 3, 0
TJ tj_01_19, 19, 0, 1
TJ tj_02_19, 19, 0, 2
YY yy_00_19, 19, 0, 0
YY yy_01_19, 19, 0, 1
YY yy_02_19, 19, 0, 2
TJ tj_00_20, 20, 0, 0
TJ tj_10_20, 20, 1, 0
TJ tj_20_20, 20, 2, 0
TJ tj_30_20, 20, 3, 0
TJ tj_01_20, 20, 0, 1
TJ tj_02_20, 20, 0, 2
YY yy_00_20, 20, 0, 0
YY yy_01_20, 20, 0, 1
YY yy_02_20, 20, 0, 2
TJ tj_00_21, 21, 0, 0
TJ tj_10_21, 21, 1, 0
TJ tj_20_21, 21, 2, 0
TJ tj_30_21, 21, 3, 0
TJ tj_01_21, 21, 0, 1
TJ tj_02_21, 21, 0, 2
YY yy_00_21, 21, 0, 0
YY yy_01_21, 21, 0, 1
YY yy_02_21, 21, 0, 2
TJ tj_00_22, 22, 0, 0
TJ tj_10_22, 22, 1, 0
TJ tj_20_22, 22, 2, 0
TJ tj_30_22, 22, 3, 0
TJ tj_01_22, 22, 0, 1
TJ tj_02_22, 22, 0, 2
YY yy_00_22, 22, 0, 0
YY yy_01_22, 22, 0, 1
YY yy_02_22, 22, 0, 2
TJ tj_00_23, 23, 0, 0
TJ tj_10_23, 23, 1, 0
TJ tj_20_23, 23, 2, 0
TJ tj_30_23, 23, 3, 0
TJ tj_01_23, 23, 0, 1
TJ tj_02_23, 23, 0, 2
YY yy_00_23, 23, 0, 0
YY yy_01_23, 23, 0, 1
YY yy_02_23, 23, 0, 2
TJ tj_00_24, 24, 0, 0
TJ tj_10_24, 24, 1, 0
TJ tj_20_24, 24, 2, 0
TJ tj_30_24, 24, 3, 0
TJ tj_01_24, 24, 0, 1
TJ tj_02_24, 24, 0, 2
YY yy_00_24, 24, 0, 0
YY yy_01_24, 24, 0, 1
YY yy_02_24, 24, 0, 2
TJ tj_00_25, 25, 0, 0
TJ tj_10_25, 25, 1, 0
TJ tj_20_25, 25, 2, 0
TJ tj_30_25, 25, 3, 0
TJ tj_01_25, 25, 0, 1
TJ tj_02_25, 25, 0, 2
YY yy_00_25, 25, 0, 0
YY yy_01_25, 25, 0, 1
YY yy_02_25, 25, 0, 2
TJ tj_00_26, 26, 0, 0
TJ tj_10_26, 26, 1, 0
TJ tj_20_26, 26, 2, 0
TJ tj_30_26, 26, 3, 0
TJ tj_01_26, 26, 0, 1
TJ tj_02_26, 26, 0, 2
YY yy_00_26, 26, 0, 0
YY yy_01_26, 26, 0, 1
YY yy_02_26, 26, 0, 2
TJ tj_00_27, 27, 0, 0
TJ tj_10_27, 27, 1, 0
TJ tj_20_27, 27, 2, 0
TJ tj_30_27, 27, 3, 0
TJ tj_01_27, 27, 0, 1
TJ tj_02_27, 27, 0, 2
YY yy_00_27, 27, 0, 0
YY yy_01_27, 27, 0, 1
YY yy_02_27, 27, 0, 2
TJ tj_00_28, 28, 0, 0
TJ tj_10_28, 28, 1, 0
TJ tj_20_28, 28, 2, 0
TJ tj_30_28, 28, 3, 0
TJ tj_01_28, 28, 0, 1
TJ tj_02_28, 28, 0, 2
YY yy_00_28, 28, 0, 0
YY yy_01_28, 28, 0, 1
YY yy_02_28, 28, 0, 2
TJ tj_00_29, 29, 0, 0
TJ tj_10_29, 29, 1, 0
TJ tj_20_29, 29, 2, 0
TJ tj_30_29, 29, 3, 0
TJ tj_01_29, 29, 0, 1
TJ tj_02_29, 29, 0, 2
YY yy_00_29, 29, 0, 0
YY yy_01_29, 29, 0, 1
YY yy_02_29, 29, 0, 2
TJ tj_00_30, 30, 0, 0
TJ tj_10_30, 30, 1, 0
TJ tj_20_30, 30, 2, 0
TJ tj_30_30, 30, 3, 0
TJ tj_01_30, 30, 0, 1
TJ tj_02_30, 30, 0, 2
YY yy_00_30, 30, 0, 0
YY yy_01_30, 30, 0, 1
YY yy_02_30, 30, 0, 2
TJ tj_00_31, 31, 0, 0
TJ tj_10_31, 31, 1, 0
TJ tj_20_31, 31, 2, 0
TJ tj_30_31, 31, 3, 0
TJ tj_01_31, 31, 0, 1
TJ tj_02_31, 31, 0, 2
YY yy_00_31, 31, 0, 0
YY yy_01_31, 31, 0, 1
YY yy_02_31, 31, 0, 2
TJ tj_00_32, 32, 0, 0
TJ tj_10_32, 32, 1, 0
TJ tj_20_32, 32, 2, 0
TJ tj_30_32, 32, 3, 0
TJ tj_01_32, 32, 0, 1
TJ tj_02_32, 32, 0, 2
YY yy_00_32, 32, 0, 0
YY yy_01_32, 32, 0, 1
YY yy_02_32, 32, 0, 2
TJ tj_00_33, 33, 0, 0
TJ tj_10_33, 33, 1, 0
TJ tj_20_33, 33, 2, 0
TJ tj_30_33, 33, 3, 0
TJ tj_01_33, 33, 0, 1
TJ tj_02_33, 33, 0, 2
YY yy_00_33, 33, 0, 0
YY yy_01_33, 33, 0, 1
YY yy_02_33, 33, 0, 2
TJ tj_00_34, 34, 0, 0
TJ tj_10_34, 34, 1, 0
TJ tj_20_34, 34, 2, 0
TJ tj_30_34, 34, 3, 0
TJ tj_01_34, 34, 0, 1
TJ tj_02_34, 34, 0, 2
YY yy_00_34, 34, 0, 0
YY yy_01_34, 34, 0, 1
YY yy_02_34, 34, 0, 2
TJ tj_00_35, 35, 0, 0
TJ tj_10_35, 35, 1, 0
TJ tj_20_35, 35, 2, 0
TJ tj_30_35, 35, 3, 0
TJ tj_01_35, 35, 0, 1
TJ tj_02_35, 35, 0, 2
YY yy_00_35, 35, 0, 0
YY yy_01_35, 35, 0, 1
YY yy_02_35, 35, 0, 2
TJ tj_00_36, 36, 0, 0
TJ tj_10_36, 36, 1, 0
TJ tj_20_36, 36, 2, 0
TJ tj_30_36, 36, 3, 0
TJ tj_01_36, 36, 0, 1
TJ tj_02_36, 36, 0, 2
YY yy_00_36, 36, 0, 0
YY yy_01_36, 36, 0, 1
YY yy_02_36, 36, 0, 2
TJ tj_00_37, 37, 0, 0
TJ tj_10_37, 37, 1, 0
TJ tj_20_37, 37, 2, 0
TJ tj_30_37, 37, 3, 0
TJ tj_01_37, 37, 0, 1
TJ tj_02_37, 37, 0, 2
YY yy_00_37, 37, 0, 0
YY yy_01_37, 37, 0, 1
YY yy_02_37, 37, 0, 2
TJ tj_00_38, 38, 0, 0
TJ tj_10_38, 38, 1, 0
TJ tj_20_38, 38, 2, 0
TJ tj_30_38, 38, 3, 0
TJ tj_01_38, 38, 0, 1
TJ tj_02_38, 38, 0, 2
YY yy_00_38, 38, 0, 0
YY yy_01_38, 38, 0, 1
YY yy_02_38, 38, 0, 2
TJ tj_00_39, 39, 0, 0
TJ tj_10_39, 39, 1, 0
TJ tj_20_39, 39, 2, 0
TJ tj_30_39, 39, 3, 0
TJ tj_01_39, 39, 0, 1
TJ tj_02_39, 39, 0, 2
YY yy_00_39, 39, 0, 0
YY yy_01_39, 39, 0, 1
YY yy_02_39, 39, 0, 2
TJ tj_00_40, 40, 0, 0
TJ tj_10_40, 40, 1, 0
TJ tj_20_40, 40, 2, 0
TJ tj_30_40, 40, 3, 0
TJ tj_01_40, 40, 0, 1
TJ tj_02_40, 40, 0, 2
YY yy_00_40, 40, 0, 0
YY yy_01_40, 40, 0, 1
YY yy_02_40, 40, 0, 2
TJ tj_00_41, 41, 0, 0
TJ tj_10_41, 41, 1, 0
TJ tj_20_41, 41, 2, 0
TJ tj_30_41, 41, 3, 0
TJ tj_01_41, 41, 0, 1
TJ tj_02_41, 41, 0, 2
YY yy_00_41, 41, 0, 0
YY yy_01_41, 41, 0, 1
YY yy_02_41, 41, 0, 2
TJ tj_00_42, 42, 0, 0
TJ tj_10_42, 42, 1, 0
TJ tj_20_42, 42, 2, 0
TJ tj_30_42, 42, 3, 0
TJ tj_01_42, 42, 0, 1
TJ tj_02_42, 42, 0, 2
YY yy_00_42, 42, 0, 0
YY yy_01_42, 42, 0, 1
YY yy_02_42, 42, 0, 2
TJ tj_00_43, 43, 0, 0
TJ tj_10_43, 43, 1, 0
TJ tj_20_43, 43, 2, 0
TJ tj_30_43, 43, 3, 0
TJ tj_01_43, 43, 0, 1
TJ tj_02_43, 43, 0, 2
YY yy_00_43, 43, 0, 0
YY yy_01_43, 43, 0, 1
YY yy_02_43, 43, 0, 2
TJ tj_00_44, 44, 0, 0
TJ tj_10_44, 44, 1, 0
TJ tj_20_44, 44, 2, 0
TJ tj_30_44, 44, 3, 0
TJ tj_01_44, 44, 0, 1
TJ tj_02_44, 44, 0, 2
YY yy_00_44, 44, 0, 0
YY yy_01_44, 44, 0, 1
YY yy_02_44, 44, 0, 2
TJ tj_00_45, 45, 0, 0
TJ tj_10_45, 45, 1, 0
TJ tj_20_45, 45, 2, 0
TJ tj_30_45, 45, 3, 0
TJ tj_01_45, 45, 0, 1
TJ tj_02_45, 45, 0, 2
YY yy_00_45, 45, 0, 0
YY yy_01_45, 45, 0, 1
YY yy_02_45, 45, 0, 2
TJ tj_00_46, 46, 0, 0
TJ tj_10_46, 46, 1, 0
TJ tj_20_46, 46, 2, 0
TJ tj_30_46, 46, 3, 0
TJ tj_01_46, 46, 0, 1
TJ tj_02_46, 46, 0, 2
YY yy_00_46, 46, 0, 0
YY yy_01_46, 46, 0, 1
YY yy_02_46, 46, 0, 2
TJ tj_00_47, 47, 0, 0
TJ tj_10_47, 47, 1, 0
TJ tj_20_47, 47, 2, 0
TJ tj_30_47, 47, 3, 0
TJ tj_01_47, 47, 0, 1
TJ tj_02_47, 47, 0, 2
YY yy_00_47, 47, 0, 0
YY yy_01_47, 47, 0, 1
YY yy_02_47, 47, 0, 2
TJ tj_00_48, 48, 0, 0
TJ tj_10_48, 48, 1, 0
TJ tj_20_48, 48, 2, 0
TJ tj_30_48, 48, 3, 0
TJ tj_01_48, 48, 0, 1
TJ tj_02_48, 48, 0, 2
YY yy_00_48, 48, 0, 0
YY yy_01_48, 48, 0, 1
YY yy_02_48, 48, 0, 2
TJ tj_00_49, 49, 0, 0
TJ tj_10_49, 49, 1, 0
TJ tj_20_49, 49, 2, 0
TJ tj_30_49, 49, 3, 0
TJ tj_01_49, 49, 0, 1
TJ tj_02_49, 49, 0, 2
YY yy_00_49, 49, 0, 0
YY yy_01_49, 49, 0, 1
YY yy_02_49, 49, 0, 2
TJ tj_00_50, 50, 0, 0
TJ tj_10_50, 50, 1, 0
TJ tj_20_50, 50, 2, 0
TJ tj_30_50, 50, 3, 0
TJ tj_01_50, 50, 0, 1
TJ tj_02_50, 50, 0, 2
YY yy_00_50, 50, 0, 0
YY yy_01_50, 50, 0, 1
YY yy_02_50, 50, 0, 2
TJ tj_00_51, 51, 0, 0
TJ tj_10_51, 51, 1, 0
TJ tj_20_51, 51, 2, 0
TJ tj_30_51, 51, 3, 0
TJ tj_01_51, 51, 0, 1
TJ tj_02_51, 51, 0, 2
YY yy_00_51, 51, 0, 0
YY yy_01_51, 51, 0, 1
YY yy_02_51, 51, 0, 2
TJ tj_00_52, 52, 0, 0
TJ tj_10_52, 52, 1, 0
TJ tj_20_52, 52, 2, 0
TJ tj_30_52, 52, 3, 0
TJ tj_01_52, 52, 0, 1
TJ tj_02_52, 52, 0, 2
YY yy_00_52, 52, 0, 0
YY yy_01_52, 52, 0, 1
YY yy_02_52, 52, 0, 2
TJ tj_00_53, 53, 0, 0
TJ tj_10_53, 53, 1, 0
TJ tj_20_53, 53, 2, 0
TJ tj_30_53, 53, 3, 0
TJ tj_01_53, 53, 0, 1
TJ tj_02_53, 53, 0, 2
YY yy_00_53, 53, 0, 0
YY yy_01_53, 53, 0, 1
YY yy_02_53, 53, 0, 2
TJ tj_00_54, 54, 0, 0
TJ tj_10_54, 54, 1, 0
TJ tj_20_54, 54, 2, 0
TJ tj_30_54, 54, 3, 0
TJ tj_01_54, 54, 0, 1
TJ tj_02_54, 54, 0, 2
YY yy_00_54, 54, 0, 0
YY yy_01_54, 54, 0, 1
YY yy_02_54, 54, 0, 2
TJ tj_00_55, 55, 0, 0
TJ tj_10_55, 55, 1, 0
TJ tj_20_55, 55, 2, 0
TJ tj_30_55, 55, 3, 0
TJ tj_01_55, 55, 0, 1
TJ tj_02_55, 55, 0, 2
YY yy_00_55, 55, 0, 0
YY yy_01_55, 55, 0, 1
YY yy_02_55, 55, 0, 2
TJ tj_00_56, 56, 0, 0
TJ tj_10_56, 56, 1, 0
TJ tj_20_56, 56, 2, 0
TJ tj_30_56, 56, 3, 0
TJ tj_01_56, 56, 0, 1
TJ tj_02_56, 56, 0, 2
YY yy_00_56, 56, 0, 0
YY yy_01_56, 56, 0, 1
YY yy_02_56, 56, 0, 2
TJ tj_00_57, 57, 0, 0
TJ tj_10_57, 57, 1, 0
TJ tj_20_57, 57, 2, 0
TJ tj_30_57, 57, 3, 0
TJ tj_01_57, 57, 0, 1
TJ tj_02_57, 57, 0, 2
YY yy_00_57, 57, 0, 0
YY yy_01_57, 57, 0, 1
YY yy_02_57, 57, 0, 2
TJ tj_00_58, 58, 0, 0
TJ tj_10_58, 58, 1, 0
TJ tj_20_58, 58, 2, 0
TJ tj_30_58, 58, 3, 0
TJ tj_01_58, 58, 0, 1
TJ tj_02_58, 58, 0, 2
YY yy_00_58, 58, 0, 0
YY yy_01_58, 58, 0, 1
YY yy_02_58, 58, 0, 2
TJ tj_00_59, 59, 0, 0
TJ tj_10_59, 59, 1, 0
TJ tj_20_59, 59, 2, 0
TJ tj_30_59, 59, 3, 0
TJ tj_01_59, 59, 0, 1
TJ tj_02_59, 59, 0, 2
YY yy_00_59, 59, 0, 0
YY yy_01_59, 59, 0, 1
YY yy_02_59, 59, 0, 2
TJ tj_00_60, 60, 0, 0
TJ tj_10_60, 60, 1, 0
TJ tj_20_60, 60, 2, 0
TJ tj_30_60, 60, 3, 0
TJ tj_01_60, 60, 0, 1
TJ tj_02_60, 60, 0, 2
YY yy_00_60, 60, 0, 0
YY yy_01_60, 60, 0, 1
YY yy_02_60, 60, 0, 2
TJ tj_00_61, 61, 0, 0
TJ tj_10_61, 61, 1, 0
TJ tj_20_61, 61, 2, 0
TJ tj_30_61, 61, 3, 0
TJ tj_01_61, 61, 0, 1
TJ tj_02_61, 61, 0, 2
YY yy_00_61, 61, 0, 0
YY yy_01_61, 61, 0, 1
YY yy_02_61, 61, 0, 2
TJ tj_00_62, 62, 0, 0
TJ tj_10_62, 62, 1, 0
TJ tj_20_62, 62, 2, 0
TJ tj_30_62, 62, 3, 0
TJ tj_01_62, 62, 0, 1
TJ tj_02_62, 62, 0, 2
YY yy_00_62, 62, 0, 0
YY yy_01_62, 62, 0, 1
YY yy_02_62, 62, 0, 2
TJ tj_00_63, 63, 0, 0
TJ tj_10_63, 63, 1, 0
TJ tj_20_63, 63, 2, 0
TJ tj_30_63, 63, 3, 0
TJ tj_01_63, 63, 0, 1
TJ tj_02_63, 63, 0, 2
YY yy_00_63, 63, 0, 0
YY yy_01_63, 63, 0, 1
YY yy_02_63, 63, 0, 2
    .globl clock_chain
    .type clock_chain, @function
    .p2align 6
clock_chain:
    mov eax, 3
1:
    imul rax, rax
    imul rax, rax
    imul rax, rax
    imul rax, rax
    dec rdi
    jne 1b
    ret
    .size clock_chain, .-clock_chain
