#!/usr/bin/env python3
# usage: objiter-gen.py <tjson-bench of a hand build> <three addresses of yyjson's loop> <three of TJSON's> > objiter.S
# Writes objiter.S from the two loops of obj-iter in that binary. For each loop give, in hex, the
# address of its first block, the address it is entered at, and the address one past its last
# instruction.
import subprocess,sys,re
B=sys.argv[1]
ya=[int(x,16) for x in sys.argv[2:5]]; ta=[int(x,16) for x in sys.argv[5:8]]
def emit(lo,top,hi):
    out=subprocess.run(['objdump','-d','-M','intel','-w','--start-address=%#x'%lo,'--stop-address=%#x'%hi,B],capture_output=True,text=True).stdout
    recs=[]; targets={top}
    for l in out.splitlines():
        m=re.match(r'\s*([0-9a-f]+):\t((?:[0-9a-f]{2} )+)\s*\t?(.*)',l)
        if not m: continue
        a=int(m.group(1),16); b=bytes.fromhex(m.group(2).replace(' ','')); t=m.group(3).strip()
        tgt=None;kind=None
        if b[0]==0x0f and 0x80<=b[1]<=0x8f: kind='near'; tgt=a+len(b)+int.from_bytes(b[2:6],'little',signed=True)
        elif 0x70<=b[0]<=0x7f or b[0]==0xeb: kind='short'; tgt=a+len(b)+int.from_bytes(b[1:2],'little',signed=True)
        elif b[0]==0xe9: kind='jmp'; tgt=a+len(b)+int.from_bytes(b[1:5],'little',signed=True)
        elif b[0]==0xe8: raise SystemExit('call in region')
        if tgt is not None and lo<=tgt<hi: targets.add(tgt)
        recs.append((a,b,t,kind,tgt))
    L=[]
    for a,b,t,kind,tgt in recs:
        if a in targets: L.append('.L\\name\\()_%x:'%a)
        if kind is None:
            L.append('    .byte %s  # %s'%(','.join('0x%02x'%x for x in b),t.split('<')[0].strip()))
            continue
        lab='.L\\name\\()_%x'%tgt if lo<=tgt<hi else '.L\\name\\()_exit'
        if kind=='near': L+=['    .byte 0x0f,0x%02x'%b[1],'    .long %s - . - 4  # %s'%(lab,t.split()[0])]
        elif kind=='jmp': L+=['    .byte 0xe9','    .long %s - . - 4  # jmp'%lab]
        else: L+=['    .byte 0x%02x'%b[0],'    .byte %s - . - 1  # %s'%(lab,t.split()[0])]
    return '\n'.join(L)
pre='''    .globl \\name
    .type \\name, @function
    .p2align 4
\\name:
    mov r8, rsi
    mov rsi, rdi
    xor ecx, ecx
    xor r9d, r9d
    jmp .L\\name\\()_%x
    .p2align 6
    .if \\offset
    .skip \\offset, 0x90
    .endif
'''
post='''.L\\name\\()_exit:
    mov rax, rcx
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
print('''# Both loops of `obj-iter mut_obj_iter`, byte for byte as the plain hand build of c4a36a5 has
# them (objiter-gen.py made the two macros from its tjson-bench), each started OFFSET bytes after
# a 64-byte boundary, where that build starts yyjson's at 32 and TJSON's at 16. A function takes
# the object and how many times to walk it and returns the sum of its values; it is named for its
# loop and OFFSET. objiter.c times every function listed in the section `loops`; clock_chain is
# twelve cycles of the processor's clock a pass.
    .intel_syntax noprefix
    .text
.macro YY name, offset''')
print(pre%ya[1],end=''); print(emit(*ya)); print(post)
print('.macro TJ name, offset')
print(pre%ta[1],end=''); print(emit(*ta)); print(post)
for o in range(64):
    print('YY yy_%02d, %d'%(o,o))
    print('TJ tj_%02d, %d'%(o,o))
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
