# DragBuild research (2026-12-02): static exe analysis helper, uses WiseCore/research/re/relib.py. Build 26983797.
import sys
sys.path.insert(0, '/home/wisedragoon/Git/dune-mods/WiseCore/research/re')
from relib import Image
img = Image()
cpp = {0x95a4380:'Action',0x95a5a80:'AddModule',0x95a6020:'Customize',0x95a6700:'FillHologram',0x95a6e80:'GetLastPlacedBy',
 0x95a7300:'MoveCancel',0x95a7780:'MovePickup',0x95a7cf0:'MovePlace',0x95a8240:'PickupPlaceable',0x95a91e0:'PlaceBuildable',
 0x95a96a0:'Remove',0x95a9ce0:'Repair',0x95aa100:'Replace',0x95aa8f0:'SpawnBuildable'}
def cpp_refs(fn):
    f = img.func_of(fn)
    if not f: return set()
    out=set()
    # walk whole function incl. chained parts: scan forward until next primary function start
    end = f[1]
    for ins in img.dis(f[0], end + 0x4000):
        if ins.address >= end and img.func_of(ins.address) and img.func_of(ins.address)[0] != f[0]: break
        if '[rip' in ins.op_str:
            try:
                d = int(ins.op_str.split('[rip')[1].split(']')[0].replace(' ', ''), 16)
                t = ins.address + ins.size + d
                if t in cpp: out.add(cpp[t])
            except Exception: pass
    return out
starts = [0x95a3f58,0x95a45f0,0x95a5c78,0x95a62f0,0x95a6780,0x95a6f08,0x95a7380,0x95a7940,0x95a7e40,0x95a8438,0x95a92f8,0x95a98f8,0x95a9d58,0x95aa1e8]
base = img.vtable(starts[0], 117)
for vt in starts:
    v = img.vtable(vt, 117)
    tags=set(); diffs=[]
    for i in range(117):
        if v[i] != base[i] or vt == starts[0]:
            if i >= 95:
                r = cpp_refs(v[i]); tags |= r
                diffs.append(f'{i}:{v[i]:#x}{"/"+"/".join(sorted(r)) if r else ""}')
    print(f'{vt:#x} tags={sorted(tags)}  {" ".join(diffs)}')
for want in (0x32652d0, 0x328a2d0, 0x327dd50):
    hit=[(hex(vt), i) for vt in starts for i,x in enumerate(img.vtable(vt,117)) if x==want]
    print(f'{want:#x} found in', hit)
