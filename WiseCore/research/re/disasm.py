import sys
from relib import Image
img = Image()
# usage: dis.py RVA [count]   or dis.py RVA-END
for a in sys.argv[1:]:
    if '-' in a:
        s, e = (int(x, 16) for x in a.split('-')); cnt = None
    elif ':' in a:
        s, c = a.split(':'); s = int(s, 16); e = None; cnt = int(c)
    else:
        s = int(a, 16); e = None; cnt = 60
    f = img.func_of(s)
    print(f'== {s:#x} (pdata func {f[0]:#x}-{f[1]:#x})' if f else f'== {s:#x}')
    for ins in img.dis(s, e if e else s + 0x3000, cnt):
        print(img.fmt(ins))
