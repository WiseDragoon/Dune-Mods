-- DevBridge chunk (tools/bridge.sh GameTweaks/research/probe_vehicle_write.lua): does a console write of the vehicle
-- limit and its warning take in the shipping game, the way GameTweaks writes them? It sets 50 and 48, reads them back
-- through GetConsoleVariableIntValue (the game reads the same variables through their own objects), and puts the game's
-- values back at once, whatever happens in between. CHANGES THE GAME FOR A MOMENT: not while something is being tested
-- in game. Written 2026-12-07.
local K = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
local pc = FindFirstOf('PlayerController')
local function live(o)
    if o == nil then return false end
    local a, b = pcall(function() return o:IsValid() end)
    return a and b == true
end
if not (live(K) and live(pc)) then return 'no KismetSystemLibrary or no PlayerController yet' end
local LIMIT, WARN = 'Vehicle.MaxVehiclesPerPlayer', 'Vehicle.MaxVehiclesWarning'
local function get(name) return K:GetConsoleVariableIntValue(name) end
local function set(name, value) return pcall(function() K:ExecuteConsoleCommand(pc, name .. ' ' .. value, pc) end) end
local limit0, warn0 = get(LIMIT), get(WARN)
print('before     ', limit0, warn0)
local mid = {}
local ran, err = pcall(function()
    mid.setLimit = set(LIMIT, 50)
    mid.setWarn = set(WARN, 48)
    mid.limit, mid.warn = get(LIMIT), get(WARN)
end)
set(LIMIT, limit0) set(WARN, warn0) -- always put the game's values back
print('commands   ', tostring(mid.setLimit), tostring(mid.setWarn), ran, err)
print('while set  ', mid.limit, mid.warn, '(wanted 50, 48)')
print('after      ', get(LIMIT), get(WARN), '(wanted ' .. tostring(limit0) .. ', ' .. tostring(warn0) .. ')')
