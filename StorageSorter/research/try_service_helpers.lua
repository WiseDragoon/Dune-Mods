-- Research (DevBridge), 2026-12-08, WRITES a module's durability: runs the vehicle service's game helpers (Scripts/game.lua) on one parked vehicle of
-- CLASS: its modules, its rocket magazine, whether the pawn redirect is ready, and (SET = { { uid, rel }, ... }) the redirect itself. Header:
--   local CLASS, SET = 'Sandbike', { { 7, 1.0 } }     (SET = {} only reads)
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
local out = {}
local target
for _, v in ipairs(game.vehicles()) do if v.class:find(CLASS, 1, true) then target = v end end
if not target then return 'no vehicle of class ' .. CLASS end
out[#out + 1] = 'vehicle ' .. target.class .. ' seated ' .. tostring(target.seated)
for _, m in ipairs(game.vehicleModules(target.path) or {}) do
    out[#out + 1] = string.format('  module uid %-2d type %-3s max %6.0f rel %.4f', m.uid, tostring(m.type), m.max, m.rel)
end
local ammo = game.vehicleAmmo(target.path, 'x')
out[#out + 1] = 'ammo magazine: ' .. (ammo and ('yes, ' .. #(game.items(pawn, ammo.inv) or {}) .. ' stack(s)') or 'none')
local ready, why = game.redirectReady(pc, pawn, target.path)
out[#out + 1] = 'redirect ready: ' .. tostring(ready ~= nil) .. (ready and '' or (' (' .. tostring(why) .. ')'))
if ready and #SET > 0 then
    local wrecked = {}
    for _, m in ipairs(game.vehicleModules(target.path) or {}) do if m.rel <= 0 then wrecked[m.uid] = true end end
    local sets = {}
    for _, x in ipairs(SET) do sets[#sets + 1] = { uid = x[1], rel = x[2] } end
    local ok, err = game.setDurabilities(pc, pawn, target.path, sets, wrecked)
    out[#out + 1] = 'setDurabilities: ' .. tostring(ok) .. (ok and '' or (' ' .. tostring(err)))
    local back = pc:K2_GetPawn()
    out[#out + 1] = 'pawn is back the character: ' .. tostring(back:GetAddress() == pawn:GetAddress())
end
return table.concat(out, '\n')
