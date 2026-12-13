-- Offline checks for Scripts/parkrun.lua (the moves that set items aside in the bank: the favorites, kept out of the game's own Quick
-- Deposit, and the markers of the Blacklist and Trash chests, kept out of crafting and building), against a fake world: a backpack, a
-- bank, an old trading inventory and chests as lists of stacks, a game that can fail a move, and a file store for the journals.
--   lua5.4 StorageSorter/tests/parkrun_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local park = dofile(here .. '/Scripts/park.lua')
local parkrun = dofile(here .. '/Scripts/parkrun.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

-- slots: { [slot] = { id, template, count, key } }; every inventory has `size` places
local W
local function inventory(name, size, list)
    local inv = { name = name, slots = {}, size = size }
    for _, s in ipairs(list or {}) do
        local slot = s.slot or #inv.slots + 1
        inv.slots[slot] = { id = s.id, template = s.template, count = s.count or 1, key = s.key }
    end
    return inv
end
local function world(opts)
    opts = opts or {}
    W = { files = {}, logs = {}, messages = {}, moves = {}, failMove = opts.failMove or {}, saves = 0, calls = { use = 0, context = 0 } }
    W.bag = inventory('bag', 64, opts.bag)
    W.bank = inventory('bank', opts.bankSize or 500, opts.bank)
    W.trade = inventory('trade', 20, opts.trade)
    W.dedicated = opts.dedicated ~= false
    W.noContext, W.noBank = opts.noContext, opts.noBank
    W.chests = {}
    for _, c in ipairs(opts.chests or {}) do
        W.chests[#W.chests + 1] = { key = c.key, id = 'path-' .. c.key, list = c.list, base = c.base, inv = inventory('chest ' .. c.key, c.size or 45, c.items) }
    end
    if opts.journal then W.files['parked.txt'] = opts.journal end
    if opts.markerJournal then W.files['markers.txt'] = opts.markerJournal end
    W.favorites = opts.favorites or {}
    W.inUse, W.enabled, W.watch = opts.inUse or {}, opts.enabled ~= false, opts.watch ~= false
end
local function sorted(inv)
    local list = {}
    for slot, s in pairs(inv.slots) do list[#list + 1] = { id = s.id, slot = slot, template = s.template, count = s.count } end
    table.sort(list, function(a, b) return a.slot < b.slot end)
    return list
end
local function all() local list = { W.bag, W.bank, W.trade } for _, c in ipairs(W.chests) do list[#list + 1] = c.inv end return list end
local function find(id) for _, inv in ipairs(all()) do for slot, s in pairs(inv.slots) do if s.id == id then return inv, slot end end end end
local function used(inv) local n = 0 for _ in pairs(inv.slots) do n = n + 1 end return n end
local function chest(key) for _, c in ipairs(W.chests) do if c.key == key then return c end end end

local game = {
    player = function() return 'pc', 'pawn' end,
    backpack = function() return W.bag end,
    bank = function() if W.noBank then return nil end return W.bank end,
    items = function(_, inv) return sorted(inv) end,
    context = function()
        W.calls.context = W.calls.context + 1
        if W.noContext then return nil, 'no action handler' end
        return { staging = W.trade, stagingEntry = { dedicated = W.dedicated } }
    end,
    freeSlots = function(inv) return inv.size - used(inv) end,
    holds = function(inv, id) local at = find(id) return at == inv end,
    slotFree = function(inv, slot) return inv.slots[slot] == nil end,
    showMessage = function(text) W.messages[#W.messages + 1] = text return true end,
    inventoryAt = function(path) for _, c in ipairs(W.chests) do if c.id == path then return c.inv end end end,
    listChests = function()
        local list = {}
        for _, c in ipairs(W.chests) do list[#list + 1] = { key = c.key, id = c.id, list = c.list, base = c.base, inv = c.inv } end
        return list
    end,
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

local function io_(file)
    return { park = park, game = game, file = file, log = function(t) W.logs[#W.logs + 1] = t end,
        read = function(path) return W.files[path] end,
        save = function(path, text) W.saves = W.saves + 1 W.files[path] = text ~= '' and text or nil end,
        keyOf = function(_, id) local inv, slot = find(id) local s = inv and inv.slots[slot] return s and s.key, s and s.template end }
end
local function new()
    local env = io_('parked.txt')
    env.isFavorite = function(key) return W.favorites[key] == true end
    return parkrun.favorites(env)
end
local function newMarkers()
    local env = io_('markers.txt')
    env.chests = function()
        local list = {}
        for _, c in ipairs(W.chests) do list[#list + 1] = { key = c.key, id = c.id, list = c.list, base = c.base } end
        return list
    end
    env.watch = function() return W.watch end
    env.enabled = function() return W.enabled end
    env.use = function() W.calls.use = W.calls.use + 1 return W.inUse end
    return parkrun.markers(env)
end
local function ticks(run, n) for _ = 1, n do run.step() end end
local function mticks(run, n) for _ = 1, n do run.tick() end end
local function has(inv, id) return find(id) == inv end

local ITEMS = { { slot = 0, id = 10, template = 'Ammo', count = 500, key = '100' }, { slot = 3, id = 11, template = 'Scanner', key = '111' },
    { slot = 5, id = 14, template = 'Iron', count = 40, key = '140' }, { slot = 61, id = 13, template = 'Ring', key = '131' } }

-- ---- a tap with favorites: set aside in the bank, the game takes the Iron, they come back in their slots ---------------------------------
world({ bag = ITEMS, favorites = { ['111'] = true, ['131'] = true } })
local run = new()
check('nothing away: not busy', run.busy() == false)
run.before()
check('the favorites are in the bank, the rest stays', has(W.bank, 11) and has(W.bank, 13) and has(W.bag, 10) and has(W.bag, 14) and used(W.trade) == 0)
check('the journal says what and where, and nothing sweeps the trading inventory for it', W.files['parked.txt'] ~= nil
    and #park.parse(W.files['parked.txt']) == 2 and park.parse(W.files['parked.txt'])[1].slot == 3 and run.busy() == false)
ticks(run, 1)
check('the first tick: the backpack is as it was, they stay away', has(W.bank, 11))
W.bag.slots[5] = nil -- the game's deposit takes the Iron
ticks(run, 1)
check('the backpack changed: they stay until it is still', has(W.bank, 11))
ticks(run, park.SETTLE)
check('then they are back in their own slots', W.bag.slots[3] and W.bag.slots[3].id == 11 and W.bag.slots[61] and W.bag.slots[61].id == 13 and used(W.bank) == 0)
check('the journal is gone', W.files['parked.txt'] == nil)

-- ---- a tap that takes nothing: they come back after the timeout --------------------------------------------------------------------------
world({ bag = ITEMS, favorites = { ['111'] = true } })
run = new()
run.before()
ticks(run, park.TIMEOUT - 1)
check('before the timeout they are still away', has(W.bank, 11))
ticks(run, 1)
check('at the timeout they are back', has(W.bag, 11) and W.bag.slots[3].id == 11)

-- ---- fifteen favorites: the trading inventory had ten places, the bank has room for all -----------------------------------------------
do
    local many, fav = {}, {}
    for i = 1, 15 do
        many[i] = { slot = i, id = 200 + i, template = 'Thing' .. i, key = tostring(2000 + i) }
        fav[tostring(2000 + i)] = true
    end
    world({ bag = many, favorites = fav })
    run = new()
    run.before()
    check('fifteen favorites are all set aside, none is left to be taken, nothing is told', used(W.bank) == 15 and used(W.bag) == 0 and #W.messages == 0)
    ticks(run, park.TIMEOUT)
    check('and all fifteen come back', used(W.bag) == 15 and used(W.bank) == 0 and W.files['parked.txt'] == nil)
end

-- ---- no favorites: nothing is touched --------------------------------------------------------------------------------------------------
world({ bag = ITEMS, favorites = {} })
run = new()
run.before()
check('no favorite: no move, no journal, no move command made', #W.moves == 0 and W.saves == 0 and W.calls.context == 0 and run.busy() == false)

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
check('a journal of an earlier game is still to be returned: a tap does not overwrite it', #W.moves == 0 and #park.parse(W.files['parked.txt']) == 1 and run.busy())

-- ---- the bank has no room for all ---------------------------------------------------------------------------------------------------------
world({ bag = ITEMS, favorites = { ['111'] = true, ['131'] = true }, bankSize = 1 })
run = new()
run.before()
check('room for one: one is set aside, the other is told about (the bank)', has(W.bank, 11) and has(W.bag, 13) and #W.messages == 1
    and W.messages[1]:find('1 favorite', 1, true) and W.messages[1]:find('your bank is full', 1, true))

-- ---- no bank, or no move command ---------------------------------------------------------------------------------------------------------------
world({ bag = ITEMS, favorites = { ['111'] = true }, noBank = true })
run = new()
run.before()
check('without a bank nothing is moved, and the log says so', #W.moves == 0 and run.busy() == false and #W.logs == 1)
world({ bag = ITEMS, favorites = { ['111'] = true }, noContext = true })
run = new()
run.before()
check('without a move command nothing is moved', #W.moves == 0 and run.busy() == false and #W.logs == 1)
world({ bag = ITEMS, favorites = { ['111'] = true }, dedicated = false })
run = new()
run.before()
check('no dedicated trading inventory is needed: the bank is used', has(W.bank, 11))

-- ---- a move that fails: only what moved is journaled and returned -------------------------------------------------------------------------
world({ bag = ITEMS, favorites = { ['111'] = true, ['131'] = true }, failMove = { [13] = true } })
run = new()
run.before()
check('the one that would not move stays in the backpack and is not in the journal', has(W.bag, 13) and has(W.bank, 11)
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
check('after a number of tries it gives up, tells the player, and keeps the journal', has(W.bank, 11) and #W.messages == 1
    and W.messages[1]:find('in your bank', 1, true) and W.files['parked.txt'] ~= nil)
run.before()
check('a given-up item stays in the journal when more are set aside later', #park.parse(W.files['parked.txt']) >= 1)

-- ---- a game that closed while some were away ----------------------------------------------------------------------------------------------------
local journal = park.serialize({ { key = '111', template = 'Scanner', slot = 3 }, { key = '131', template = 'Ring', slot = 61 } })
world({ bag = { ITEMS[1] }, bank = { { slot = 0, id = 21, template = 'Scanner', key = '111' }, { slot = 1, id = 23, template = 'Ring', key = '131' } }, journal = journal })
run = new()
check('a journal at start: busy (nothing sweeps the trading inventory meanwhile)', run.busy() == true)
run.step()
check('found by database id (entity ids differ), returned to their slots, journal gone', W.bag.slots[3] and W.bag.slots[3].id == 21 and W.bag.slots[61]
    and W.bag.slots[61].id == 23 and W.files['parked.txt'] == nil and run.busy() == false)

world({ bag = { ITEMS[1] }, trade = { { slot = 0, id = 21, template = 'Scanner', key = '111' }, { slot = 1, id = 23, template = 'Ring', key = '131' } }, journal = journal })
run = new()
run.step()
check('an earlier version set them aside in the trading inventory: found there too', W.bag.slots[3] and W.bag.slots[3].id == 21 and W.bag.slots[61]
    and W.files['parked.txt'] == nil and run.busy() == false)

world({ bag = { ITEMS[1] }, journal = journal })
run = new()
run.step()
check('items not there yet: the journal waits', run.busy() == true and W.files['parked.txt'] ~= nil and used(W.bag) == 1)
W.bank.slots[0] = { id = 21, template = 'Scanner', count = 1, key = '111' }
ticks(run, 20)
check('one shows up later: it is returned and only the other stays journaled', has(W.bag, 21) and #park.parse(W.files['parked.txt']) == 1 and run.busy() == true)
ticks(run, 20 * parkrun.RECOVER_TRIES + 20)
check('after the wait the rest is given up with a log line, journal removed', run.busy() == false and W.files['parked.txt'] == nil)

world({ bag = { ITEMS[1] }, journal = journal })
run = new()
W.files['parked.txt'] = nil
run.reset()
check('reset: no journal, not busy', run.busy() == false)
W.files['parked.txt'] = journal
run.reset()
check('reset: a journal makes it busy again', run.busy() == true)

-- ==== the markers ===========================================================================================================================
local function stack(slot, id, template, key) return { slot = slot, id = id, template = template, key = key } end
local function lists()
    return {
        chests = {
            { key = 'c1', base = 7, list = 'black', items = { stack(2, 30, 'Healkit', '300'), stack(5, 31, 'Darts', '310') } },
            { key = 'c2', base = 7, list = 'trash', items = { stack(0, 32, 'Boots', '320') } },
            { key = 'c3', base = 8, list = 'black', items = { stack(1, 33, 'Iron', '330') } },
        },
        inUse = {},
    }
end

-- the base in use: its list chests' items go to the bank, with a journal; other bases' stay
world(lists())
local m = newMarkers()
mticks(m, 1)
check('no base in use: nothing moves', #W.moves == 0 and W.saves == 0)
W.inUse = { [7] = true }
mticks(m, 1)
check('the markers of the base in use are in the bank', has(W.bank, 30) and has(W.bank, 31) and has(W.bank, 32))
check('the other base\'s are not', has(chest('c3').inv, 33))
local rec = park.parse(W.files['markers.txt'])
check('the journal has their chest and list and slot', #rec == 3 and rec[1].from == 'c1' and rec[1].list == 'black' and rec[1].slot == 2
    and rec[3].list == 'trash')
check('held() tells the lists what is away (kind and template)', #m.held() == 3 and m.held()[1].list == 'black' and m.held()[1].template == 'Healkit')
local movesAfter = #W.moves
mticks(m, 3)
check('looked at again: nothing more moves, nothing is parked twice', #W.moves == movesAfter and #m.held() == 3)
-- still in use: they stay
mticks(m, park.IDLE + 3)
check('while the base stays in use they stay away', has(W.bank, 30) and has(W.bank, 32))
-- no longer in use: they go back after IDLE ticks, each to its chest and slot
W.inUse = {}
mticks(m, park.IDLE - 1)
check('not yet back before IDLE ticks', has(W.bank, 30))
mticks(m, 1)
check('then back in their own chests and slots', chest('c1').inv.slots[2] and chest('c1').inv.slots[2].id == 30 and chest('c1').inv.slots[5].id == 31
    and chest('c2').inv.slots[0].id == 32 and used(W.bank) == 0)
check('the journal is gone, nothing is held', W.files['markers.txt'] == nil and #m.held() == 0)

-- the next base: the first one's markers come back, the second's go away
world(lists())
m = newMarkers()
W.inUse = { [7] = true }
mticks(m, 1)
W.inUse = { [8] = true }
mticks(m, park.IDLE)
check('another base in use: the first base\'s markers are back, the new base\'s are away', has(chest('c1').inv, 30) and has(W.bank, 33))

-- their slot is taken: another slot of the same chest; the chest full: another chest of the same kind in the base
world(lists())
m = newMarkers()
W.inUse = { [7] = true }
mticks(m, 1)
chest('c1').inv.slots[2] = { id = 90, template = 'Loot', count = 1, key = '900' }
W.inUse = {}
mticks(m, park.IDLE)
check('the slot was taken: another slot of the same chest, the loot stays', chest('c1').inv.slots[2].id == 90 and has(chest('c1').inv, 30))

do
    local spec = lists()
    spec.chests[1].size = 2
    spec.chests[#spec.chests + 1] = { key = 'c4', base = 7, list = 'black', items = {} }
    world(spec)
    m = newMarkers()
    W.inUse = { [7] = true }
    mticks(m, 1)
    chest('c1').inv.slots[0] = { id = 91, template = 'Loot', count = 1, key = '910' }
    chest('c1').inv.slots[1] = { id = 92, template = 'Loot', count = 1, key = '920' }
    W.inUse = {}
    mticks(m, park.IDLE)
    check('the chest is full: another list chest of the same kind in the same base takes it', has(chest('c4').inv, 30) and has(chest('c4').inv, 31))
    check('the trash marker went back to its own chest', has(chest('c2').inv, 32))
end

-- they cannot go back: given up alone, told, kept in the journal and counted by the lists
world(lists())
m = newMarkers()
W.inUse = { [7] = true }
mticks(m, 1)
W.failMove[30] = true
W.inUse = {}
mticks(m, park.IDLE + park.GIVE_UP + 2)
check('one that cannot go back is told about once and stays in the bank', #W.messages == 1 and W.messages[1]:find('1 marker', 1, true) and has(W.bank, 30))
check('the others went back', has(chest('c1').inv, 31) and has(chest('c2').inv, 32))
check('it stays in the journal and the lists still count it', W.files['markers.txt'] ~= nil and #m.held() == 1 and m.held()[1].template == 'Healkit')

-- given up, then the user takes it out of the bank by hand: forgotten, the lists stop counting it (checked every ten seconds)
do
    world(lists())
    m = newMarkers()
    W.inUse = { [7] = true }
    mticks(m, 1)
    W.failMove[30] = true
    W.inUse = {}
    mticks(m, park.IDLE + park.GIVE_UP + 2)
    check('given up: still counted', #m.held() == 1 and has(W.bank, 30))
    W.bank.slots[next(W.bank.slots)] = nil -- the user took the item out of the bank (and put it in a vehicle)
    mticks(m, 100)
    check('taken out by hand: forgotten, the journal is gone', #m.held() == 0 and W.files['markers.txt'] == nil)
end

-- given up because the chest was full, then it has room: the review puts it back
do
    world(lists())
    m = newMarkers()
    W.inUse = { [7] = true }
    mticks(m, 1)
    W.failMove[30] = true
    W.inUse = {}
    mticks(m, park.IDLE + park.GIVE_UP + 2)
    W.failMove[30] = nil
    mticks(m, 100)
    check('the review tries again: it goes back to its chest and slot', chest('c1').inv.slots[2] and chest('c1').inv.slots[2].id == 30
        and #m.held() == 0 and W.files['markers.txt'] == nil)
end

-- given up, and its chest (the only one of its kind in the base) is dismantled: the item stays in the bank, said once, no longer counted
do
    world(lists())
    m = newMarkers()
    W.inUse = { [7] = true }
    mticks(m, 1)
    W.failMove[32] = true
    W.inUse = {}
    mticks(m, park.IDLE + park.GIVE_UP + 2)
    check('the trash marker is given up', #m.held() == 1 and m.held()[1].list == 'trash')
    for i, c in ipairs(W.chests) do if c.key == 'c2' then table.remove(W.chests, i) break end end
    W.watch = false -- no list chest of that kind is left (the other bases' chests still are, but the loop must look anyway)
    local before = #W.messages
    mticks(m, 100)
    check('its chest is gone: dropped, journal gone, item still in the bank', #m.held() == 0 and W.files['markers.txt'] == nil and has(W.bank, 32))
    check('and the player is told once', #W.messages == before + 1 and W.messages[#W.messages]:find('stays in your bank', 1, true))
end

-- the log: one line for each thing that happens, none while nothing does, names and the reason in the set-aside line
do
    world(lists())
    local env = io_('markers.txt')
    env.chests = function()
        local list = {}
        for _, c in ipairs(W.chests) do list[#list + 1] = { key = c.key, id = c.id, list = c.list, base = c.base } end
        return list
    end
    env.watch = function() return true end
    env.enabled = function() return true end
    env.use = function() return W.inUse, W.inUse[7] and 'crafting window of base 7' or nil end
    env.nameOf = function(t) return 'N-' .. t end
    m = parkrun.markers(env)
    mticks(m, 50)
    check('log: nothing while nothing is used', #W.logs == 0)
    W.inUse = { [7] = true }
    mticks(m, 50)
    check('log: ONE line when they are set aside, with names and the reason', #W.logs == 1 and W.logs[1]:find('N-Healkit', 1, true)
        and W.logs[1]:find('crafting window of base 7', 1, true) and W.logs[1]:find('3 items', 1, true))
    W.inUse = {}
    mticks(m, 50)
    check('log: ONE more when they are put back, counted and named', #W.logs == 2 and W.logs[2]:find('put back: 3 ', 1, true) and W.logs[2]:find('N-Healkit', 1, true))
    mticks(m, 200)
    check('log: nothing more afterwards', #W.logs == 2)
    check('log: put-back time is kept for the lists\' log', type(m.backAt) == 'number')
end
do -- a marker that fails is told about once, not every tick, and so is the give-up
    world(lists())
    m = newMarkers()
    W.inUse = { [7] = true }
    mticks(m, 1)
    W.failMove[30] = true
    W.inUse = {}
    local before = #W.logs
    mticks(m, park.IDLE + park.GIVE_UP + 2)
    local fails, giveups = 0, 0
    for i = before + 1, #W.logs do
        if W.logs[i]:find('could not be put back yet', 1, true) then fails = fails + 1 end
        if W.logs[i]:find('could not be put back in', 1, true) then giveups = giveups + 1 end
    end
    check('log: a failing put-back is told once, with its reason', fails == 1)
    check('log: and the give-up once', giveups == 1)
end
do -- a journal found at the start is told
    local spec = lists()
    spec.markerJournal = park.serialize({ { key = '300', template = 'Healkit', slot = 2, from = 'c1', list = 'black' } }, park.MARKERS_HEADER)
    world(spec)
    m = newMarkers()
    check('log: a journal from an earlier game is told at the start', #W.logs == 1 and W.logs[1]:find('1 item set aside by an earlier game is waiting', 1, true))
end

-- the setting is switched off: everything goes back
world(lists())
m = newMarkers()
W.inUse = { [7] = true }
mticks(m, 1)
W.enabled = false
mticks(m, park.IDLE)
check('"Blacklist and Trash chests" off: all markers come back even while the base is in use', used(W.bank) == 0 and has(chest('c1').inv, 30))

-- nothing is read while no list chest is known and nothing is away
world(lists())
W.watch = false
m = newMarkers()
W.inUse = { [7] = true }
mticks(m, 5)
check('no list chest known: nothing is read, nothing moves', W.calls.use == 0 and #W.moves == 0 and W.calls.context == 0)

-- the bank is full: told once, the markers stay where they are
world(lists())
W.bank.size = 1
m = newMarkers()
W.inUse = { [7] = true }
mticks(m, 5)
check('room for one: one is away, the rest are told about once', used(W.bank) == 1 and #W.messages == 1 and W.messages[1]:find('your bank is full', 1, true))

-- a move that fails is not tried every tick
world(lists())
W.failMove[30] = true
m = newMarkers()
W.inUse = { [7] = true }
mticks(m, 20)
local tries = 0
for _, mv in ipairs(W.moves) do if mv:find('^30>bank') then tries = tries + 1 end end
check('a marker that would not move is tried once, not every tick', tries == 1 and has(W.bank, 31))

-- a game that closed with markers away
local mj = park.serialize({ { key = '300', template = 'Healkit', slot = 2, from = 'c1', list = 'black' },
    { key = '320', template = 'Boots', slot = 0, from = 'c2', list = 'trash' } }, park.MARKERS_HEADER)
do
    local spec = lists()
    spec.chests[1].items = { stack(5, 31, 'Darts', '310') }
    spec.chests[2].items = {}
    spec.bank = { stack(0, 30, 'Healkit', '300'), stack(1, 32, 'Boots', '320') }
    spec.markerJournal = mj
    world(spec)
    m = newMarkers()
    check('a journal at start: busy, and the lists count what is away', m.busy() and #m.held() == 2 and m.held()[2].list == 'trash')
    m.tick()
    check('returned to their chests and slots, journal gone', chest('c1').inv.slots[2].id == 30 and chest('c2').inv.slots[0].id == 32
        and W.files['markers.txt'] == nil and not m.busy() and #m.held() == 0)
end

print(string.format('parkrun: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
