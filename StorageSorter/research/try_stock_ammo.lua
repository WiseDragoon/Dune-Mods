-- Research (DevBridge), 2026-12-23, WRITES: loads the guns of the parked vehicles from the storages of one base with the mod's own code: the text
-- of stocksOf and stockAmmo is taken out of Scripts/main.lua, so an unreleased change is tried without restarting the game. No trip and no
-- crane are needed, and vehicles outside the base are loaded too. Prints each gun before and after, and the base's ammunition.
-- Worked 2026-12-23 on TankFire_6, TankDart_6, TankDart_Unique_DmgIncrease_06, BuggyLauncher_6, OrnithopterLightLauncher_6 and
-- OrnithopterMediumLauncher_6. A test vehicle's ammunition goes back to a storage (G.moveStack) before the vehicle is removed.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/'
local TOTEM = 7554225059888689570   -- the base whose storages give (probe_service_waiting.lua prints them)
local ROCKETS, GEL, DARTS = 500, 1000, 1000 -- the three settings
local ONLY = nil                    -- a pattern for the vehicles' paths, or nil for all
local req = assert(loadfile(ROOT .. 'tools/sorter_modules.lua'))(ROOT)
local N, G, V, SV = req('native'), req('game'), req('vehicles'), req('service')
if not G.init(N) then print('ERROR: init') return end
local pc, pawn = G.player()
if not (pc and G.onFoot(pc, pawn)) then print('ERROR: not on foot') return end
local f = assert(io.open(ROOT .. 'StorageSorter/Scripts/main.lua', 'r'))
local text = f:read('a') f:close()
local a = assert(text:find('local function stocksOf(', 1, true))
local b = assert(text:find('-- Repairs the vehicle\'s modules with Welding Wire', a, true))
local cfg = { rockets = ROCKETS, gel = GEL, darts = DARTS }
local env = setmetatable({ game = G, service = SV, cfg = cfg }, { __index = _G })
local stockAmmo = assert(load(text:sub(a, b - 1) .. '\nreturn stockAmmo', 'main.lua part', 't', env))()
local totem = TOTEM
local list, byId = {}, {}
for _, r in ipairs((G.storages(totem))) do
    list[#list + 1] = { id = r.id, kind = r.kind, items = G.items(pawn, r.inv) or {} }
    byId[r.id] = r
end
local function stock(t) local n = 0 for _, r in ipairs((G.storages(totem))) do if r.kind == 'storage' then for _, it in ipairs(G.items(pawn, r.inv) or {}) do if it.template == t then n = n + it.count end end end end return n end
local function base() return string.format('storages: gel %d, heavy darts %d, light darts %d, rockets %d, missiles %d', stock('Napalm'), stock('HeavyAmmo'), stock('Ammo'), stock('RocketAmmo'), stock('InfantryRocketAmmo')) end
local function holds(inv) local s = {} for _, it in ipairs(G.items(pawn, inv) or {}) do s[#s + 1] = it.count .. ' ' .. it.template end return #s > 0 and table.concat(s, ' + ') or 'empty' end
print(base())
for _, v in ipairs(G.vehicles()) do
    local gun = G.vehicleAmmo(v.path)
    if gun and (not ONLY or v.path:find(ONLY)) then
        local before = holds(gun.inv)
        local ctx = assert(G.context(pc, pawn))
        local r, full = stockAmmo(ctx, pawn, v, list, byId)
        print(string.format('%s [%s]: %s -> %s | moved %s %s, failed %s, nothing left to load %s', V.label(v.class), tostring(gun.gun), before, holds(gun.inv), tostring(r.moved), tostring(r.name), tostring(r.failed), tostring(full)))
    end
end
print(base())
