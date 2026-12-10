#!/usr/bin/env python3
# usage: objadd-gen.py <tjson-bench of a hand build> <four addresses of yyjson's loop> <four of TJSON's> > objadd.S
# Writes objadd.S from the two loops of build object add in that binary. For each loop give, in
# hex, the address of its first block, the address its pass starts at, the address of the
# instruction the four bytes go after, and the address one past its last instruction.
import subprocess,sys,re
B=sys.argv[1]
ya=[int(x,16) for x in sys.argv[2:6]]; ta=[int(x,16) for x in sys.argv[6:10]]
def region(lo,hi):
    out=subprocess.run(['objdump','-d','-M','intel','-w','--start-address=%#x'%lo,'--stop-address=%#x'%hi,B],capture_output=True,text=True).stdout
    ins=[]
    for l in out.splitlines():
        m=re.match(r'\s*([0-9a-f]+):\t((?:[0-9a-f]{2} )+)\s*\t?(.*)',l)
        if m: ins.append((int(m.group(1),16),bytes.fromhex(m.group(2).replace(' ','')),m.group(3).strip()))
    return ins
def emit(name,lo,hi,top,insert_after):
    ins=region(lo,hi); addrs={a for a,_,_ in ins}
    targets=set()
    recs=[]
    for a,b,t in ins:
        tgt=None;kind=None
        if b[0]==0x0f and 0x80<=b[1]<=0x8f: kind='near'; tgt=a+len(b)+int.from_bytes(b[2:6],'little',signed=True)
        elif 0x70<=b[0]<=0x7f or b[0]==0xeb: kind='short'; tgt=a+len(b)+int.from_bytes(b[1:2],'little',signed=True)
        elif b[0]==0xe9: kind='jmp'; tgt=a+len(b)+int.from_bytes(b[1:5],'little',signed=True)
        elif b[0]==0xe8: raise SystemExit('call in region')
        if tgt is not None and lo<=tgt<hi: targets.add(tgt)
        recs.append((a,b,t,kind,tgt))
    targets.add(top)
    L=[]
    for a,b,t,kind,tgt in recs:
        if a in targets: L.append('.L\\name\\()_%x:'%a)
        hexb=','.join('0x%02x'%x for x in b)
        if kind is None: L.append('    .byte %s  # %s'%(hexb,t.split('<')[0].strip()))
        else:
            lab='.L\\name\\()_%x'%tgt if lo<=tgt<hi else '.L\\name\\()_exit'
            if kind=='near': L.append('    .byte 0x0f,0x%02x\n    .long %s - . - 4  # %s'%(b[1],lab,t.split()[0]))
            elif kind=='jmp': L.append('    .byte 0xe9\n    .long %s - . - 4  # jmp'%lab)
            else:
                if not (lo<=tgt<hi): raise SystemExit('short jump out of region at %x'%a)
                L.append('    .byte 0x%02x\n    .byte %s - . - 1  # %s'%(b[0],lab,t.split()[0]))
        if a==insert_after:
            L.append('    .if \\insert == 1\n    .byte 0x0f,0x1f,0x40,0x00\n    .elseif \\insert == 2\n    .byte 0x90,0x90,0x90,0x90\n    .elseif \\insert == 3\n    .byte 0x0f,0xb6,0x7d,0xd7\n    .elseif \\insert == 4\n    .byte 0x66,0x90,0x66,0x90\n    .elseif \\insert == 5\n    .byte 0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00\n    .endif')
    return '\n'.join(L)
yy=emit('yy',ya[0],ya[3],ya[1],ya[2])
tj=emit('tj',ta[0],ta[3],ta[1],ta[2])
pre='''    .globl \\name
    .type \\name, @function
    .p2align 4
\\name:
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
    jmp .L\\name\\()_%s
    .p2align 6
    .if \\offset
    .skip \\offset, 0x90
    .endif
'''
post='''.L\\name\\()_exit:
    add rsp, 0x38
    pop rbx
    pop r12
    pop r13
    pop r14
    pop r15
    pop rbp
    ret
    .size \\name, .-\\name
    .pushsection .rodata
.L\\name\\()_text:
    .asciz "\\name"
    .popsection
    .pushsection loops, "aw"
    .quad .L\\name\\()_text
    .quad \\name
    .popsection
.endm
'''
print('''# Both loops of `build object add 200k strn/uint`, byte for byte as the plain hand build of
# c4a36a5 has them (objadd-gen.py made the two macros from its tjson-bench), each started OFFSET
# bytes after a 64-byte boundary, where that build starts both at 0. INSERT puts four bytes where
# yyjson's loop reloads a flag from the stack and TJSON's has nothing: 1 one four-byte no-op,
# 2 four one-byte no-ops, 3 yyjson's load, 4 two two-byte no-ops, 5 one eight-byte no-op.
# For yyjson's loop the four bytes go before its load. objadd.c times every function listed in
# the section `loops`.
    .intel_syntax noprefix
    .text
.macro TJ name, offset, insert''')
print(pre%('%x'%ta[1]),end=''); print(tj); print(post)
print('.macro YY name, offset, insert')
print(pre%('%x'%ya[1]),end=''); print(yy); print(post)
for o in range(64):
    for i in range(6): print('TJ tj_%d_%02d, %d, %d'%(i,o,o,i))
    print('YY yy_0_%02d, %d, 0'%(o,o))
    print('YY yy_1_%02d, %d, 1'%(o,o))
