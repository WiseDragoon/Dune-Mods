import sys
from relib import Image
img = Image()
for a in sys.argv[1:]:
    t = int(a, 16)
    cs = img.callers(t)
    print(f'{t:#x}: {len(cs)} direct call/jmp sites')
    for p, k in cs[:40]:
        f = img.func_of(p)
        print(f'   {k} at {p:#x} in {f[0]:#x}' if f else f'   {k} at {p:#x}')
    va = img.base + t
    q = img.qword_refs(va)
    if q: print('   qword refs in .rdata:', [hex(x) for x in q[:20]])
