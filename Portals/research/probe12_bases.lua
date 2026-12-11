-- Portals research probe 12 (DevBridge, READS ONLY): which placeable rows could be a pillar's or arc's base, one that can stand
-- in mid-air on top of another piece (the user, 2026-12-11: a Small Storage Container based piece "breaks" mid-air).
--   tools/bridge.sh Portals/research/probe12_bases.lua
-- One line per row: socket-only, ignores terrain overlap, forced auto-align, placement normal, power, inventory cells, class.
-- RULE: IsValid() before any method call.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local dt = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData')
local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
if not (valid(dt) and valid(ksl)) then return 'no table' end
local n, socket, ignore = 0, 0, 0
dt:ForEachRow(function(name, row)
    n = n + 1
    local must = try(function() return row.m_bMustBeAttachedToSocket end)
    local ign = try(function() return row.m_bIgnoreTerrainOverlap end)
    if must then socket = socket + 1 end
    if ign then ignore = ign and ignore + 1 or ignore end
    local nv = try(function() local v = row.m_PlaceableNormal return string.format('%.0f,%.0f,%.0f', v.X, v.Y, v.Z) end) or '?'
    local cls = try(function() return ksl:Conv_SoftClassReferenceToString(row.m_Placeable):ToString():match('[^/.]+$') end) or '?'
    print(string.format('%-52s sock=%-5s ign=%-5s auto=%-5s normal=%-9s pw=%-4s items=%-4s %s', tostring(name), tostring(must), tostring(ign),
        tostring(try(function() return row.m_bForceAutoAlign end)), nv, tostring(try(function() return row.m_PowerConsumption end)),
        tostring(try(function() return row.m_InventoryMaxItemCount end)), cls))
end)
return string.format('%d rows, %d socket-only, %d ignore terrain overlap', n, socket, ignore)
