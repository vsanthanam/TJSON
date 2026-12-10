#!/usr/bin/env python3
# usage: objadd-gen.py <tjson-bench of a hand build> <five addresses of yyjson's loop> <five of TJSON's> > objadd.S
# Writes objadd.S from the two loops of build object add in that binary. For each loop give, in
# hex, the address of its first block, the address its pass starts at, the address of the
# instruction the four bytes go after, the address one past its last instruction, and the address
# of the first of the five checks that follow the second value.
import subprocess,sys,re
B=sys.argv[1]
ya=[int(x,16) for x in sys.argv[2:7]]; ta=[int(x,16) for x in sys.argv[7:12]]
def region(lo,hi):
    out=subprocess.run(['objdump','-d','-M','intel','-w','--start-address=%#x'%lo,'--stop-address=%#x'%hi,B],capture_output=True,text=True).stdout
    ins=[]
    for l in out.splitlines():
        m=re.match(r'\s*([0-9a-f]+):\t((?:[0-9a-f]{2} )+)\s*\t?(.*)',l)
        if m: ins.append((int(m.group(1),16),bytes.fromhex(m.group(2).replace(' ','')),m.group(3).strip()))
    return ins
NOP={1:'90',2:'6690',3:'0f1f00',4:'0f1f4000',5:'0f1f440000',6:'660f1f440000',7:'0f1f8000000000',8:'0f1f840000000000',9:'660f1f840000000000'}
def nop(n):
    b=bytes.fromhex(NOP[min(n,9)]) if n<=9 else b'\x66'*(n-10)+bytes.fromhex('662e0f1f840000000000')
    return '    .byte '+','.join('0x%02x'%x for x in b)
def emit(name,lo,hi,top,insert_after,checks):
    ins=region(lo,hi)
    targets={top}
    recs=[]
    for a,b,t in ins:
        tgt=None;kind=None
        if b[0]==0x0f and 0x80<=b[1]<=0x8f: kind='near'; tgt=a+len(b)+int.from_bytes(b[2:6],'little',signed=True)
        elif 0x70<=b[0]<=0x7f or b[0]==0xeb: kind='short'; tgt=a+len(b)+int.from_bytes(b[1:2],'little',signed=True)
        elif b[0]==0xe9: kind='jmp'; tgt=a+len(b)+int.from_bytes(b[1:5],'little',signed=True)
        elif b[0]==0xe8: raise SystemExit('call in region')
        if tgt is not None and lo<=tgt<hi: targets.add(tgt)
        recs.append((a,b,t,kind,tgt))
    def one(a,b,t,kind,tgt):
        hexb=','.join('0x%02x'%x for x in b)
        if kind is None: return ['    .byte %s  # %s'%(hexb,t.split('<')[0].strip())]
        lab='.L\\name\\()_%x'%tgt if lo<=tgt<hi else '.L\\name\\()_exit'
        if kind=='near': return ['    .byte 0x0f,0x%02x'%b[1],'    .long %s - . - 4  # %s'%(lab,t.split()[0])]
        if kind=='jmp': return ['    .byte 0xe9','    .long %s - . - 4  # jmp'%lab]
        if not (lo<=tgt<hi): raise SystemExit('short jump out of region at %x'%a)
        return ['    .byte 0x%02x'%b[0],'    .byte %s - . - 1  # %s'%(lab,t.split()[0])]
    def thinned(i):
        a,b,t,kind,tgt=recs[i]
        if kind not in ('near','short') or b[0]==0xeb: return False
        if i+1<len(recs) and recs[i+1][0]==top: return False
        return not (lo<=tgt<hi and tgt==lo)
    L=[]; i=0
    while i<len(recs):
        a,b,t,kind,tgt=recs[i]
        if a in targets: L.append('.L\\name\\()_%x:'%a)
        pair=i+1<len(recs) and kind is None and t.split()[0] in ('test','cmp') and thinned(i+1) and recs[i+1][0] not in targets
        if pair or thinned(i):
            group=recs[i:i+2] if pair else recs[i:i+1]
            level=1 if group[-1][0]>=checks else 2
            L.append('    .if \\thin >= %d'%level); L.append(nop(sum(len(g[1]) for g in group))); L.append('    .else')
            for g in group: L+=one(*g)
            L.append('    .endif')
            last=group[-1][0]; i+=len(group)
        else:
            L+=one(a,b,t,kind,tgt); last=a; i+=1
        if last==insert_after:
            L.append('    .if \\insert == 1\n    .byte 0x0f,0x1f,0x40,0x00\n    .elseif \\insert == 2\n    .byte 0x90,0x90,0x90,0x90\n    .elseif \\insert == 3\n    .byte 0x0f,0xb6,0x7d,0xd7\n    .elseif \\insert == 4\n    .byte 0x66,0x90,0x66,0x90\n    .elseif \\insert == 5\n    .byte 0x0f,0x1f,0x84,0x00,0x00,0x00,0x00,0x00\n    .endif')
    return '\n'.join(L)
yy=emit('yy',ya[0],ya[3],ya[1],ya[2],ya[4])
tj=emit('tj',ta[0],ta[3],ta[1],ta[2],ta[4])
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
.macro TJ name, offset, insert, thin''')
print(pre%('%x'%ta[1]),end=''); print(tj); print(post)
print('.macro YY name, offset, insert, thin')
print(pre%('%x'%ya[1]),end=''); print(yy); print(post)
for o in range(64):
    for i,t in ((0,0),(1,0),(2,0),(3,0),(0,1),(0,2)): print('TJ tj_%d%d_%02d, %d, %d, %d'%(i,t,o,o,i,t))
    for i,t in ((0,0),(0,1),(0,2)): print('YY yy_%d%d_%02d, %d, %d, %d'%(i,t,o,o,i,t))
print('''    .globl clock_chain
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
    .size clock_chain, .-clock_chain''')
