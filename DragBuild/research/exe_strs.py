# DragBuild research (2026-12-02): static exe analysis helper, uses WiseCore/research/re/relib.py. Build 26983797.
import re, sys
sys.path.insert(0, '.')
from relib import Image
img = Image()
mem = img.mem
kw = [b'PlaceBuildable', b'SpawnBuildable', b'FillHologram', b'MaxAllowedDistance', b'BuildRange',
      b'RequiredMaterials', b'NotEnough', b'NOT_ENOUGH', b'InsufficientResources', b'PlacementCost',
      b'BuildAndFill', b'ClientPredicted', b'BuildingSystemAction', b'IgnoreMaxAllowed', b'TooFar', b'TOO_FAR',
      b'BUILD_', b'BUILDING_FAIL', b'CanAfford', b'HasRequiredMaterials']
found = {}
# ascii
for m in re.finditer(rb'[\x20-\x7e]{6,200}\x00', mem):
    s = m.group()[:-1]
    if any(k.lower() in s.lower() for k in kw):
        found.setdefault(('a', s.decode()), []).append(m.start())
# utf16
for m in re.finditer(rb'(?:[\x20-\x7e]\x00){6,200}\x00\x00', mem):
    if m.start() % 2: continue
    s = m.group()[:-2].decode('utf-16-le')
    if any(k.decode().lower() in s.lower() for k in kw):
        found.setdefault(('u', s), []).append(m.start())
for (t, s), offs in sorted(found.items(), key=lambda x: x[0][1]):
    print(t, hex(offs[0]), len(offs), s[:180])
