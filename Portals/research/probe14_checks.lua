-- Portals research probe 14 (DevBridge, READS ONLY): the placement checks (m_CanBePlacedFunctions) of the test pieces' rows and of
-- a few others, and where "not enough support" can come from.   tools/bridge.sh Portals/research/probe14_checks.lua
-- RULE: IsValid() before any method call.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local pt = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData')
local bt = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_BuildingData.CDT_BuildingData')
local function checks(dt, name)
    local row = valid(dt) and try(function() return dt:FindRow(name) end)
    if not row then print(string.format('%-46s (no row)', name)) return end
    local list = try(function() return row.m_CanBePlacedFunctions end)
    local names = {}
    for i = 1, (try(function() return #list end) or 0) do
        local e = try(function() return list[i] end)
        names[#names + 1] = (valid(e) and fname(e)) or tostring(e)
    end
    print(string.format('%-46s %s', name, table.concat(names, ', ')))
end
print('== placeable rows')
for _, n in ipairs({ 'WC_PortalTestChest', 'WC_PortalTestTable', 'WC_PortalTestPot', 'SpiceSilo_Placeable', 'Table', 'PlantPot_S_Placeable',
    'Neut_FloorLamp_1_Player_Placeable', 'Choam_PentashieldSurfaceHorizontal_Placeable', 'Gate_M_SquishUp_Placeable', 'Banner_Atreides_Placeable' }) do checks(pt, n) end
print('== building rows')
for _, n in ipairs({ 'Atreides_Outpost_Column', 'Atreides_Outpost_Column_Corner', 'Watershippers_Arch_01' }) do checks(bt, n) end
-- every distinct check class across both tables, with how many rows use it
local seen, order = {}, {}
local function scan(dt)
    if not valid(dt) then return end
    dt:ForEachRow(function(_, row)
        local list = try(function() return row.m_CanBePlacedFunctions end)
        for i = 1, (try(function() return #list end) or 0) do
            local e = try(function() return list[i] end)
            local n = valid(e) and fname(e) or '?'
            if not seen[n] then seen[n] = 0 order[#order + 1] = n end
            seen[n] = seen[n] + 1
        end
    end)
end
scan(pt) scan(bt)
print('== every check class')
for _, n in ipairs(order) do print(string.format('  %-52s %d rows', n, seen[n])) end
return 'done'
