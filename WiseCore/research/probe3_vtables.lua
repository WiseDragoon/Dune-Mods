-- WiseCore research: the vtables of a CompositeDataTable and a plain DataTable (NativeRead, guarded). Read-only.
local function u64(s, i) local v = string.unpack('<I8', s, i) return v end
local function vt(path)
    local o = StaticFindObject(path)
    local a = o:GetAddress()
    local vptr = u64(NativeRead(a, 8), 1)
    local raw = NativeRead(vptr, 8 * 120)
    local slots = {}
    for i = 0, 119 do slots[i] = u64(raw, 1 + 8 * i) end
    return a, vptr, slots
end
local ca, cv, cs = vt('/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData')
local da, dv, ds = vt('/Game/Dune/Systems/Building/Data/PlaceableData/DT_PlaceableData_Decoration.DT_PlaceableData_Decoration')
local base = 0x140000000
print(string.format('composite obj %x vtable %x (rva %x); datatable obj %x vtable %x (rva %x)', ca, cv, cv - base, da, dv, dv - base))
for i = 0, 119 do
    print(string.format('%3d  %s  cdt %x  dt %x', i, cs[i] == ds[i] and '  ' or '!=', cs[i] - base, ds[i] - base))
end
-- RowMap: UDataTable's unreflected TMap sits after the reflected members; dump the object's first 0x120 bytes
local raw = NativeRead(ca, 0x120)
local hex = {}
for i = 1, #raw, 8 do hex[#hex + 1] = string.format('+%03x %016x', i - 1, u64(raw, i)) end
print(table.concat(hex, '\n'))
