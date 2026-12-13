-- Research (DevBridge): what the sorter would do in the base the player stands in, without moving anything. Uses the
-- mod's own Scripts (game.lua, plan.lua) from the repo. The base: the totem of the nearest storage in S.storages
-- (probe_storages.lua), since a base without a sorter has nothing else to go by.
--   S.dryLimit: how many moves to plan (default 40)
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local plan = dofile(ROOT .. 'plan.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local pc, pawn = game.player()
local near = S.storages and S.storages[1] and StaticFindObject(S.storages[1].inv)
local actor = near and near.m_OwningComponent:GetOwner()
local totem = actor and actor.m_TotemOwnerEntityId.m_Id
if not totem then return 'run probe_storages.lua first' end
local started = os.clock()
local stores = game.storages(totem)
local list, catalog, byId, items, unread = {}, {}, {}, 0, 0
for _, s in ipairs(stores) do
    local its = game.items(pawn, s.inv)
    if its then
        local copy = {}
        for i, it in ipairs(its) do
            copy[i] = { slot = it.slot, id = it.id, template = it.template, count = it.count }
            if catalog[it.template] == nil then catalog[it.template] = game.catalogEntry(pawn, it.template, it.id) or false end
        end
        items = items + #its
        list[#list + 1] = { id = s.id, kind = s.kind, name = s.name, slots = s.slots, volume = s.volume, items = copy }
        byId[s.id] = s
    else
        unread = unread + 1
    end
end
for k, v in pairs(catalog) do if v == false then catalog[k] = nil end end
local readMs = (os.clock() - started) * 1000
local outputs, named = 0, 0
for _, s in ipairs(stores) do
    if s.kind == 'output' then outputs = outputs + 1 end
    if s.name ~= '' then named = named + 1 end
end
print(string.format('base %x: %d storages (%d outputs, %d named), %d unreadable, %d stacks, %d item kinds; read in %.0f ms',
    totem, #stores, outputs, named, unread, items, (function() local n = 0 for _ in pairs(catalog) do n = n + 1 end return n end)(), readMs))
local t0 = os.clock()
local names = game.itemNames()
print(string.format('%d item names from the item tables in %.0f ms', #names, (os.clock() - t0) * 1000))
local moves = plan.plan(list, catalog, S.dryLimit or 40, names)
for i, mv in ipairs(moves) do
    local c = catalog[mv.template]
    print(string.format('%2d. %6d %-26s %-32s -> %s', i, mv.count, (c and c.name ~= '' and c.name or mv.template),
        byId[mv.from].label, byId[mv.to].label))
end
return #moves .. ' move(s) planned, none made'
