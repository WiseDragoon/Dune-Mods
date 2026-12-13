-- Research probe (DevBridge, reads only): one Large Windtrap, Directional Wind Turbine and Deathstill: their items and
-- every object property whose name has Inventory/Component/Fuel/Filter/Corpse (walks the class chain).
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
assert(game.init(N))
local pc, pawn = game.player()
local want = { LargeWindtrap_Placeable = true, WindTurbineDirectional_Placeable = true, Deathstill_Placeable = true }
local done = {}
local function invItems(inv)
    local out = {}
    for _, it in ipairs(game.items(pawn, inv) or {}) do out[#out + 1] = it.count .. ' ' .. (game.itemName(it.template) or it.template) .. ' [' .. it.template .. ']' end
    return table.concat(out, ', ')
end
for _, a in ipairs(FindAllOf('DunePlaceableBase') or {}) do
    local ok, row = pcall(function() return a.m_BuildingType.Name:ToString() end)
    local ent = 0 pcall(function() ent = a.EntityId.m_Id end)
    if ok and want[row] and not done[row] and ent ~= 0 then
        done[row] = true
        print('== ' .. row .. '  ' .. a:GetFullName())
        local cls = a:GetClass()
        while cls and cls:IsValid() do
            cls:ForEachProperty(function(p)
                local n = p:GetFName():ToString()
                local l = n:lower()
                if l:find('inventor') or l:find('fuel') or l:find('filter') or l:find('corpse') or l:find('lubric')
                    or l:find('consum') or l:find('water') or l:find('power') or l:find('durab') then
                    local v
                    local okv = pcall(function() v = a[n] end)
                    local s = tostring(v)
                    if okv and type(v) == 'userdata' then
                        pcall(function() if v:IsValid() then s = v:GetFullName() else s = '(invalid)' end end)
                    end
                    print(string.format('  %-44s %-22s %s', n, p:GetClass():GetFName():ToString(), s))
                    if okv and type(v) == 'userdata' then
                        pcall(function()
                            local inv = v.m_Inventory
                            if inv and inv:IsValid() then
                                print('      inv slots ' .. tostring(inv.m_InitialMaxItemCount) .. ' vol ' .. tostring(inv.m_MaxItemVolume) .. ' items: ' .. invItems(inv))
                            end
                        end)
                    end
                end
            end)
            cls = cls:GetSuperStruct()
        end
    end
end
return 'ok'
