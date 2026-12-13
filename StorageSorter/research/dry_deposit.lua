-- Research probe (DevBridge, READS ONLY), 2026-12-10: Quick Deposit's first tick (Scripts/deposit.lua) against the real game,
-- with the moves only listed, never made: what a tap on a Terminal (or a Dump) would put where, for the backpack as it is.
--   tools/bridge.sh StorageSorter/research/dry_deposit.lua
-- Header: KIND = 'terminal' | 'dump' (the base of the first storage named Dump, else of the first sorter).
local KIND = 'terminal'
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local deposit = dofile(ROOT .. 'deposit.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
if not (pc and pawn) then return 'no player' end
local totem
if KIND == 'terminal' then
    local t = game.terminals()[1]
    totem = t and t.base
else
    for _, a in ipairs(FindAllOf('BP_MediumStorageContainer_C') or {}) do
        local f = valid(a) and game.depositFacts(a)
        if f and f.name:lower() == 'dump' then totem = f.totem break end
    end
    local s = game.sorters()[1]
    totem = totem or (s and s.totem)
end
if not totem then return 'no ' .. KIND .. ' base found' end

local out = {}
local function say(s) out[#out + 1] = s end
-- main.lua's readStorages, without the refuel session's held cells
local function readStorages(pawn_, stores)
    local list, catalog, byId = {}, {}, {}
    for _, s in ipairs(stores) do
        local items = game.items(pawn_, s.inv)
        if items then
            local copy = {}
            for _, it in ipairs(items) do
                copy[#copy + 1] = { slot = it.slot, id = it.id, template = it.template, count = it.count }
                if catalog[it.template] == nil then catalog[it.template] = game.catalogEntry(pawn_, it.template, it.id) or false end
            end
            list[#list + 1] = { id = s.id, kind = s.kind, name = s.name, slots = s.slots, volume = s.volume, items = copy, specialized = s.specialized }
            byId[s.id] = s
        end
    end
    for template, entry in pairs(catalog) do if entry == false then catalog[template] = nil end end
    return list, catalog, byId
end
local g = setmetatable({
    read = readStorages, names = game.itemNames, refusals = function() return {} end,
    run = function(_, _, moves, catalog, byId)
        for _, mv in ipairs(moves) do
            local c = catalog[mv.template]
            say(string.format('  would move %d %s from %s to %s%s', mv.count, c and c.name or mv.template, byId[mv.from].label,
                byId[mv.to].label, mv.partial and ' (part of the stack)' or ''))
        end
        return 0, 'dry run: nothing moved'
    end,
    showMessage = function(text) say('  message: ' .. text) return true end,
}, { __index = game })

local st = deposit.newState()
deposit.request(st, KIND, totem)
say('Quick Deposit on a ' .. KIND .. ', base ' .. string.format('%x', totem))
local t0 = os.clock()
deposit.step(g, st, function(text) say('  log: ' .. text) end)
say(string.format('  first tick took %.1f ms', (os.clock() - t0) * 1000))
if st.job and st.job.held then
    local n = 0
    for _ in pairs(st.job.held) do n = n + 1 end
    say('  the network holds ' .. n .. ' different items')
end
return table.concat(out, '\n')
