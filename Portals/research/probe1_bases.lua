-- Portals research probe 1 (DevBridge, READS ONLY): which placeable rows could be the base of the portal console, the
-- pillar and the arc.   tools/bridge.sh Portals/research/probe1_bases.lua
--  A) rows with a power draw (m_PowerConsumption > 0): the console must draw 500 and keep a storage;
--  B) rows whose name says column/pillar/beam/arch/gate/portal (decoration pieces a pillar or an arc could be built on);
--  C) classes whose name has "Power" (how the game says "no power"), with their parents.
-- Nothing is written, nothing is called on the world: it only walks the placeable table and the class list.
local dt = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData')
if not (dt and dt:IsValid()) then return 'CDT_PlaceableData not found' end
local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
local function num(f) local ok, v = pcall(f) if ok and type(v) == 'number' then return v end end
local function str(f) local ok, v = pcall(f) if ok and v ~= nil then return tostring(v) end end
local A, B = {}, {}
dt:ForEachRow(function(name, row)
    name = tostring(name)
    local power = num(function() return row.m_PowerConsumption end)
    local count = num(function() return row.m_InventoryMaxItemCount end)
    local volume = num(function() return row.m_InventoryMaxItemVolume end)
    local cls = str(function() return ksl:Conv_SoftClassReferenceToString(row.m_Placeable):ToString() end) or '?'
    local title = str(function() return row.m_DisplayName:ToString() end) or '?'
    local line = string.format('%-44s power=%-6s items=%-5s vol=%-6s "%s"  %s', name, tostring(power), tostring(count),
        tostring(volume), title, cls:match('[^/]+$') or cls)
    if power and power > 0 then A[#A + 1] = line end
    local low = name:lower()
    if low:find('column', 1, true) or low:find('pillar', 1, true) or low:find('beam', 1, true)
        or low:find('arch', 1, true) or low:find('gate', 1, true) or low:find('portal', 1, true) then
        B[#B + 1] = line
    end
end)
table.sort(A) table.sort(B)
print('== A) rows with a power draw: ' .. #A)
for _, l in ipairs(A) do print(l) end
print('== B) column / pillar / beam / arch / gate / portal rows: ' .. #B)
for _, l in ipairs(B) do print(l) end
print('== C) classes with Power in the name')
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local C = {}
for _, c in ipairs(FindObjects(0, 'Class', nil, 0, 0, true) or {}) do
    if valid(c) then -- IsValid() before any method call: a null UObject crashes UE4SS and pcall does not catch it
        local ok, n = pcall(function() return c:GetFullName() end)
        if ok and n:find('DuneSandbox', 1, true) and n:lower():find('power', 1, true) then
            local okSup, sup = pcall(function() return c:GetSuperStruct() end)
            local supName = '?'
            if okSup and valid(sup) then supName = str(function() return sup:GetFName():ToString() end) or '?' end
            C[#C + 1] = n:gsub('^Class ', '') .. '  < ' .. supName
        end
    end
end
table.sort(C)
for _, l in ipairs(C) do print(l) end
return string.format('%d powered rows, %d column-ish rows, %d power classes', #A, #B, #C)
