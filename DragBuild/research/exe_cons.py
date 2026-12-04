# DragBuild research (2026-12-02): static exe analysis helper, uses WiseCore/research/re/relib.py. Build 26983797.
import sys
sys.path.insert(0, '/home/wisedragoon/Git/dune-mods/WiseCore/research/re')
from relib import Image
img = Image()
names = {0x346d4d0:'TrySpawnBuilding',0x346e380:'TrySpawnPlaceable',0x327b200:'TryPlaceBuildable',0x32652d0:'PlaceBuildable::Execute',
 0x328a2d0:'PlaceBuildable::ValidateInternal',0x327dd50:'Action::Validate(base)',0x3267a70:'SpawnBuildable::Execute',0x32903b0:'SpawnBuildable::ValidateInternal',
 0x343bb50:'CanPlaceBuildable',0x3439990:'CanFillHologram',0x325ae30:'IsOverMaxAllowedDistance',0x3263180:'FillHologram::Execute',0x32faac0:'BuildingCanBePlaced::Check'}
for label, s in (('Consume buildable',0x95fa170),('Return placement cost',0x95f87b0),('Placed',0x95f8900),('Has {0}. Needs',0x95f8880)):
    refs = img.rip_refs(s)
    fns = sorted(set(img.func_of(r)[0] for r in refs if img.func_of(r)))
    print(f'"{label}" refs in', [hex(f) for f in fns])
    for f in fns:
        cs = sorted(set(img.func_of(a)[0] for a,k in img.callers(f) if img.func_of(a)))
        print(f'   {f:#x} callers:', [hex(c)+('('+names[c]+')' if c in names else '') for c in cs][:12])
        for c in cs[:6]:
            cc = sorted(set(img.func_of(a)[0] for a,k in img.callers(c) if img.func_of(a)))
            print(f'      {c:#x} callers:', [hex(x)+('('+names[x]+')' if x in names else '') for x in cc][:12])
