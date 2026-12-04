"""Re-resolve the UDataTable / UCompositeDataTable functions used by WiseCore from the exe alone.

Rerun after every game patch:
    python3 anchors.py            (or DUNE_EXE=/path/to/exe python3 anchors.py)

Only static reading of the exe; nothing is executed. Every step prints what it found and
fails loudly (AssertionError) when an anchor is no longer unique, so a patch that moves
things is noticed instead of silently producing a wrong RVA.
"""
import re
from capstone import Cs, CS_ARCH_X86, CS_MODE_64
from relib import Image

img = Image()
md = Cs(CS_ARCH_X86, CS_MODE_64)
md.detail = True
TEXT_B, TEXT_S = img.secs['.text']


def one(lst, what):
    assert len(lst) == 1, f'{what}: expected exactly 1, got {len(lst)}: {[hex(x) for x in lst]}'
    return lst[0]


def func_with_string(s):
    addrs = img.find_utf16(s)
    refs = [r for a in addrs for r in img.rip_refs(a)]
    funcs = sorted({img.func_of(r)[0] for r in refs})
    return one(funcs, f'functions referencing u"{s}"'), refs


def sole_caller(f, kind='call'):
    cs = [p for p, k in img.callers(f) if k == kind]
    return one(sorted({img.func_of(p)[0] for p in cs}), f'direct {kind}ers of {f:#x}'), cs


def vtables_containing(f):
    return img.qword_refs(img.base + f)


def pattern(start, nbytes=32):
    """Bytes of the first instructions of a function, with rip-relative displacements and
    rel32 branch targets wildcarded ('??'). Returns (pattern string, regex)."""
    out, rx = [], b''
    for ins in md.disasm(img.mem[start:start + nbytes + 16], start):
        if ins.address - start >= nbytes:
            break
        raw = list(ins.bytes)
        mask = [False] * len(raw)
        if ins.disp_size and ('rip' in ins.op_str):
            for i in range(ins.disp_offset, ins.disp_offset + ins.disp_size):
                mask[i] = True
        if ins.mnemonic in ('call', 'jmp') or ins.mnemonic.startswith('j'):
            if ins.imm_size == 4:
                for i in range(ins.imm_offset, ins.imm_offset + 4):
                    mask[i] = True
        for b, m in zip(raw, mask):
            out.append('??' if m else f'{b:02X}')
            rx += b'.' if m else re.escape(bytes([b]))
    return ' '.join(out), re.compile(rx, re.DOTALL)


def pattern_hits(rx):
    seg = img.mem[TEXT_B:TEXT_B + TEXT_S]
    return [TEXT_B + m.start() for m in rx.finditer(seg)]


R = {}
# --- A. JSON import ------------------------------------------------------------------
R['FDataTableImporterJSON::ReadTable'], _ = func_with_string('No RowStruct specified.')
f2, _ = func_with_string('Input data is empty.')
assert f2 == R['FDataTableImporterJSON::ReadTable']
R['FDataTableImporterJSON::ReadRow'], _ = func_with_string("Row '%d' missing key field '%s'.")
R['UDataTable::CreateTableFromJSONString'], _ = sole_caller(R['FDataTableImporterJSON::ReadTable'])

# --- B. Composite rebuild ----------------------------------------------------------
R['UCompositeDataTable::UpdateCachedRowMap'], _ = func_with_string('ParentsIncludesOtherRowStructError')
R['UCompositeDataTable::OnParentTablesUpdated'], _ = sole_caller(R['UCompositeDataTable::UpdateCachedRowMap'])

# --- vtables (offline): every vtable with CreateTableFromJSONString at slot 107 -------
cj = R['UDataTable::CreateTableFromJSONString']
SLOT_CJ = 107
vts = [q - 8 * SLOT_CJ for q in vtables_containing(cj)]
print('vtables holding CreateTableFromJSONString (slot 107 assumed):', [hex(v) for v in vts])
# composite vtable: slot 105 == slot 106 == empty stub, slot 104 tail-jumps to another slot-104
comp = []
for v in vts:
    s = img.vtable(v, 108)
    if s[105] == s[106] and img.mem[s[105]] in (0xC2, 0xC3):
        comp.append(v)
