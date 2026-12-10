# Both loops of `build object add 200k strn/uint`, byte for byte as the plain hand build of
# c4a36a5 has them (objadd-gen.py made the two macros from its tjson-bench), each started OFFSET
# bytes after a 64-byte boundary, where that build starts both at 0. INSERT puts four bytes where
# yyjson's loop reloads a flag from the stack and TJSON's has nothing: 1 one four-byte no-op,
# 2 four one-byte no-ops, 3 yyjson's load, 4 two two-byte no-ops, 5 one eight-byte no-op.
# For yyjson's loop the four bytes go before its load. objadd.c times every function listed in
# the section `loops`.
    .intel_syntax noprefix
    .text
.macro TJ name, offset, insert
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
    .byte 0x0f,0x80
    .long .L\name\()_exit - . - 4  # jo
    .byte 0x48,0x85,0xc0  # test   rax,rax
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .byte 0x4c,0x8b,0x78,0x50  # mov    r15,QWORD PTR [rax+0x50]
    .byte 0x4c,0x39,0x78,0x58  # cmp    QWORD PTR [rax+0x58],r15
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .byte 0x49,0x8d,0x4f,0x18  # lea    rcx,[r15+0x18]
    .byte 0x49,0x89,0x0c,0x24  # mov    QWORD PTR [r12],rcx
    .byte 0x4d,0x85,0xff  # test   r15,r15
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .byte 0x4c,0x01,0xd3  # add    rbx,r10
    .byte 0x4d,0x89,0x0f  # mov    QWORD PTR [r15],r9
    .byte 0x49,0x89,0x5f,0x08  # mov    QWORD PTR [r15+0x8],rbx
    .byte 0x49,0x8b,0x0c,0x24  # mov    rcx,QWORD PTR [r12]
    .byte 0x48,0x39,0x48,0x58  # cmp    QWORD PTR [rax+0x58],rcx
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .byte 0x48,0x8d,0x51,0x18  # lea    rdx,[rcx+0x18]
    .byte 0x49,0x89,0x14,0x24  # mov    QWORD PTR [r12],rdx
    .byte 0x48,0x85,0xc9  # test   rcx,rcx
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .byte 0x48,0xc7,0x01,0x04,0x00,0x00,0x00  # mov    QWORD PTR [rcx],0x4
    .byte 0x4c,0x89,0x71,0x08  # mov    QWORD PTR [rcx+0x8],r14
    .byte 0x4d,0x85,0xed  # test   r13,r13
    .byte 0x74
    .byte .L\name\()_2aae7 - . - 1  # je
    .byte 0x4d,0x85,0xff  # test   r15,r15
    .byte 0x74
    .byte .L\name\()_2aae7 - . - 1  # je
    .byte 0x49,0x8b,0x55,0x00  # mov    rdx,QWORD PTR [r13+0x0]
    .byte 0x89,0xd6  # mov    esi,edx
    .byte 0x83,0xe6,0x07  # and    esi,0x7
    .byte 0x83,0xfe,0x07  # cmp    esi,0x7
    .byte 0x0f,0x85
    .long .L\name\()_2aae7 - . - 4  # jne
    .byte 0x48,0x85,0xc9  # test   rcx,rcx
    .byte 0x0f,0x84
    .long .L\name\()_2aae7 - . - 4  # je
    .byte 0x49,0x8b,0x37  # mov    rsi,QWORD PTR [r15]
    .byte 0x83,0xe6,0x07  # and    esi,0x7
    .byte 0x83,0xfe,0x05  # cmp    esi,0x5
    .byte 0x0f,0x85
    .long .L\name\()_2aae7 - . - 4  # jne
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

