import gdb, re, os
# usage: gdb -q -batch -x trace.py --args <bench> <dir> <seconds> <group>  with TRACE_AT=<hex offset in the binary>, TRACE_SKIP, TRACE_N, TRACE_OUT
at = int(os.environ['TRACE_AT'], 16); skip = int(os.environ.get('TRACE_SKIP', '20000')); n = int(os.environ.get('TRACE_N', '6000'))
out = open(os.environ['TRACE_OUT'], 'w')
gdb.execute('set pagination off'); gdb.execute('set disassembly-flavor intel'); gdb.execute('set confirm off')
gdb.execute('starti')
base = None
for l in gdb.execute('info proc mappings', to_string=True).split('\n'):
    p = l.split()
    if len(p) >= 5 and p[-1].endswith('tjson-bench'):
        base = int(p[0], 16); break
gdb.execute('break *%d' % (base + at))
gdb.execute('ignore 1 %d' % skip)
gdb.execute('continue')
arch = gdb.selected_frame().architecture()
for i in range(n):
    pc = int(gdb.parse_and_eval('$pc'))
    ins = arch.disassemble(pc)[0]['asm']
    out.write('%x\t%s\n' % (pc - base, ins))
    gdb.execute('stepi', to_string=True)
out.close()
gdb.execute('kill')
