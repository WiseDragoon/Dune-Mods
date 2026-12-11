-- Portals research probe 5 (DevBridge, READS ONLY): how the game says a placeable has power, and which base class lets the
-- console draw 500.   tools/bridge.sh Portals/research/probe5_power.lua
--  A) the properties with power / energy / circuit / consum in their names, on the placeable base classes;
--  B) for a few placed pieces (a Sub-Fief Console, a Recycler, a pentashield, a storage container, a refinery): the
--     simple values (numbers, booleans, names) of those properties, and the functions with power / circuit in their names.
-- Nothing is called but reads. RULE: IsValid() before any method call. Never walks a whole object's properties: only the
-- names matched below, and only plain values are printed.
local WORDS = { 'power', 'energy', 'circuit', 'consum', 'brownout', 'blackout' }
local ROWS = { 'Totem_Small_Placeable', 'Totem_Placeable', 'Recycler_Placeable', 'SmallOreRefinery_Placeable',
    'Choam_PentashieldSurfaceVertical_Placeable', 'SpiceSilo_Placeable', 'RepairStation_Placeable', 'Fabricator_Placeable' }
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function match(name)
    local low = name:lower()
    for _, w in ipairs(WORDS) do if low:find(w, 1, true) then return true end end
    return false
end

print('== A) properties of the placeable base classes')
for _, path in ipairs({ '/Script/DuneSandbox.DunePlaceableBase', '/Script/DuneSandbox.DuneInteractablePlaceableBase',
    '/Script/DuneSandbox.PentashieldBase' }) do
    local c = try(function() return StaticFindObject(path) end)
    if valid(c) then
        print(path)
        for _, w in ipairs(WORDS) do props(c, w) end
        for _, w in ipairs({ 'power', 'circuit' }) do funcs(c, w) end
    else
        print(path .. ' not found')
    end
end

print('== B) placed pieces')
local seen = {}
for _, a in ipairs(FindAllOf('DunePlaceableBase') or {}) do
    if valid(a) then
        local row = try(function() return a.m_BuildingType.Name:ToString() end)
        local hologram = try(function() return a.m_bIsHologram end)
        if row and not seen[row] and hologram ~= true then
            for _, want in ipairs(ROWS) do
                if row == want then
                    seen[row] = true
                    print(string.format('-- %s  %s', row, try(function() return a:GetFullName() end) or '?'))
                    local cls = try(function() return a:GetClass() end)
                    local depth = 0
                    while valid(cls) and depth < 40 do
                        pcall(function()
                            cls:ForEachProperty(function(p)
                                local name = fname(p)
                                if match(name) then
                                    local v = try(function() return a[name] end)
                                    local shown
                                    if type(v) == 'number' or type(v) == 'boolean' or type(v) == 'string' then
                                        shown = tostring(v)
                                    elseif type(v) == 'userdata' and not valid(v) then
                                        shown = try(function() return v:ToString() end)
                                    elseif valid(v) then
                                        shown = '<object ' .. (try(function() return v:GetFullName() end) or '?') .. '>'
                                    end
                                    print(string.format('   %-46s %s', name, tostring(shown or '(not a plain value)')))
                                end
                            end)
                        end)
                        cls = try(function() return cls:GetSuperStruct() end)
                        depth = depth + 1
                    end
                end
            end
        end
    end
end
local missing = {}
for _, want in ipairs(ROWS) do if not seen[want] then missing[#missing + 1] = want end end
return 'pieces not found in the world: ' .. (#missing > 0 and table.concat(missing, ', ') or 'none')
