import sys
from relib import Image
img = Image()
a = int(sys.argv[1], 16); b = int(sys.argv[2], 16)
lo, hi = int(sys.argv[3]), int(sys.argv[4])
va, vb = img.vtable(a, hi + 1), img.vtable(b, hi + 1)
for i in range(lo, hi + 1):
    def short(f):
        if not (0 < f < img.secs['.text'][0] + img.secs['.text'][1]): return '(not code)'
        ins = img.dis(f, f + 64, 4)
        return ' | '.join(f'{x.mnemonic} {x.op_str}' for x in ins)[:110]
    mark = '  ' if va[i] == vb[i] else '**'
    print(f'{mark}{i:3} {va[i]:#09x} {vb[i]:#09x}  {short(va[i])}')
    if va[i] != vb[i]: print(f'{"":17} {short(vb[i])}')
