-- Research (DevBridge, reads only): what the generator, scrap and deathstill rules (Scripts/feed.lua) would do in the
-- base of the first sorter, with the mod's own game.lua; nothing moves.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local feed = dofile(ROOT .. 'feed.lua')
assert(game.init(N))
local pc, pawn = game.player()
local totem = game.sorters()[1].totem
local t0 = os.clock()
local list, catalog = {}, {}
local function read(t)
    local out = {}
    for i, it in ipairs(game.items(pawn, t.inv) or {}) do
        out[i] = { id = it.id, template = it.template, count = it.count }
        catalog[it.template] = catalog[it.template] or game.catalogEntry(pawn, it.template, it.id)
    end
    return out
end
for _, s in ipairs(game.storages(totem)) do s.items = read(s) list[#list + 1] = s end
local machines = game.machines(totem, feed.rows(true, true))
for _, m in ipairs(machines) do m.items = read(m) end
local bins = game.baseBins(totem)
for _, r in ipairs(game.recyclers()) do
    if r.totem == totem then
        for _, b in ipairs(bins) do
            local d = math.sqrt((b.x - r.x) ^ 2 + (b.y - r.y) ^ 2 + (b.z - r.z) ^ 2)
            if not b.nearest or d < b.nearest then b.nearest = d end
        end
    end
end
local bin = feed.scrapBin(bins)
if bin then bin.items = read(bin) end
local fm = feed.feedMoves(machines, list, catalog, true, {})
local sm = feed.scrapMoves(bin, list, catalog, {})
local ds = game.deathstills(totem)
local idle = feed.idleDeathstills(ds, {}, os.time())
local ms = (os.clock() - t0) * 1000
local function name(t) return catalog[t] and catalog[t].name or t end
local byId = {}
for _, s in ipairs(list) do byId[s.id] = s.label end
for _, m in ipairs(machines) do byId[m.id] = m.label end
if bin then byId[bin.id] = bin.label end
local kinds = {}
for _, m in ipairs(machines) do kinds[m.row] = (kinds[m.row] or 0) + 1 end
for r, n in pairs(kinds) do print('machines: ' .. n .. ' ' .. r) end
print(string.format('%d bins (target %s, nearest Recycler %.1f m), %d deathstills (%d idle), %d corpses', #bins,
    bin and bin.label or 'none', bin and (bin.nearest or 0) / 100 or 0, #ds, #idle, #feed.corpses(list)))
for _, mv in ipairs(fm) do print(string.format('feed: %d %s from %s to %s%s', mv.count, name(mv.template), byId[mv.from], byId[mv.to], mv.partial and ' (split)' or '')) end
for i, mv in ipairs(sm) do if i <= 15 then print(string.format('scrap: %d %s from %s to %s%s', mv.count, name(mv.template), byId[mv.from], byId[mv.to], mv.partial and ' (split)' or '')) end end
return string.format('%d feed moves, %d scrap moves, planned in %.1f ms', #fm, #sm, ms)