.macro YY name, offset, insert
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
    .byte 0x0f,0x80
    .long .L\name\()_exit - . - 4  # jo
    .byte 0x40,0x84,0xff  # test   dil,dil
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .byte 0x4c,0x8b,0x70,0x50  # mov    r14,QWORD PTR [rax+0x50]
    .byte 0x4c,0x39,0x70,0x58  # cmp    QWORD PTR [rax+0x58],r14
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .byte 0x49,0x8d,0x4e,0x18  # lea    rcx,[r14+0x18]
    .byte 0x49,0x89,0x0c,0x24  # mov    QWORD PTR [r12],rcx
    .byte 0x4d,0x85,0xf6  # test   r14,r14
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .byte 0x4c,0x01,0xd3  # add    rbx,r10
    .byte 0x4d,0x89,0x0e  # mov    QWORD PTR [r14],r9
    .byte 0x49,0x89,0x5e,0x08  # mov    QWORD PTR [r14+0x8],rbx
    .byte 0x48,0x8b,0x48,0x50  # mov    rcx,QWORD PTR [rax+0x50]
    .byte 0x48,0x39,0x48,0x58  # cmp    QWORD PTR [rax+0x58],rcx
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .byte 0x48,0x8d,0x51,0x18  # lea    rdx,[rcx+0x18]
    .byte 0x49,0x89,0x14,0x24  # mov    QWORD PTR [r12],rdx
    .byte 0x48,0x85,0xc9  # test   rcx,rcx
    .byte 0x0f,0x84
    .long .L\name\()_exit - . - 4  # je
    .byte 0x48,0xc7,0x01,0x04,0x00,0x00,0x00  # mov    QWORD PTR [rcx],0x4
    .byte 0x4c,0x89,0x79,0x08  # mov    QWORD PTR [rcx+0x8],r15
    .byte 0x4d,0x85,0xed  # test   r13,r13
    .byte 0x74
    .byte .L\name\()_2a7eb - . - 1  # je
    .byte 0x4d,0x85,0xf6  # test   r14,r14
    .byte 0x74
    .byte .L\name\()_2a7eb - . - 1  # je
    .byte 0x49,0x8b,0x55,0x00  # mov    rdx,QWORD PTR [r13+0x0]
    .byte 0x89,0xd6  # mov    esi,edx
    .byte 0x83,0xe6,0x07  # and    esi,0x7
    .byte 0x83,0xfe,0x07  # cmp    esi,0x7
    .byte 0x0f,0x85
    .long .L\name\()_2a7eb - . - 4  # jne
    .byte 0x48,0x85,0xc9  # test   rcx,rcx
    .byte 0x0f,0x84
    .long .L\name\()_2a7eb - . - 4  # je
    .byte 0x49,0x8b,0x36  # mov    rsi,QWORD PTR [r14]
    .byte 0x83,0xe6,0x07  # and    esi,0x7
    .byte 0x83,0xfe,0x05  # cmp    esi,0x5
    .byte 0x0f,0x85
    .long .L\name\()_2a7eb - . - 4  # jne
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

