-- Portals research probe 11 (DevBridge, READS ONLY): the fields of a placeable row (CDT_PlaceableData) that could decide where
-- it may stand (a Small Storage Container breaks when built in mid-air, the user, 2026-12-11). Prints, for each named row, the
-- plain fields of the row struct (own level; GetSuperStruct is never called on a RowStruct) and the base struct's.
--   tools/bridge.sh Portals/research/probe11_placeable_fields.lua
-- RULE: IsValid() before any method call.
local ROWS = { 'SpiceSilo_Placeable', 'Choam_PentashieldSurfaceHorizontal_Placeable', 'Choam_PentashieldSurfaceVertical_Placeable' }
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function kindOf(p) return try(function() return p:GetClass():GetFName():ToString() end) or '?' end
local function plain(row, p)
    local kind, name = kindOf(p), fname(p)
    if kind:find('Array', 1, true) or kind:find('Map', 1, true) or kind:find('Set', 1, true) then
        local n = try(function() return #row[name] end)
        return kind .. (n and (' x' .. n) or '')
    end
    local v = try(function() return row[name] end)
    if type(v) == 'number' or type(v) == 'boolean' or type(v) == 'string' then return tostring(v) end
    if valid(v) then return '<object ' .. (try(function() return v:GetFullName() end) or '?') .. '>' end
    if type(v) == 'userdata' then
        local s = try(function() return v:ToString() end)
        if type(s) == 'string' then return '"' .. s .. '"' end
        local n = try(function() return v.Name:ToString() end)
        if type(n) == 'string' then return '"' .. n .. '"' end
    end
    return kind
end
local dt = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData')
if not valid(dt) then return 'no CDT_PlaceableData' end
print('row struct: ' .. fname(dt.RowStruct))
for _, name in ipairs(ROWS) do
    local row = try(function() return dt:FindRow(name) end)
    print('-- ' .. name .. (row and '' or '  (no such row)'))
    if row then
        pcall(function() dt.RowStruct:ForEachProperty(function(p) print(string.format('   %-46s %-22s %s', fname(p), kindOf(p), plain(row, p))) end) end)
    end
end
return 'done'
