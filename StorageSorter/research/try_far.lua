-- Research (DevBridge, WRITES): does a request the game takes only near a piece (corpse deposit, recycle) go through
-- from afar if the player's pawn is moved next to the piece for the call and moved back right after, in the same
-- frame? S.farMode = 'deathstill' (first idle deathstill of the base: one corpse from storage) or 'recycle' (the base's
-- first Recycler: 1 scrap split off a stack). Reports the distance, whether the game took it, and that the
-- pawn is back where it was.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local feed = dofile(ROOT .. 'feed.lua')
assert(game.init(N))
local pc, pawn = game.player()
local totem = game.sorters()[1].totem
local ctx = assert(game.context(pc, pawn))
local bp = game.backpack(pawn)

-- the pawn next to `actor` for f(), then back (teleported, no sweep)
local function near(actor, f)
    local home, rot = pawn:K2_GetActorLocation(), pawn:K2_GetActorRotation()
    local at = actor:K2_GetActorLocation()
    local dx, dy = home.X - at.X, home.Y - at.Y
    local len = math.max(1, math.sqrt(dx * dx + dy * dy))
    local spot = { X = at.X + dx / len * 200, Y = at.Y + dy / len * 200, Z = at.Z + 100 }
    local moved = pawn:K2_SetActorLocation(spot, false, {}, true)
    local ok, err = pcall(f)
    pawn:K2_SetActorLocation(home, false, {}, true)
    pawn:K2_SetActorRotation(rot, true)
    local back = pawn:K2_GetActorLocation()
    local off = math.sqrt((back.X - home.X) ^ 2 + (back.Y - home.Y) ^ 2 + (back.Z - home.Z) ^ 2)
    return moved, ok, err, off, len / 100
end

local mode = S.farMode or 'deathstill'
local stores = game.storages(totem)
if mode == 'deathstill' then
    local d = feed.idleDeathstills(game.deathstills(totem), {}, os.time())[1]
    if not d then return 'no idle deathstill' end
    local c
    for _, s in ipairs(stores) do
        for _, it in ipairs(game.items(pawn, s.inv) or {}) do if it.template == 'Corpse' and not c then c = { it = it, s = s } end end
    end
    if not c then return 'no corpse' end
    if not game.move(ctx, c.it.id, bp) then return 'corpse not moved into the backpack' end
    local moved, ok, err, off, dist = near(d.actor, function() game.depositCorpse(ctx, d.actor) end)
    local still = game.holds(bp, c.it.id)
    local back = still and game.move(ctx, c.it.id, c.s.inv)
    return string.format('deathstill %.1f m away: pawn moved %s, call ok %s %s, corpse taken %s, deposited %s%s; pawn back within %.1f cm',
        dist, tostring(moved), tostring(ok), tostring(err or ''), tostring(not still), tostring(game.corpseDeposited(d.actor)),
        still and (', corpse back in storage: ' .. tostring(back)) or '', off)
else
    local r
    for _, x in ipairs(game.recyclers()) do if x.totem == totem and x.on then r = x break end end
    if not r then return 'no Recycler switched on' end
    local src
    for _, s in ipairs(stores) do
        for _, it in ipairs(game.items(pawn, s.inv) or {}) do
            if feed.SCRAP[it.template] and it.count >= 2 and not src then src = { it = it, s = s } end
        end
    end
    if not src then return 'no scrap stack of 2 or more' end
    local before = {}
    for _, it in ipairs(game.items(pawn, bp) or {}) do before[it.id] = true end
    local ok1, how = game.moveStack(ctx, src.it.id, src.it.template, 1, bp, src.s.inv)
    local one
    for _, it in ipairs(game.items(pawn, bp) or {}) do if not before[it.id] and it.template == src.it.template then one = it end end
    if not one then return 'could not split 1 into the backpack: ' .. tostring(how) end
    local moved, ok, err, off, dist = near(r.actor, function() game.recycle(ctx, r.actor, one.id, 1) end)
    local still = game.holds(bp, one.id)
    local back = still and game.moveStack(ctx, one.id, one.template, 1, src.s.inv)
    return string.format('Recycler %.1f m away: pawn moved %s, call ok %s %s, recycled %s%s; pawn back within %.1f cm',
        dist, tostring(moved), tostring(ok), tostring(err or ''), tostring(not still),
        still and (', plastic back in storage: ' .. tostring(back)) or '', off)
end
