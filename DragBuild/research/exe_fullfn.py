# DragBuild research (2026-12-02): static exe analysis helper, uses WiseCore/research/re/relib.py. Build 26983797.
import sys, numpy as np
sys.path.insert(0, '/home/wisedragoon/Git/dune-mods/WiseCore/research/re')
from relib import Image
img = Image()
known = {0x346d4d0:'TrySpawnBuilding',0x346e380:'TrySpawnPlaceable',0x3442b80:'ConsumeBuildable',0x343bb50:'CanPlaceBuildable',
 0x3439990:'CanFillHologram',0x325ae30:'IsOverMaxAllowedDistance',0x3457c70:'HasReqMatInInvImmediate',0x3456b00:'HasReqMatInInventory',
 0x32faac0:'BuildingCanBePlaced::Check',0x327b200:'TryPlaceBuildable',0x344b970:'GetAvailableResourcesForTemplateIds'}
def chunks(fn):
    out=[]
    for i in range(len(img.rf)):
        b = int(img.rf[i][0])
        if b < fn - 0x10 or b > fn + 0x200000: continue
        f = img.func_of(b)
        if f and f[0] == fn: out.append((b, int(img.rf[i][1])))
    return sorted(out)
def ascii_at(t):
    b = img.mem[t:t+120]; j = b.find(b'\0')
    if j > 3:
        try:
            s = b[:j].decode()
            if s.isprintable(): return s
        except Exception: pass
    return None
def show(fn, title):
    cs = chunks(fn)
    print(f'=== {title} {fn:#x} chunks={[(hex(a),b-a) for a,b in cs]}')
    for a, b in cs:
        for ins in img.dis(a, b):
            if ins.mnemonic == 'call' and ins.op_str.startswith('0x'):
                t = int(ins.op_str,16)
                if t in (0x5058e50,0xdd6ba0,0x50097b0,0x5009960,0x302b580,0x2bc7580,0x302b620): continue
                print(f'  {ins.address:#x} call {t:#x} {known.get(t,"")}')
            elif ins.mnemonic == 'call':
                print(f'  {ins.address:#x} call {ins.op_str}')
            elif '[rip' in ins.op_str:
                try:
                    d = int(ins.op_str.split('[rip')[1].split(']')[0].replace(' ', ''), 16)
                    t = ins.address + ins.size + d
                    s = ascii_at(t) or img.describe(t).strip()
                    if s and (s.isascii()): print(f'  {ins.address:#x} ref "{s[:100]}"')
                except Exception: pass
for a in sys.argv[1:]:
    fn, _, title = a.partition(':')
    show(int(fn,16), title)
