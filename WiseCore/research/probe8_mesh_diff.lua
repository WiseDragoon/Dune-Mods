-- WiseCore research: why some prop meshes draw in build previews and others don't. Compares every reflected scalar
-- property of a few static mesh assets (read-only; values through tostring only, no object getters on nulls).
-- Draws in a preview: the crate, the medium container (game placeables), SM_Env_Prop_Choam_Exchange_Console (used by
-- installed NBS items). Doesn't: SM_Env_Prop_Hark_Terminal_Comms02 (drew while NBS's ATM item used it, 2026-12-01),
-- SM_Env_Prop_Neut_Console_FactionTrainer.
local meshes = {
    crate = '/Game/Dune/Environment/Props/Neut/Crates/Meshes/SM_Env_Prop_Neut_Crate_Spice_01_A.SM_Env_Prop_Neut_Crate_Spice_01_A',
    exchange = '/Game/Dune/Environment/Props/Choam/Exchange_Console/Meshes/SM_Env_Prop_Choam_Exchange_Console.SM_Env_Prop_Choam_Exchange_Console',
    terminal = '/Game/Dune/Environment/Props/Hark/Terminals/Meshes/SM_Env_Prop_Hark_Terminal_Comms02.SM_Env_Prop_Hark_Terminal_Comms02',
    faction = '/Game/Dune/Environment/Props/Neut/Console/Meshes/SM_Env_Prop_Neut_Console_FactionTrainer.SM_Env_Prop_Neut_Console_FactionTrainer',
}
local order = { 'crate', 'exchange', 'terminal', 'faction' }
local objs = {}
for _, k in ipairs(order) do objs[k] = LoadAsset(meshes[k]) end
local fields = {}
local s = StaticFindObject('/Script/Engine.StaticMesh')
while valid(s) do
    s:ForEachProperty(function(p)
        local kind = p:GetClass():GetFName():ToString()
        if kind == 'BoolProperty' or kind == 'IntProperty' or kind == 'FloatProperty' or kind == 'ByteProperty'
            or kind == 'EnumProperty' or kind == 'DoubleProperty' then
            fields[#fields + 1] = p:GetFName():ToString()
        end
    end)
    local ok, sup = pcall(function() return s:GetSuperStruct() end)
    s = ok and sup or nil
end
print(string.format('%-40s %10s %10s %10s %10s', 'field', table.unpack(order)))
for _, f in ipairs(fields) do
    local vals, differ = {}, false
    for i, k in ipairs(order) do
        local ok, v = pcall(function() return objs[k][f] end)
        vals[i] = ok and tostring(v) or '?'
        if i > 1 and vals[i] ~= vals[1] then differ = true end
    end
    if differ then print(string.format('%-40s %10s %10s %10s %10s', f, table.unpack(vals))) end
end
for _, k in ipairs(order) do
    local m = objs[k]
    local n = {}
    for i = 0, 7 do
        local ok, mat = pcall(function() return m:GetMaterial(i) end)
        if ok and type(mat) == 'userdata' and valid(mat) then n[#n + 1] = fname(mat) end
    end
    print(string.format('%s: LODs %s, triangles %s, materials %s', k, tostring(m:GetNumLODs()), tostring(m:GetNumTriangles(0)), table.concat(n, ',')))
end
