-- Offline checks for Scripts/parkrun.lua (the moves that keep favorites out of the game's own Quick Deposit), against a fake world:
-- a backpack and a trading inventory as lists of stacks, a game that can fail a move, and a file store for the journal.
--   lua5.4 StorageSorter/tests/parkrun_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local park = dofile(here .. '/Scripts/park.lua')
local parkrun = dofile(here .. '/Scripts/parkrun.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

-- slots: { [slot] = { id, template, count, key } }; the trading inventory has `size` places
local W
local function world(opts)
    opts = opts or {}
    W = { files = {}, logs = {}, messages = {}, moves = {}, failMove = opts.failMove or {}, saves = 0, tick = 0 }
    W.bag = { name = 'bag', slots = {}, size = 64 }
    W.trade = { name = 'trade', slots = {}, size = opts.tradeSize or 20 }
    W.dedicated = opts.dedicated ~= false
    W.noContext = opts.noContext
    for _, s in ipairs(opts.bag or {}) do W.bag.slots[s.slot] = { id = s.id, template = s.template, count = s.count or 1, key = s.key } end
    for _, s in ipairs(opts.trade or {}) do W.trade.slots[#W.trade.slots + 1] = { id = s.id, template = s.template, count = 1, key = s.key } end
    if opts.journal then W.files['parked.txt'] = opts.journal end
    W.favorites = opts.favorites or {}
end
local function sorted(inv)
    local list = {}
    for slot, s in pairs(inv.slots) do list[#list + 1] = { id = s.id, slot = slot, template = s.template, count = s.count } end
    table.sort(list, function(a, b) return a.slot < b.slot end)
    return list
end
local function find(id) for _, inv in ipairs({ W.bag, W.trade }) do for slot, s in pairs(inv.slots) do if s.id == id then return inv, slot end end end end
local function used(inv) local n = 0 for _ in pairs(inv.slots) do n = n + 1 end return n end

local game = {
    player = function() return 'pc', 'pawn' end,
    backpack = function() return W.bag end,
    items = function(_, inv) return sorted(inv) end,
    context = function()
        if W.noContext then return nil, 'no action handler' end
        return { staging = W.trade, stagingEntry = { dedicated = W.dedicated } }
    end,
    freeSlots = function(inv) return inv.size - used(inv) end,
    holds = function(inv, id) local at = find(id) return at == inv end,
    slotFree = function(inv, slot) return inv.slots[slot] == nil end,
    showMessage = function(text) W.messages[#W.messages + 1] = text return true end,
    move = function(_, id, inv, slot)
        W.moves[#W.moves + 1] = id .. '>' .. inv.name .. '@' .. tostring(slot)
        if W.failMove[id] then return false end
        local from, at = find(id)
        if not from then return false end
        if slot == nil then
            slot = 0
            while inv.slots[slot] do slot = slot + 1 end
        elseif inv.slots[slot] then
            return false
        end
        if used(inv) >= inv.size then return false end
        inv.slots[slot], from.slots[at] = from.slots[at], nil
        return true
    end,
}

local function new()
    return parkrun.new({ park = park, game = game, file = 'parked.txt', log = function(t) W.logs[#W.logs + 1] = t end,
        read = function(path) return W.files[path] end,
        save = function(path, text) W.saves = W.saves + 1 W.files[path] = text ~= '' and text or nil end,
        keyOf = function(_, id) local inv, slot = find(id) local s = inv and inv.slots[slot] return s and s.key, s and s.template end,
        isFavorite = function(key) return W.favorites[key] == true end })
end
local function ticks(run, n) for _ = 1, n do run.step() end end
local function has(inv, id) return find(id) == inv end

local ITEMS = { { slot = 0, id = 10, template = 'Ammo', count = 500, key = '100' }, { slot = 3, id = 11, template = 'Scanner', key = '111' },
    { slot = 5, id = 14, template = 'Iron', count = 40, key = '140' }, { slot = 61, id = 13, template = 'Ring', key = '131' } }

-- ---- a tap with favorites: set aside, the game takes the Iron, they come back in their slots -----------------------------------------
world({ bag = ITEMS, favorites = { ['111'] = true, ['131'] = true } })
local run = new()
check('nothing away: not busy', run.busy() == false)
run.before()
check('the favorites are in the trading inventory, the rest stays', has(W.trade, 11) and has(W.trade, 13) and has(W.bag, 10) and has(W.bag, 14))
check('busy while they are away, and the journal says what and where', run.busy() == true and W.files['parked.txt'] ~= nil
    and #park.parse(W.files['parked.txt']) == 2 and park.parse(W.files['parked.txt'])[1].slot == 3)
ticks(run, 1)
check('the first tick: the backpack is as it was, they stay away', has(W.trade, 11))
W.bag.slots[5] = nil -- the game's deposit takes the Iron
ticks(run, 1)
check('the backpack changed: they stay until it is still', has(W.trade, 11) and run.busy())
ticks(run, park.SETTLE)
check('then they are back in their own slots', W.bag.slots[3] and W.bag.slots[3].id == 11 and W.bag.slots[61] and W.bag.slots[61].id == 13 and used(W.trade) == 0)
check('the journal is gone and the mod is not busy any more', W.files['parked.txt'] == nil and run.busy() == false)

-- ---- a tap that takes nothing: they come back after the timeout --------------------------------------------------------------------------
world({ bag = ITEMS, favorites = { ['111'] = true } })
run = new()
run.before()
ticks(run, park.TIMEOUT - 1)
check('before the timeout they are still away', has(W.trade, 11))
ticks(run, 1)
check('at the timeout they are back', has(W.bag, 11) and W.bag.slots[3].id == 11 and run.busy() == false)

-- ---- no favorites: nothing is touched --------------------------------------------------------------------------------------------------
world({ bag = ITEMS, favorites = {} })
run = new()
local contextCalls = 0
local realContext = game.context
game.context = function(...) contextCalls = contextCalls + 1 return realContext(...) end
run.before()
game.context = realContext
check('no favorite: no move, no journal, no move command made', #W.moves == 0 and W.saves == 0 and contextCalls == 0 and run.busy() == false)

-- ---- a second tap while some are away does nothing ----------------------------------------------------------------------------------------
world({ bag = ITEMS, favorites = { ['111'] = true } })
run = new()
run.before()
local movesBefore = #W.moves
run.before()
check('a second tap while they are away is left alone', #W.moves == movesBefore)

world({ bag = ITEMS, favorites = { ['111'] = true }, journal = park.serialize({ { key = '555', template = 'Old', slot = 7 } }) })
run = new()
run.before()
check('a journal of an earlier game is still to be returned: a tap does not overwrite it', #W.moves == 0 and #park.parse(W.files['parked.txt']) == 1)

-- ---- the trading inventory has no room for all --------------------------------------------------------------------------------------------
world({ bag = ITEMS, favorites = { ['111'] = true, ['131'] = true }, tradeSize = 1 })
run = new()
run.before()
check('room for one: one is set aside, the other is told about', has(W.trade, 11) and has(W.bag, 13) and #W.messages == 1 and W.messages[1]:find('1 favorite', 1, true))

-- ---- no trading inventory of their own (the backpack stands in) or no move command -----------------------------------------------------------
world({ bag = ITEMS, favorites = { ['111'] = true }, dedicated = false })
run = new()
run.before()
check('without a dedicated trading inventory nothing is moved, and the log says so', #W.moves == 0 and run.busy() == false and #W.logs == 1)
world({ bag = ITEMS, favorites = { ['111'] = true }, noContext = true })
run = new()
run.before()
check('without a move command nothing is moved', #W.moves == 0 and run.busy() == false and #W.logs == 1)

-- ---- a move that fails: only what moved is journaled and returned -------------------------------------------------------------------------
world({ bag = ITEMS, favorites = { ['111'] = true, ['131'] = true }, failMove = { [13] = true } })
run = new()
run.before()
check('the one that would not move stays in the backpack and is not in the journal', has(W.bag, 13) and has(W.trade, 11)
    and #park.parse(W.files['parked.txt']) == 1)
ticks(run, park.TIMEOUT)
check('and the other comes back', has(W.bag, 11) and W.files['parked.txt'] == nil)

-- ---- their slot is taken when they come back ----------------------------------------------------------------------------------------------
world({ bag = ITEMS, favorites = { ['111'] = true } })
run = new()
run.before()
W.bag.slots[3] = { id = 99, template = 'Loot', count = 1, key = '990' } -- the player picked something up into the slot
ticks(run, 1 + park.SETTLE)
check('another slot takes it, the loot is not displaced', has(W.bag, 11) and W.bag.slots[3].id == 99 and W.files['parked.txt'] == nil)

-- ---- they cannot come back ---------------------------------------------------------------------------------------------------------------------
world({ bag = ITEMS, favorites = { ['111'] = true } })
run = new()
run.before()
W.failMove[11] = true
ticks(run, park.TIMEOUT + park.GIVE_UP + 2)
check('after a number of tries it gives up, tells the player, and keeps the journal', run.busy() == false and has(W.trade, 11) and #W.messages == 1
    and W.files['parked.txt'] ~= nil)

-- ---- a game that closed while some were away ----------------------------------------------------------------------------------------------------
local journal = park.serialize({ { key = '111', template = 'Scanner', slot = 3 }, { key = '131', template = 'Ring', slot = 61 } })
world({ bag = { ITEMS[1] }, trade = { { id = 21, template = 'Scanner', key = '111' }, { id = 23, template = 'Ring', key = '131' } }, journal = journal })
run = new()
check('a journal at start: busy', run.busy() == true)
run.step()
check('found by database id (entity ids differ), returned to their slots, journal gone', W.bag.slots[3] and W.bag.slots[3].id == 21 and W.bag.slots[61]
    and W.bag.slots[61].id == 23 and W.files['parked.txt'] == nil and run.busy() == false)

world({ bag = { ITEMS[1] }, trade = {}, journal = journal })
run = new()
run.step()
check('items not there yet: the journal waits', run.busy() == true and W.files['parked.txt'] ~= nil and used(W.bag) == 1)
W.trade.slots[1] = { id = 21, template = 'Scanner', key = '111' }
ticks(run, 20)
check('one shows up later: it is returned and only the other stays journaled', has(W.bag, 21) and #park.parse(W.files['parked.txt']) == 1 and run.busy() == true)
ticks(run, 20 * parkrun.RECOVER_TRIES + 20)
check('after the wait the rest is given up with a log line, journal removed', run.busy() == false and W.files['parked.txt'] == nil)

world({ bag = { ITEMS[1] }, trade = {}, journal = journal })
run = new()
W.files['parked.txt'] = nil
run.reset()
check('reset: no journal, not busy', run.busy() == false)
W.files['parked.txt'] = journal
run.reset()
check('reset: a journal makes it busy again', run.busy() == true)

print(string.format('parkrun: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
