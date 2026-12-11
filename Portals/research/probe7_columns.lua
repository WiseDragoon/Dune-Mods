-- Portals research probe 7 (DevBridge, READS ONLY): how the game's columns are defined, so our pillars can be copies of them.
--   tools/bridge.sh Portals/research/probe7_columns.lua
-- Columns are rows of CDT_BuildingData in the build groups "Pillar" (a center column) and "Pillar_Corner"; the row has
-- m_bIsPillar. Printed, for the Atreides pair and one set with a different mesh:
--  A) every property of the row struct (own level: GetSuperStruct is never called on a RowStruct, it crashed the game on
--     2026-12-07) with its value when it is plain, and the same for the base row struct BuildableDataRowBase;
--  B) the build group rows "Pillar" and "Pillar_Corner" the same way (tiers and costs summarised);
--  C) the column mesh's sockets and box;
--  D) the other rows of the groups with Beam / Lintel / Arch / Passageway / Door_Frame in their name, one line each
--     (candidates for a piece that spans two columns).
-- RULE: IsValid() before any method call.
local ROWS = { 'Atreides_Outpost_Column', 'Atreides_Outpost_Column_Corner', 'MTX_Smug_Column' }
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function kindOf(p) return try(function() return p:GetClass():GetFName():ToString() end) or '?' end

local function plain(row, p)
    local kind = kindOf(p)
    local name = fname(p)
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
        return kind
    end
    return kind
end

local function dump(label, struct, row)
    print('  -- ' .. label .. ' (' .. fname(struct) .. ')')
    pcall(function()
        struct:ForEachProperty(function(p)
            print(string.format('     %-42s %-26s %s', fname(p), kindOf(p), plain(row, p)))
        end)
    end)
end

local dt = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_BuildingData.CDT_BuildingData')
local groups = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_BuildableGroupData.CDT_BuildableGroupData')
if not (valid(dt) and valid(groups)) then return 'tables not found' end
local base = try(function() return StaticFindObject('/Script/DuneSandbox.BuildableDataRowBase') end)
local gbase = try(function() return StaticFindObject('/Script/DuneSandbox.BuildableGroupDataRowBase') end)

print('== A) building rows')
for _, name in ipairs(ROWS) do
    local row = try(function() return dt:FindRow(name) end)
    print('-- ' .. name .. (row and '' or '  (no such row)'))
    if row then
        dump('own', dt.RowStruct, row)
        if valid(base) then dump('base', base, row) end
    end
end

print('== B) build groups')
for _, name in ipairs({ 'Pillar', 'Pillar_Corner' }) do
    local g = try(function() return groups:FindRow(name) end)
    print('-- ' .. name .. (g and '' or '  (no such group)'))
    if g then
        dump('own', groups.RowStruct, g)
        if valid(gbase) then dump('base', gbase, g) end
        pcall(function()
            g.m_BuildableTierData:ForEach(function(k, v)
                local costs = {}
                pcall(function()
                    v:get().m_PlacementCosts:ForEach(function(ik, iv) costs[#costs + 1] = ik:get().Name:ToString() .. ' ' .. tostring(iv:get()) end)
                end)
                print(string.format('     tier %-10s %s', k:get().Name:ToString(), table.concat(costs, ', ')))
            end)
        end)
    end
end

print('== C) the Atreides column mesh')
local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
local row = try(function() return dt:FindRow('Atreides_Outpost_Column') end)
local path = row and valid(ksl) and try(function() return ksl:Conv_SoftObjectReferenceToString(row.m_StaticMesh):ToString() end)
if path then
    local mesh = try(function() return LoadAsset(path) end)
    if valid(mesh) then
        local box = try(function() return mesh:GetBoundingBox() end)
        if box then print(string.format('  box %.1f %.1f %.1f .. %.1f %.1f %.1f', box.Min.X, box.Min.Y, box.Min.Z, box.Max.X, box.Max.Y, box.Max.Z)) end
        local n = 0
        pcall(function()
            mesh.Sockets:ForEach(function(_, e)
                local s = e:get()
                n = n + 1
                print('  socket ' .. (try(function() return s.SocketName:ToString() end) or '?'))
            end)
        end)
        print('  sockets: ' .. n .. '; collision trace flag ' .. tostring(try(function() return mesh.BodySetup.CollisionTraceFlag end)))
    else
        print('  does not load: ' .. path)
    end
end

print('== D) rows that could span two columns')
local seen = 0
dt:ForEachRow(function(name, r)
    local grp = try(function() return r.m_BuildableGroupType.Name:ToString() end) or '?'
    local low = (tostring(name) .. ' ' .. grp):lower()
    if (low:find('beam', 1, true) or low:find('lintel', 1, true) or low:find('arch', 1, true)) and seen < 40 then
        seen = seen + 1
        print(string.format('  %-52s grp=%s', tostring(name), grp))
    end
end)
return 'done'
