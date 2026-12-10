# The loop that skips white space in the incremental readers, alone, at chosen places in a
# 64-byte line of code: does it cost more when its instructions lie in two lines?
# t_NN is TJSON's loop as swiftc compiles it (16 bytes), y_NN yyjson's as clang compiles it
# (18 bytes, with the store of the cursor that yyjson's reader makes on every pass); NN is the
# offset of the loop's first byte in its line. The text is runs of spaces with one other byte
# after each run. rdi is the text, rsi its end, rdx the table of character kinds; the result is
# the count of bytes that are not white space. clock_chain is four multiplications a pass,
# twelve cycles of the processor's clock.
    .intel_syntax noprefix
    .text
.macro LIST name, offset, bytes
    .size \name, .-\name
    .pushsection loops, "aw"
    .quad 2f
    .quad \name
    .quad \offset
    .quad \bytes
    .popsection
    .pushsection .rodata
2:  .asciz "\name"
    .popsection
.endm
.macro TJSON offset
    .globl t_\offset
    .type t_\offset, @function
    .p2align 6
t_\offset:
    push r15
    push r13
    lea r15, [rdi - 1]
    mov r13, rdx
    dec rsi
    xor ecx, ecx
    jmp 1f
    .p2align 6
    .skip \offset, 0xcc
1:
    movzx eax, byte ptr [r15 + 1]
    inc r15
    test byte ptr [r13 + rax], 4
    jne 1b
    inc rcx
    cmp r15, rsi
    jb 1b
    mov rax, rcx
    pop r13
    pop r15
    ret
    LIST t_\offset, \offset, 16
.endm
.macro YYJSON offset
    .globl y_\offset
    .type y_\offset, @function
    .p2align 6
y_\offset:
    push rbp
    mov rbp, rsp
    push r12
    push rbx
    sub rsp, 0x40
    mov r12, rdi
    mov rbx, rdx
    xor ecx, ecx
    jmp 1f
    .p2align 6
    .skip \offset, 0xcc
1:
    mov qword ptr [rbp - 0x38], r12
    movzx eax, byte ptr [r12]
    inc r12
    test byte ptr [rax + rbx], 4
    jne 1b
    inc rcx
    cmp r12, rsi
    jb 1b
    mov rax, rcx
    add rsp, 0x40
    pop rbx
    pop r12
    pop rbp
    ret
    LIST y_\offset, \offset, 18
.endm
    .irp offset, 0, 16, 32, 46, 48, 50, 52, 56, 60, 62
    TJSON \offset
    YYJSON \offset
    .endr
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
