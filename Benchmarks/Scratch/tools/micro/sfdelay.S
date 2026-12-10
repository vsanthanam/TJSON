# A store and the load that reads it back, in a chain: does the time from the store to the loaded
# value depend on when the load is ready to run, and on how the two address the memory?
# Each pass loads a counter from memory, adds to it and stores it, which is what a pass of the
# `build` loops does with the value pool's cursor. rdi is the counter's address less 0x50.
# sf_same: load and store both as [rdi + 0x50]. sf_cross: the load through another register that
# holds the same address. sf_index: both with an index register that is zero. In these three
# nothing but the store holds the load back: its address is ready long before.
# sf_NN: the index of the next load is computed from the value just loaded, through NN additions
# of one cycle each and a subtraction, so that address is ready NN + 1 cycles after the value the
# next store is computed from. sf2_* have two such stores and loads a pass, as the object-add
# loop has. clock_chain is four multiplications a pass, twelve cycles of the processor's clock.
    .intel_syntax noprefix
    .text
.macro ONE delay
    mov rax, qword ptr [rdi + rdx + 0x50]
    mov rcx, rax
    mov rdx, rax
    add rax, 24
    mov qword ptr [rdi + 0x50], rax
    .rept \delay
    add rdx, r9
    .endr
    sub rdx, rcx
.endm
.macro LIST name, twice
    .size \name, .-\name
    .pushsection loops, "aw"
    .quad 2f
    .quad \name
    .quad \twice + 1
    .popsection
    .pushsection .rodata
2:  .asciz "\name"
    .popsection
.endm
.macro SF name, delay, twice
    .globl \name
    .type \name, @function
    .p2align 6
\name:
    xor edx, edx
    xor r9d, r9d
    .p2align 6
1:
    ONE \delay
    .if \twice
    ONE \delay
    .endif
    dec rsi
    jne 1b
    mov rax, qword ptr [rdi + 0x50]
    ret
    LIST \name, \twice
.endm
.macro PAIR form
    .if \form == 0
    mov rax, qword ptr [rdi + 0x50]
    .elseif \form == 1
    mov rax, qword ptr [r8]
    .else
    mov rax, qword ptr [rdi + rdx + 0x50]
    .endif
    add rax, 24
    .if \form == 2
    mov qword ptr [rdi + rdx + 0x50], rax
    .else
    mov qword ptr [rdi + 0x50], rax
    .endif
.endm
.macro EARLY name, form, twice
    .globl \name
    .type \name, @function
    .p2align 6
\name:
    xor edx, edx
    lea r8, [rdi + 0x50]
    .p2align 6
1:
    PAIR \form
    .if \twice
    PAIR \form
    .endif
    dec rsi
    jne 1b
    mov rax, qword ptr [rdi + 0x50]
    ret
    LIST \name, \twice
.endm
EARLY sf_same, 0, 0
EARLY sf_cross, 1, 0
EARLY sf_index, 2, 0
SF sf_00, 0, 0
SF sf_01, 1, 0
SF sf_02, 2, 0
SF sf_03, 3, 0
SF sf_04, 4, 0
SF sf_05, 5, 0
SF sf_06, 6, 0
SF sf_08, 8, 0
EARLY sf2_same, 0, 1
EARLY sf2_cross, 1, 1
EARLY sf2_index, 2, 1
SF sf2_00, 0, 1
SF sf2_01, 1, 1
SF sf2_02, 2, 1
SF sf2_03, 3, 1
SF sf2_04, 4, 1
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
    .section .note.GNU-stack, "", @progbits
