# Both loops of `obj-iter mut_obj_iter`, byte for byte as the plain hand build of c4a36a5 has
# them (objiter-gen.py made the two macros from its tjson-bench), each started OFFSET bytes after
# a 64-byte boundary, where that build starts yyjson's at 32 and TJSON's at 16. A function takes
# the object and how many times to walk it and returns the sum of its values; it is named for its
# loop and OFFSET. objiter.c times every function listed in the section `loops`; clock_chain is
# twelve cycles of the processor's clock a pass.
    .intel_syntax noprefix
    .text
.macro YY name, offset
    .globl \name
    .type \name, @function
    .p2align 4
\name:
    mov r8, rsi
    mov rsi, rdi
    xor ecx, ecx
    xor r9d, r9d
    jmp .L\name\()_2b4e8
    .p2align 6
    .if \offset
    .skip \offset, 0x90
    .endif
.L\name\()_2b4e0:
    .byte 0x49,0xff,0xc1  # inc    r9
    .byte 0x4d,0x39,0xc1  # cmp    r9,r8
    .byte 0x74
    .byte .L\name\()_exit - . - 1  # je
.L\name\()_2b4e8:
    .byte 0x48,0x85,0xf6  # test   rsi,rsi
    .byte 0x74
    .byte .L\name\()_2b4e0 - . - 1  # je
    .byte 0x4c,0x8b,0x16  # mov    r10,QWORD PTR [rsi]
    .byte 0x45,0x89,0xd3  # mov    r11d,r10d
    .byte 0x41,0xf7,0xd3  # not    r11d
    .byte 0x41,0xf6,0xc3,0x07  # test   r11b,0x7
    .byte 0x75
    .byte .L\name\()_2b4e0 - . - 1  # jne
    .byte 0x49,0x81,0xfa,0x00,0x01,0x00,0x00  # cmp    r10,0x100
    .byte 0x73
    .byte .L\name\()_2b520 - . - 1  # jae
    .byte 0x45,0x31,0xdb  # xor    r11d,r11d
    .byte 0x49,0x81,0xfa,0x00,0x01,0x00,0x00  # cmp    r10,0x100
    .byte 0x72
    .byte .L\name\()_2b4e0 - . - 1  # jb
    .byte 0xeb
    .byte .L\name\()_2b52d - . - 1  # jmp
    .byte 0x66,0x66,0x66,0x66,0x2e,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00  # data16 data16 data16 cs nop WORD PTR [rax+rax*1+0x0]
.L\name\()_2b520:
    .byte 0x4c,0x8b,0x5e,0x08  # mov    r11,QWORD PTR [rsi+0x8]
    .byte 0x49,0x81,0xfa,0x00,0x01,0x00,0x00  # cmp    r10,0x100
    .byte 0x72
    .byte .L\name\()_2b4e0 - . - 1  # jb
.L\name\()_2b52d:
    .byte 0x49,0xc1,0xea,0x08  # shr    r10,0x8
    .byte 0x4d,0x8b,0x5b,0x10  # mov    r11,QWORD PTR [r11+0x10]
    .byte 0x66,0x66,0x2e,0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00  # data16 cs nop WORD PTR [rax+rax*1+0x0]
.L\name\()_2b540:
    .byte 0x4d,0x8b,0x5b,0x10  # mov    r11,QWORD PTR [r11+0x10]
    .byte 0x4d,0x85,0xdb  # test   r11,r11
    .byte 0x74
    .byte .L\name\()_2b4e0 - . - 1  # je
    .byte 0x4d,0x8b,0x5b,0x10  # mov    r11,QWORD PTR [r11+0x10]
    .byte 0x4d,0x85,0xdb  # test   r11,r11
    .byte 0x74
    .byte .L\name\()_exit - . - 1  # je
    .byte 0x49,0x03,0x4b,0x08  # add    rcx,QWORD PTR [r11+0x8]
    .byte 0x49,0xff,0xca  # dec    r10
    .byte 0x75
    .byte .L\name\()_2b540 - . - 1  # jne
    .byte 0xeb
    .byte .L\name\()_2b4e0 - . - 1  # jmp
.L\name\()_exit:
    mov rax, rcx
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

.macro TJ name, offset
    .globl \name
    .type \name, @function
    .p2align 4
\name:
    mov r8, rsi
    mov rsi, rdi
    xor ecx, ecx
    xor r9d, r9d
    jmp .L\name\()_2b618
    .p2align 6
    .if \offset
    .skip \offset, 0x90
    .endif
.L\name\()_2b610:
    .byte 0x49,0xff,0xc1  # inc    r9
    .byte 0x4d,0x39,0xc1  # cmp    r9,r8
    .byte 0x74
    .byte .L\name\()_exit - . - 1  # je
.L\name\()_2b618:
    .byte 0x48,0x85,0xf6  # test   rsi,rsi
    .byte 0x74
    .byte .L\name\()_2b610 - . - 1  # je
    .byte 0x4c,0x8b,0x16  # mov    r10,QWORD PTR [rsi]
    .byte 0x45,0x89,0xd3  # mov    r11d,r10d
    .byte 0x41,0xf7,0xd3  # not    r11d
    .byte 0x41,0xf6,0xc3,0x07  # test   r11b,0x7
    .byte 0x75
    .byte .L\name\()_2b610 - . - 1  # jne
    .byte 0x49,0x81,0xfa,0x00,0x01,0x00,0x00  # cmp    r10,0x100
    .byte 0x73
    .byte .L\name\()_2b643 - . - 1  # jae
    .byte 0x45,0x31,0xdb  # xor    r11d,r11d
    .byte 0x49,0x81,0xfa,0x00,0x01,0x00,0x00  # cmp    r10,0x100
    .byte 0x72
    .byte .L\name\()_2b610 - . - 1  # jb
    .byte 0xeb
    .byte .L\name\()_2b650 - . - 1  # jmp
