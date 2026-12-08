-- Research probe (DevBridge, reflection only), 2026-12-08: where the vehicle HUD gets the fuel from. Fields and functions
-- (with parameters) of the HUD widgets, the refuel data struct, and the vehicle's members near m_RefuelRate.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local out = {}
local function dump(path, filter)
    local c = StaticFindObject(path)
    if not (c and c:IsValid()) then out[#out + 1] = '== ' .. path .. ' NOT FOUND' return end
    out[#out + 1] = '== ' .. c:GetFName():ToString() .. ' super ' .. (c:GetSuperStruct() and c:GetSuperStruct():GetFName():ToString() or '-')
    c:ForEachProperty(function(p)
        local kind, st = N.kind(p)
        local off = p:GetOffset_Internal()
        if not filter or filter(p:GetFName():ToString(), off) then
            out[#out + 1] = string.format('   %-40s %-18s @%d%s', p:GetFName():ToString(), kind, off, st and (' <' .. st:GetFName():ToString() .. '>') or '')
        end
    end)
    c:ForEachFunction(function(f)
        local ps = {}
        f:ForEachProperty(function(p) local k, st = N.kind(p) ps[#ps + 1] = p:GetFName():ToString() .. ':' .. k .. (st and ('<' .. st:GetFName():ToString() .. '>') or '') end)
        if not filter or f:GetFName():ToString():find('Fuel') then out[#out + 1] = '   fn ' .. f:GetFName():ToString() .. '(' .. table.concat(ps, ', ') .. ')' end
    end)
end
dump('/Script/DuneSandbox.VehicleHUDWidget', function(n) return n:find('Fuel') or n:find('Vehicle') or n:find('Cached') end)
dump('/Script/DuneSandbox.VehicleRefuelPartialRefillData')
dump('/Script/DuneSandbox.DuneVehicle', function(n, off) return off >= 5300 and off <= 5420 end)
dump('/Game/Dune/GUI/Widgets/Menus/Gameplay/Vehicle/W_VehicleManagementOverview.W_VehicleManagementOverview_C', function(n) return n:find('Fuel') or n:find('Vehicle') end)
return table.concat(out, '\n')
