-- Research (DevBridge), 2026-12-08, WRITES: the repair RPC on a vehicle picked by class, sent with the player's character
-- moved next to it for the call (G.withPlayerNear: put back in the same frame). On foot only.
-- Header: local CLASS, TYPE, MODE = 'TransportOrnithopter', 4, 'start'|'stop'
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local pc, pawn = game.player()
local ctx, cwhy = game.context(pc, pawn)
if not ctx then return 'no context: ' .. tostring(cwhy) end
local v
for _, o in ipairs(FindAllOf('DuneVehicle') or {}) do
    if o:IsValid() and o:GetClass():GetFName():ToString():find(CLASS, 1, true) then v = v or o end
end
if not v then return 'no vehicle of class ' .. CLASS end
local seated = v:GetSeatedCharacters()
if seated and #seated > 0 then return 'someone sits in it: not calling' end
local done, res = game.withPlayerNear(ctx, v, function()
    if MODE == 'start' then pc:ServerStartVehicleRepair(v, TYPE) else pc:ServerStopVehicleRepair(v, TYPE) end
    return 'called'
end)
return MODE .. ' with the player near: ' .. tostring(done) .. ' ' .. tostring(res)
