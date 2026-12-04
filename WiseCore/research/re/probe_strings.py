import sys, time
from relib import Image
img = Image()
t=time.time()
for s in sys.argv[1:]:
    for a in img.find_utf16(s):
        refs = img.rip_refs(a)
        print(f'string {s!r} @ {a:#x}: {len(refs)} refs')
        for r in refs:
            f = img.func_of(r)
            print(f'   ref {r:#x} in func {f[0]:#x}-{f[1]:#x}' if f else f'   ref {r:#x} (no pdata)')
print('t',time.time()-t, file=sys.stderr)
