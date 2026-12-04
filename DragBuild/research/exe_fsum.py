# DragBuild research (2026-12-02): static exe analysis helper, uses WiseCore/research/re/relib.py. Build 26983797.
import sys
sys.path.insert(0, '/home/wisedragoon/Git/dune-mods/WiseCore/research/re')
from relib import Image
img = Image()
known = {0x327b200:'TryPlaceBuildable', 0x325ae30:'IsOverMaxAllowedDistance', 0x343bb50:'CanPlaceBuildable',
 0x3439990:'CanFillHologram', 0x3455f50:'HasRequiredMaterials', 0x3456b00:'HasRequiredMaterialsInInventory',
 0x3457c70:'HasRequiredMaterialsInInventoryImmediate', 0x3458300:'HasRequiredMaterialsInInventoryImmediate#2',
 0x344b970:'GetAvailableResourcesForTemplateIds', 0x346d4d0:'ServerSpawnBuildable_Impl?', 0x346e380:'ServerSpawnBuildable_Impl?#2',
 0x3267a70:'SpawnBuildable.cpp fn A', 0x32903b0:'SpawnBuildable.cpp fn B', 0x3263180:'FillHologram.cpp fn A', 0x3285cb0:'FillHologram.cpp fn B',
 0x328a2d0:'PlaceBuildable.cpp fn B', 0x327dd50:'Action.cpp fn B'}
def ascii_at(t):
    b = img.mem[t:t+100]
    j = b.find(b'\0')
    if j > 3:
        try:
            s = b[:j].decode()
            if s.isprintable(): return s
        except Exception: pass
    return None
def summary(start, title=None):
    f = img.func_of(start)
    print(f'=== {title or known.get(start, hex(start))} {start:#x}..{f[1]:#x} ({f[1]-start} bytes)')
    for ins in img.dis(start, f[1]):
        line = None
        if ins.mnemonic == 'call':
            op = ins.op_str
            if op.startswith('0x'):
                t = int(op, 16); line = f'  {ins.address:#x} call {t:#x} {known.get(t, "")}'
            else:
                line = f'  {ins.address:#x} call {op}'
        elif '[rip' in ins.op_str:
            try:
                d = int(ins.op_str.split('[rip')[1].split(']')[0].replace(' ', ''), 16)
                t = ins.address + ins.size + d
                s = img.describe(t).strip() or (('a"' + ascii_at(t) + '"') if ascii_at(t) else '')
                if s: line = f'  {ins.address:#x} {ins.mnemonic} ref {t:#x} {s[:110]}'
            except Exception: pass
        if line: print(line)
for a in sys.argv[1:]:
    summary(int(a, 16))