.L\name\()_2b643:
    .byte 0x4c,0x8b,0x5e,0x08  # mov    r11,QWORD PTR [rsi+0x8]
    .byte 0x49,0x81,0xfa,0x00,0x01,0x00,0x00  # cmp    r10,0x100
    .byte 0x72
    .byte .L\name\()_2b610 - . - 1  # jb
.L\name\()_2b650:
    .byte 0x49,0xc1,0xea,0x08  # shr    r10,0x8
    .byte 0x4d,0x8b,0x5b,0x10  # mov    r11,QWORD PTR [r11+0x10]
    .byte 0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00  # nop    DWORD PTR [rax+rax*1+0x0]
.L\name\()_2b660:
    .byte 0x4d,0x8b,0x5b,0x10  # mov    r11,QWORD PTR [r11+0x10]
    .byte 0x4d,0x85,0xdb  # test   r11,r11
    .byte 0x74
    .byte .L\name\()_2b610 - . - 1  # je
    .byte 0x4d,0x8b,0x5b,0x10  # mov    r11,QWORD PTR [r11+0x10]
    .byte 0x4d,0x85,0xdb  # test   r11,r11
    .byte 0x74
    .byte .L\name\()_exit - . - 1  # je
    .byte 0x49,0x03,0x4b,0x08  # add    rcx,QWORD PTR [r11+0x8]
    .byte 0x49,0xff,0xca  # dec    r10
    .byte 0x75
    .byte .L\name\()_2b660 - . - 1  # jne
    .byte 0xeb
    .byte .L\name\()_2b610 - . - 1  # jmp
.L\name\()_exit:
    mov rax, rcx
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

YY yy_00, 0
TJ tj_00, 0
YY yy_01, 1
TJ tj_01, 1
YY yy_02, 2
TJ tj_02, 2
YY yy_03, 3
TJ tj_03, 3
YY yy_04, 4
TJ tj_04, 4
YY yy_05, 5
TJ tj_05, 5
YY yy_06, 6
TJ tj_06, 6
YY yy_07, 7
TJ tj_07, 7
YY yy_08, 8
TJ tj_08, 8
YY yy_09, 9
TJ tj_09, 9
YY yy_10, 10
TJ tj_10, 10
YY yy_11, 11
TJ tj_11, 11
YY yy_12, 12
TJ tj_12, 12
YY yy_13, 13
TJ tj_13, 13
YY yy_14, 14
TJ tj_14, 14
YY yy_15, 15
TJ tj_15, 15
YY yy_16, 16
TJ tj_16, 16
YY yy_17, 17
TJ tj_17, 17
YY yy_18, 18
TJ tj_18, 18
YY yy_19, 19
TJ tj_19, 19
YY yy_20, 20
TJ tj_20, 20
YY yy_21, 21
TJ tj_21, 21
YY yy_22, 22
TJ tj_22, 22
YY yy_23, 23
TJ tj_23, 23
YY yy_24, 24
TJ tj_24, 24
YY yy_25, 25
TJ tj_25, 25
YY yy_26, 26
TJ tj_26, 26
YY yy_27, 27
TJ tj_27, 27
YY yy_28, 28
TJ tj_28, 28
YY yy_29, 29
TJ tj_29, 29
YY yy_30, 30
TJ tj_30, 30
YY yy_31, 31
TJ tj_31, 31
YY yy_32, 32
TJ tj_32, 32
YY yy_33, 33
TJ tj_33, 33
YY yy_34, 34
TJ tj_34, 34
YY yy_35, 35
TJ tj_35, 35
YY yy_36, 36
TJ tj_36, 36
YY yy_37, 37
TJ tj_37, 37
YY yy_38, 38
TJ tj_38, 38
YY yy_39, 39
TJ tj_39, 39
YY yy_40, 40
TJ tj_40, 40
YY yy_41, 41
TJ tj_41, 41
YY yy_42, 42
TJ tj_42, 42
YY yy_43, 43
TJ tj_43, 43
YY yy_44, 44
TJ tj_44, 44
YY yy_45, 45
TJ tj_45, 45
YY yy_46, 46
TJ tj_46, 46
YY yy_47, 47
TJ tj_47, 47
YY yy_48, 48
TJ tj_48, 48
YY yy_49, 49
TJ tj_49, 49
YY yy_50, 50
TJ tj_50, 50
YY yy_51, 51
TJ tj_51, 51
YY yy_52, 52
TJ tj_52, 52
YY yy_53, 53
TJ tj_53, 53
YY yy_54, 54
TJ tj_54, 54
YY yy_55, 55
TJ tj_55, 55
YY yy_56, 56
TJ tj_56, 56
YY yy_57, 57
TJ tj_57, 57
YY yy_58, 58
TJ tj_58, 58
YY yy_59, 59
TJ tj_59, 59
YY yy_60, 60
TJ tj_60, 60
YY yy_61, 61
TJ tj_61, 61
YY yy_62, 62
TJ tj_62, 62
YY yy_63, 63
TJ tj_63, 63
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
