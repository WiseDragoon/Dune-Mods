-- Portals research probe 10 (DevBridge, READS ONLY): do building rows carry placeables? Prints every CDT_BuildingData row whose
-- m_AttachedPlaceables is not empty, with what each entry holds (plain values, one level).   tools/bridge.sh Portals/research/probe10_attached.lua
-- RULE: IsValid() before any method call.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local dt = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_BuildingData.CDT_BuildingData')
if not valid(dt) then return 'no table' end
local rows, shown = 0, 0
dt:ForEachRow(function(name, row)
    local n = try(function() return #row.m_AttachedPlaceables end) or 0
    if n > 0 then
        rows = rows + 1
        if shown < 12 then
            shown = shown + 1
            print(string.format('-- %s: %d entr%s', tostring(name), n, n == 1 and 'y' or 'ies'))
            local e = try(function() return row.m_AttachedPlaceables[1] end)
            if e ~= nil then
                local cls = try(function() return e:GetClass():GetFName():ToString() end)
                print('   entry type: ' .. tostring(cls))
                pcall(function()
                    local s = e:GetStruct()
                    if valid(s) then
                        s:ForEachProperty(function(p)
                            local pn = fname(p)
                            local v = try(function() return e[pn] end)
                            local shownv
                            if type(v) == 'number' or type(v) == 'boolean' or type(v) == 'string' then shownv = tostring(v)
                            elseif valid(v) then shownv = '<object ' .. (try(function() return v:GetFullName() end) or '?') .. '>'
                            elseif type(v) == 'userdata' then shownv = try(function() return v:ToString() end) or try(function() return v.Name:ToString() end) or '(struct)' end
                            print(string.format('   %-34s %s', pn, tostring(shownv)))
                        end)
                    end
                end)
            end
        end
    end
end)
return rows .. ' rows with attached placeables'