TJ tj_0_00, 0, 0
TJ tj_1_00, 0, 1
TJ tj_2_00, 0, 2
TJ tj_3_00, 0, 3
TJ tj_4_00, 0, 4
TJ tj_5_00, 0, 5
YY yy_0_00, 0, 0
YY yy_1_00, 0, 1
TJ tj_0_01, 1, 0
TJ tj_1_01, 1, 1
TJ tj_2_01, 1, 2
TJ tj_3_01, 1, 3
TJ tj_4_01, 1, 4
TJ tj_5_01, 1, 5
YY yy_0_01, 1, 0
YY yy_1_01, 1, 1
TJ tj_0_02, 2, 0
TJ tj_1_02, 2, 1
TJ tj_2_02, 2, 2
TJ tj_3_02, 2, 3
TJ tj_4_02, 2, 4
TJ tj_5_02, 2, 5
YY yy_0_02, 2, 0
YY yy_1_02, 2, 1
TJ tj_0_03, 3, 0
TJ tj_1_03, 3, 1
TJ tj_2_03, 3, 2
TJ tj_3_03, 3, 3
TJ tj_4_03, 3, 4
TJ tj_5_03, 3, 5
YY yy_0_03, 3, 0
YY yy_1_03, 3, 1
TJ tj_0_04, 4, 0
TJ tj_1_04, 4, 1
TJ tj_2_04, 4, 2
TJ tj_3_04, 4, 3
TJ tj_4_04, 4, 4
TJ tj_5_04, 4, 5
YY yy_0_04, 4, 0
YY yy_1_04, 4, 1
TJ tj_0_05, 5, 0
TJ tj_1_05, 5, 1
TJ tj_2_05, 5, 2
TJ tj_3_05, 5, 3
TJ tj_4_05, 5, 4
TJ tj_5_05, 5, 5
YY yy_0_05, 5, 0
YY yy_1_05, 5, 1
TJ tj_0_06, 6, 0
TJ tj_1_06, 6, 1
TJ tj_2_06, 6, 2
TJ tj_3_06, 6, 3
TJ tj_4_06, 6, 4
TJ tj_5_06, 6, 5
YY yy_0_06, 6, 0
YY yy_1_06, 6, 1
TJ tj_0_07, 7, 0
TJ tj_1_07, 7, 1
TJ tj_2_07, 7, 2
TJ tj_3_07, 7, 3
TJ tj_4_07, 7, 4
TJ tj_5_07, 7, 5
YY yy_0_07, 7, 0
YY yy_1_07, 7, 1
TJ tj_0_08, 8, 0
TJ tj_1_08, 8, 1
TJ tj_2_08, 8, 2
TJ tj_3_08, 8, 3
TJ tj_4_08, 8, 4
TJ tj_5_08, 8, 5
YY yy_0_08, 8, 0
YY yy_1_08, 8, 1
TJ tj_0_09, 9, 0
TJ tj_1_09, 9, 1
TJ tj_2_09, 9, 2
TJ tj_3_09, 9, 3
TJ tj_4_09, 9, 4
TJ tj_5_09, 9, 5
YY yy_0_09, 9, 0
YY yy_1_09, 9, 1
TJ tj_0_10, 10, 0
TJ tj_1_10, 10, 1
TJ tj_2_10, 10, 2
TJ tj_3_10, 10, 3
TJ tj_4_10, 10, 4
TJ tj_5_10, 10, 5
YY yy_0_10, 10, 0
YY yy_1_10, 10, 1
TJ tj_0_11, 11, 0
TJ tj_1_11, 11, 1
TJ tj_2_11, 11, 2
TJ tj_3_11, 11, 3
TJ tj_4_11, 11, 4
TJ tj_5_11, 11, 5
YY yy_0_11, 11, 0
YY yy_1_11, 11, 1
TJ tj_0_12, 12, 0
TJ tj_1_12, 12, 1
TJ tj_2_12, 12, 2
TJ tj_3_12, 12, 3
TJ tj_4_12, 12, 4
TJ tj_5_12, 12, 5
YY yy_0_12, 12, 0
YY yy_1_12, 12, 1
TJ tj_0_13, 13, 0
TJ tj_1_13, 13, 1
TJ tj_2_13, 13, 2
TJ tj_3_13, 13, 3
TJ tj_4_13, 13, 4
TJ tj_5_13, 13, 5
YY yy_0_13, 13, 0
YY yy_1_13, 13, 1
TJ tj_0_14, 14, 0
TJ tj_1_14, 14, 1
TJ tj_2_14, 14, 2
TJ tj_3_14, 14, 3
TJ tj_4_14, 14, 4
TJ tj_5_14, 14, 5
YY yy_0_14, 14, 0
YY yy_1_14, 14, 1
TJ tj_0_15, 15, 0
TJ tj_1_15, 15, 1
TJ tj_2_15, 15, 2
TJ tj_3_15, 15, 3
TJ tj_4_15, 15, 4
TJ tj_5_15, 15, 5
YY yy_0_15, 15, 0
YY yy_1_15, 15, 1
TJ tj_0_16, 16, 0
TJ tj_1_16, 16, 1
TJ tj_2_16, 16, 2
TJ tj_3_16, 16, 3
TJ tj_4_16, 16, 4
TJ tj_5_16, 16, 5
YY yy_0_16, 16, 0
YY yy_1_16, 16, 1
TJ tj_0_17, 17, 0
TJ tj_1_17, 17, 1
TJ tj_2_17, 17, 2
TJ tj_3_17, 17, 3
TJ tj_4_17, 17, 4
TJ tj_5_17, 17, 5
YY yy_0_17, 17, 0
YY yy_1_17, 17, 1
TJ tj_0_18, 18, 0
TJ tj_1_18, 18, 1
TJ tj_2_18, 18, 2
TJ tj_3_18, 18, 3
TJ tj_4_18, 18, 4
TJ tj_5_18, 18, 5
YY yy_0_18, 18, 0
YY yy_1_18, 18, 1
TJ tj_0_19, 19, 0
TJ tj_1_19, 19, 1
TJ tj_2_19, 19, 2
TJ tj_3_19, 19, 3
TJ tj_4_19, 19, 4
TJ tj_5_19, 19, 5
YY yy_0_19, 19, 0
YY yy_1_19, 19, 1
TJ tj_0_20, 20, 0
TJ tj_1_20, 20, 1
TJ tj_2_20, 20, 2
TJ tj_3_20, 20, 3
TJ tj_4_20, 20, 4
TJ tj_5_20, 20, 5
YY yy_0_20, 20, 0
YY yy_1_20, 20, 1
TJ tj_0_21, 21, 0
TJ tj_1_21, 21, 1
TJ tj_2_21, 21, 2
TJ tj_3_21, 21, 3
TJ tj_4_21, 21, 4
TJ tj_5_21, 21, 5
YY yy_0_21, 21, 0
YY yy_1_21, 21, 1
TJ tj_0_22, 22, 0
TJ tj_1_22, 22, 1
TJ tj_2_22, 22, 2
TJ tj_3_22, 22, 3
TJ tj_4_22, 22, 4
TJ tj_5_22, 22, 5
YY yy_0_22, 22, 0
YY yy_1_22, 22, 1
TJ tj_0_23, 23, 0
TJ tj_1_23, 23, 1
TJ tj_2_23, 23, 2
TJ tj_3_23, 23, 3
TJ tj_4_23, 23, 4
TJ tj_5_23, 23, 5
YY yy_0_23, 23, 0
YY yy_1_23, 23, 1
TJ tj_0_24, 24, 0
TJ tj_1_24, 24, 1
TJ tj_2_24, 24, 2
TJ tj_3_24, 24, 3
TJ tj_4_24, 24, 4
TJ tj_5_24, 24, 5
YY yy_0_24, 24, 0
YY yy_1_24, 24, 1
TJ tj_0_25, 25, 0
TJ tj_1_25, 25, 1
TJ tj_2_25, 25, 2
TJ tj_3_25, 25, 3
TJ tj_4_25, 25, 4
TJ tj_5_25, 25, 5
YY yy_0_25, 25, 0
YY yy_1_25, 25, 1
TJ tj_0_26, 26, 0
TJ tj_1_26, 26, 1
TJ tj_2_26, 26, 2
TJ tj_3_26, 26, 3
TJ tj_4_26, 26, 4
TJ tj_5_26, 26, 5
YY yy_0_26, 26, 0
YY yy_1_26, 26, 1
TJ tj_0_27, 27, 0
TJ tj_1_27, 27, 1
TJ tj_2_27, 27, 2
TJ tj_3_27, 27, 3
TJ tj_4_27, 27, 4
TJ tj_5_27, 27, 5
YY yy_0_27, 27, 0
YY yy_1_27, 27, 1
TJ tj_0_28, 28, 0
TJ tj_1_28, 28, 1
TJ tj_2_28, 28, 2
TJ tj_3_28, 28, 3
TJ tj_4_28, 28, 4
TJ tj_5_28, 28, 5
YY yy_0_28, 28, 0
YY yy_1_28, 28, 1
TJ tj_0_29, 29, 0
TJ tj_1_29, 29, 1
TJ tj_2_29, 29, 2
TJ tj_3_29, 29, 3
TJ tj_4_29, 29, 4
TJ tj_5_29, 29, 5
YY yy_0_29, 29, 0
YY yy_1_29, 29, 1
TJ tj_0_30, 30, 0
TJ tj_1_30, 30, 1
TJ tj_2_30, 30, 2
TJ tj_3_30, 30, 3
TJ tj_4_30, 30, 4
TJ tj_5_30, 30, 5
YY yy_0_30, 30, 0
YY yy_1_30, 30, 1
TJ tj_0_31, 31, 0
TJ tj_1_31, 31, 1
TJ tj_2_31, 31, 2
TJ tj_3_31, 31, 3
TJ tj_4_31, 31, 4
TJ tj_5_31, 31, 5
YY yy_0_31, 31, 0
YY yy_1_31, 31, 1
TJ tj_0_32, 32, 0
TJ tj_1_32, 32, 1
TJ tj_2_32, 32, 2
TJ tj_3_32, 32, 3
TJ tj_4_32, 32, 4
TJ tj_5_32, 32, 5
YY yy_0_32, 32, 0
YY yy_1_32, 32, 1
TJ tj_0_33, 33, 0
TJ tj_1_33, 33, 1
TJ tj_2_33, 33, 2
TJ tj_3_33, 33, 3
TJ tj_4_33, 33, 4
TJ tj_5_33, 33, 5
YY yy_0_33, 33, 0
YY yy_1_33, 33, 1
TJ tj_0_34, 34, 0
TJ tj_1_34, 34, 1
TJ tj_2_34, 34, 2
TJ tj_3_34, 34, 3
TJ tj_4_34, 34, 4
TJ tj_5_34, 34, 5
YY yy_0_34, 34, 0
YY yy_1_34, 34, 1
TJ tj_0_35, 35, 0
TJ tj_1_35, 35, 1
TJ tj_2_35, 35, 2
TJ tj_3_35, 35, 3
TJ tj_4_35, 35, 4
TJ tj_5_35, 35, 5
YY yy_0_35, 35, 0
YY yy_1_35, 35, 1
TJ tj_0_36, 36, 0
TJ tj_1_36, 36, 1
TJ tj_2_36, 36, 2
TJ tj_3_36, 36, 3
TJ tj_4_36, 36, 4
TJ tj_5_36, 36, 5
YY yy_0_36, 36, 0
YY yy_1_36, 36, 1
TJ tj_0_37, 37, 0
TJ tj_1_37, 37, 1
TJ tj_2_37, 37, 2
TJ tj_3_37, 37, 3
TJ tj_4_37, 37, 4
TJ tj_5_37, 37, 5
YY yy_0_37, 37, 0
YY yy_1_37, 37, 1
TJ tj_0_38, 38, 0
TJ tj_1_38, 38, 1
TJ tj_2_38, 38, 2
TJ tj_3_38, 38, 3
TJ tj_4_38, 38, 4
TJ tj_5_38, 38, 5
YY yy_0_38, 38, 0
YY yy_1_38, 38, 1
TJ tj_0_39, 39, 0
TJ tj_1_39, 39, 1
TJ tj_2_39, 39, 2
TJ tj_3_39, 39, 3
TJ tj_4_39, 39, 4
TJ tj_5_39, 39, 5
YY yy_0_39, 39, 0
YY yy_1_39, 39, 1
TJ tj_0_40, 40, 0
TJ tj_1_40, 40, 1
TJ tj_2_40, 40, 2
TJ tj_3_40, 40, 3
TJ tj_4_40, 40, 4
TJ tj_5_40, 40, 5
YY yy_0_40, 40, 0
YY yy_1_40, 40, 1
TJ tj_0_41, 41, 0
TJ tj_1_41, 41, 1
TJ tj_2_41, 41, 2
TJ tj_3_41, 41, 3
TJ tj_4_41, 41, 4
TJ tj_5_41, 41, 5
YY yy_0_41, 41, 0
YY yy_1_41, 41, 1
TJ tj_0_42, 42, 0
TJ tj_1_42, 42, 1
TJ tj_2_42, 42, 2
TJ tj_3_42, 42, 3
TJ tj_4_42, 42, 4
TJ tj_5_42, 42, 5
YY yy_0_42, 42, 0
YY yy_1_42, 42, 1
TJ tj_0_43, 43, 0
TJ tj_1_43, 43, 1
TJ tj_2_43, 43, 2
TJ tj_3_43, 43, 3
TJ tj_4_43, 43, 4
TJ tj_5_43, 43, 5
YY yy_0_43, 43, 0
YY yy_1_43, 43, 1
TJ tj_0_44, 44, 0
TJ tj_1_44, 44, 1
TJ tj_2_44, 44, 2
TJ tj_3_44, 44, 3
TJ tj_4_44, 44, 4
TJ tj_5_44, 44, 5
YY yy_0_44, 44, 0
YY yy_1_44, 44, 1
TJ tj_0_45, 45, 0
TJ tj_1_45, 45, 1
TJ tj_2_45, 45, 2
TJ tj_3_45, 45, 3
TJ tj_4_45, 45, 4
TJ tj_5_45, 45, 5
YY yy_0_45, 45, 0
YY yy_1_45, 45, 1
TJ tj_0_46, 46, 0
TJ tj_1_46, 46, 1
TJ tj_2_46, 46, 2
TJ tj_3_46, 46, 3
TJ tj_4_46, 46, 4
TJ tj_5_46, 46, 5
YY yy_0_46, 46, 0
YY yy_1_46, 46, 1
TJ tj_0_47, 47, 0
TJ tj_1_47, 47, 1
TJ tj_2_47, 47, 2
TJ tj_3_47, 47, 3
TJ tj_4_47, 47, 4
TJ tj_5_47, 47, 5
YY yy_0_47, 47, 0
YY yy_1_47, 47, 1
TJ tj_0_48, 48, 0
TJ tj_1_48, 48, 1
TJ tj_2_48, 48, 2
TJ tj_3_48, 48, 3
TJ tj_4_48, 48, 4
TJ tj_5_48, 48, 5
YY yy_0_48, 48, 0
YY yy_1_48, 48, 1
TJ tj_0_49, 49, 0
TJ tj_1_49, 49, 1
TJ tj_2_49, 49, 2
TJ tj_3_49, 49, 3
TJ tj_4_49, 49, 4
TJ tj_5_49, 49, 5
YY yy_0_49, 49, 0
YY yy_1_49, 49, 1
TJ tj_0_50, 50, 0
TJ tj_1_50, 50, 1
TJ tj_2_50, 50, 2
TJ tj_3_50, 50, 3
TJ tj_4_50, 50, 4
TJ tj_5_50, 50, 5
YY yy_0_50, 50, 0
YY yy_1_50, 50, 1
TJ tj_0_51, 51, 0
TJ tj_1_51, 51, 1
TJ tj_2_51, 51, 2
TJ tj_3_51, 51, 3
TJ tj_4_51, 51, 4
TJ tj_5_51, 51, 5
YY yy_0_51, 51, 0
YY yy_1_51, 51, 1
TJ tj_0_52, 52, 0
TJ tj_1_52, 52, 1
TJ tj_2_52, 52, 2
TJ tj_3_52, 52, 3
TJ tj_4_52, 52, 4
TJ tj_5_52, 52, 5
YY yy_0_52, 52, 0
YY yy_1_52, 52, 1
TJ tj_0_53, 53, 0
TJ tj_1_53, 53, 1
TJ tj_2_53, 53, 2
TJ tj_3_53, 53, 3
TJ tj_4_53, 53, 4
TJ tj_5_53, 53, 5
YY yy_0_53, 53, 0
YY yy_1_53, 53, 1
TJ tj_0_54, 54, 0
TJ tj_1_54, 54, 1
TJ tj_2_54, 54, 2
TJ tj_3_54, 54, 3
TJ tj_4_54, 54, 4
TJ tj_5_54, 54, 5
YY yy_0_54, 54, 0
YY yy_1_54, 54, 1
TJ tj_0_55, 55, 0
TJ tj_1_55, 55, 1
TJ tj_2_55, 55, 2
TJ tj_3_55, 55, 3
TJ tj_4_55, 55, 4
TJ tj_5_55, 55, 5
YY yy_0_55, 55, 0
YY yy_1_55, 55, 1
TJ tj_0_56, 56, 0
TJ tj_1_56, 56, 1
TJ tj_2_56, 56, 2
TJ tj_3_56, 56, 3
TJ tj_4_56, 56, 4
TJ tj_5_56, 56, 5
YY yy_0_56, 56, 0
YY yy_1_56, 56, 1
TJ tj_0_57, 57, 0
TJ tj_1_57, 57, 1
TJ tj_2_57, 57, 2
TJ tj_3_57, 57, 3
TJ tj_4_57, 57, 4
TJ tj_5_57, 57, 5
YY yy_0_57, 57, 0
YY yy_1_57, 57, 1
TJ tj_0_58, 58, 0
TJ tj_1_58, 58, 1
TJ tj_2_58, 58, 2
TJ tj_3_58, 58, 3
TJ tj_4_58, 58, 4
TJ tj_5_58, 58, 5
YY yy_0_58, 58, 0
YY yy_1_58, 58, 1
TJ tj_0_59, 59, 0
TJ tj_1_59, 59, 1
TJ tj_2_59, 59, 2
TJ tj_3_59, 59, 3
TJ tj_4_59, 59, 4
TJ tj_5_59, 59, 5
YY yy_0_59, 59, 0
YY yy_1_59, 59, 1
TJ tj_0_60, 60, 0
TJ tj_1_60, 60, 1
TJ tj_2_60, 60, 2
TJ tj_3_60, 60, 3
TJ tj_4_60, 60, 4
TJ tj_5_60, 60, 5
YY yy_0_60, 60, 0
YY yy_1_60, 60, 1
TJ tj_0_61, 61, 0
TJ tj_1_61, 61, 1
TJ tj_2_61, 61, 2
TJ tj_3_61, 61, 3
TJ tj_4_61, 61, 4
TJ tj_5_61, 61, 5
YY yy_0_61, 61, 0
YY yy_1_61, 61, 1
TJ tj_0_62, 62, 0
TJ tj_1_62, 62, 1
TJ tj_2_62, 62, 2
TJ tj_3_62, 62, 3
TJ tj_4_62, 62, 4
TJ tj_5_62, 62, 5
YY yy_0_62, 62, 0
YY yy_1_62, 62, 1
TJ tj_0_63, 63, 0
TJ tj_1_63, 63, 1
TJ tj_2_63, 63, 2
TJ tj_3_63, 63, 3
TJ tj_4_63, 63, 4
TJ tj_5_63, 63, 5
YY yy_0_63, 63, 0
YY yy_1_63, 63, 1
