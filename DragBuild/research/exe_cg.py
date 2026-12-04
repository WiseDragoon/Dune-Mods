# DragBuild research (2026-12-02): static exe analysis helper, uses WiseCore/research/re/relib.py. Build 26983797.
import sys
sys.path.insert(0, '/home/wisedragoon/Git/dune-mods/WiseCore/research/re')
from relib import Image
img = Image()
names = {0x3455f50:'HasRequiredMaterials',0x3456b00:'HasRequiredMaterialsInInventory',0x3457c70:'HasReqMatInInvImmediate',
 0x3458300:'HasReqMatInInvImmediate#2',0x344b970:'GetAvailableResourcesForTemplateIds',0x346d4d0:'TrySpawnBuilding',
 0x346e380:'TrySpawnPlaceable',0x327b200:'TryPlaceBuildable',0x32652d0:'PlaceBuildable::Execute',0x328a2d0:'PlaceBuildable::ValidateInternal',
 0x327dd50:'Action::Validate(base)',0x3267a70:'SpawnBuildable::Execute',0x32903b0:'SpawnBuildable::ValidateInternal',
 0x343bb50:'CanPlaceBuildable',0x3439990:'CanFillHologram',0x325ae30:'IsOverMaxAllowedDistance',0x3263180:'FillHologram::Execute',0x3285cb0:'FillHologram::ValidateInternal'}
memo = {}
def callers_fn(t):
    if t in memo: return memo[t]
    r = sorted(set(img.func_of(a)[0] for a, k in img.callers(t) if img.func_of(a)))
    memo[t] = r; return r
def up(t, depth, seen, indent=''):
    for c in callers_fn(t):
        tag = names.get(c, '')
        print(f'{indent}<- {c:#x} {tag}')
        if c not in seen and depth > 1 and not tag.startswith(('PlaceBuildable','SpawnBuildable','FillHologram','Action::')):
            seen.add(c); up(c, depth-1, seen, indent + '   ')
for t in (0x3456b00, 0x3457c70, 0x3458300):
    print(f'== {names[t]} {t:#x}')
    up(t, 4, set())