vt_comp = one(comp, 'composite vtables')
s_c = img.vtable(vt_comp, 108)
# UDataTable::EmptyTable = target of the tail jmp in composite EmptyTable
ins = list(img.dis(s_c[104], s_c[104] + 0x60))
jmps = [int(i.op_str, 16) for i in ins if i.mnemonic == 'jmp' and i.op_str.startswith('0x')]
R['UCompositeDataTable::EmptyTable (slot 104)'] = s_c[104]
R['UDataTable::EmptyTable (slot 104)'] = jmps[-1]
plain = [v for v in vts if img.vtable(v, 108)[104] == jmps[-1]]
print('vtables whose slot 104 is UDataTable::EmptyTable:', [hex(v) for v in plain])
vt_dt = 0x900f700 if 0x900f700 in plain else plain[0]
s_d = img.vtable(vt_dt, 108)
R['UDataTable vtable'] = vt_dt
R['UCompositeDataTable vtable'] = vt_comp
R['UDataTable::AddRowInternal (slot 99)'] = s_d[99]
R['UDataTable::RemoveRowInternal (slot 100)'] = s_d[100]
R['UDataTable::RemoveRow (slot 105)'] = s_d[105]
R['UDataTable::AddRow (slot 106)'] = s_d[106]
R['empty stub (composite slots 105/106)'] = s_c[105]
R['UCompositeDataTable::PostLoad (slot 25)'] = s_c[25]
R['UCompositeDataTable::Serialize(FArchive&) (slot 31)'] = s_c[31]
R['UCompositeDataTable::GetPreloadDependencies (slot 46)'] = s_c[46]
assert s_d[SLOT_CJ] == cj and s_c[SLOT_CJ] == cj

# cross-checks -------------------------------------------------------------------------
# Composite Serialize (slot 31) must call OnParentTablesUpdated(this, 1)
calls31 = [int(i.op_str, 16) for i in img.dis(s_c[31], s_c[31] + 0x100) if i.mnemonic == 'call' and i.op_str.startswith('0x')]
assert R['UCompositeDataTable::OnParentTablesUpdated'] in calls31, 'slot 31 does not call OnParentTablesUpdated'
# UpdateCachedRowMap must call UDataTable::EmptyTable (Super::EmptyTable) and UDataTable::AddRow
callsU = [int(i.op_str, 16) for i in img.dis(R['UCompositeDataTable::UpdateCachedRowMap'], R['UCompositeDataTable::UpdateCachedRowMap'] + 0xb00)
          if i.mnemonic == 'call' and i.op_str.startswith('0x')]
assert R['UDataTable::EmptyTable (slot 104)'] in callsU and R['UDataTable::AddRow (slot 106)'] in callsU
# GetRowMap slots return this+RowMapOffset
gm = list(img.dis(s_d[98], s_d[98] + 8, 2))
print('GetRowMap (slot 98):', '; '.join(f'{i.mnemonic} {i.op_str}' for i in gm))

print()
print(f'{"function":55} {"RVA":>10}   pattern (first bytes, ?? = relocated) -> hits in .text')
for k, v in R.items():
    if 'vtable' in k:
        print(f'{k:55} {v:#010x}')
        continue
    fend = img.func_of(v)[1] if img.func_of(v) else v + 64
    for n in (24, 32, 48, 64, 96):
        p, rx = pattern(v, min(n, fend - v))
        h = pattern_hits(rx)
        if len(h) == 1 or n >= fend - v:
            break
    print(f'{k:55} {v:#010x}   {p}  -> {len(h)} hit(s)')
