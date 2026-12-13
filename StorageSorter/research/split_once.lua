-- Research (DevBridge): one partial move, made as the mod makes it. It MOVES ITEMS: run it only with the user's
-- go-ahead. Plans with the repo's Scripts, takes the first move that splits a stack, makes it with game.moveStack
-- (stack into the trading inventory, split there, the rest back, the part into the target), and prints the source,
-- the target and the trading inventory before and after.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local plan = dofile(ROOT .. 'plan.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local pc, pawn = game.player()
local sorter = game.sorters()[1]
if not (sorter and sorter.totem) then return 'no sorter in a base' end
local list, catalog, byId = {}, {}, {}
for _, s in ipairs(game.storages(sorter.totem)) do
    local its = game.items(pawn, s.inv)
    if its then
        local copy = {}
        for i, it in ipairs(its) do
            copy[i] = { slot = it.slot, id = it.id, template = it.template, count = it.count }
            if catalog[it.template] == nil then catalog[it.template] = game.catalogEntry(pawn, it.template, it.id) or false end
        end
        list[#list + 1] = { id = s.id, kind = s.kind, name = s.name, slots = s.slots, volume = s.volume, items = copy }
        byId[s.id] = s
    end
end
for k, v in pairs(catalog) do if v == false then catalog[k] = nil end end
local mv
for _, m in ipairs(plan.plan(list, catalog, 100, game.itemNames())) do
    if m.partial then mv = m break end
end
if not mv then return 'no partial move planned' end
local from, to, name = byId[mv.from], byId[mv.to], catalog[mv.template].name
local ctx, cwhy = game.context(pc, pawn)
if not ctx then return 'no context: ' .. tostring(cwhy) end
local function show(when)
    local function held(inv)
        local n, stacks = 0, 0
        for _, it in ipairs(game.items(pawn, inv) or {}) do
            if it.template == mv.template then n, stacks = n + it.count, stacks + 1 end
        end
        return string.format('%d (%d stack%s)', n, stacks, stacks == 1 and '' or 's')
    end
    local st = {}
    for _, it in ipairs(ctx.staging and game.items(pawn, ctx.staging) or {}) do st[#st + 1] = it.template .. ' x' .. it.count end
    print(string.format('%s: %s in %s, %s in %s; trading inventory: %s', when, held(from.inv), from.label, held(to.inv),
        to.label, #st > 0 and table.concat(st, ', ') or 'empty'))
end
print(string.format('the move: %d of %s from %s to %s (part of the stack)', mv.count, name, from.label, to.label))
show('before')
local done, how = game.moveStack(ctx, mv.id, mv.template, mv.count, to.inv, from.inv)
show('after ')
return (done and 'OK: ' or 'FAILED: ') .. tostring(how)
