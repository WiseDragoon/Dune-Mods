-- Research (DevBridge, WRITES): one corpse into the first idle deathstill of the sorter's base with the mod's own
-- game.depositCorpse (the character moved next to it for the request); a corpse not taken goes back.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local game = dofile(ROOT .. 'game.lua'); assert(game.init(dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')))
local feed = dofile(ROOT .. 'feed.lua')
local pc, pawn = game.player()
local totem = game.sorters()[1].totem
local d = feed.idleDeathstills(game.deathstills(totem), {}, os.time())[1]
if not d then return 'no idle deathstill' end
local c
for _, s in ipairs(game.storages(totem)) do for _, it in ipairs(game.items(pawn, s.inv) or {}) do if it.template == 'Corpse' and not c then c = { it = it, s = s } end end end
if not c then return 'no corpse' end
local ctx = assert(game.context(pc, pawn))
local bp = game.backpack(pawn)
local p0 = pawn:K2_GetActorLocation()
local at = d.actor:K2_GetActorLocation()
if not game.move(ctx, c.it.id, bp) then return 'corpse not into backpack' end
local sent, why = game.depositCorpse(ctx, d.actor)
local still = game.holds(bp, c.it.id)
if still then game.move(ctx, c.it.id, c.s.inv) end
local p1 = pawn:K2_GetActorLocation()
return string.format('%.1f m away: sent %s %s, corpse taken %s, deposited %s, character moved by %.1f cm',
    math.sqrt((p0.X - at.X) ^ 2 + (p0.Y - at.Y) ^ 2) / 100, tostring(sent), tostring(why or ''), tostring(not still),
    tostring(game.corpseDeposited(d.actor)), math.sqrt((p1.X - p0.X) ^ 2 + (p1.Y - p0.Y) ^ 2 + (p1.Z - p0.Z) ^ 2))
