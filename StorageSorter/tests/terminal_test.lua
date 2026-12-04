-- Offline checks for Scripts/terminal.lua (the Storage Terminal: every base's storage in one window), against a fake
-- world: inventories as lists of stacks, moves that a full or refusing inventory refuses, records saved to a fake file.
--   lua5.4 StorageSorter/tests/terminal_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local T = dofile(here .. '/Scripts/terminal.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

local NAMES = { Silicone = 'Silicone Block', MelangeSpice = 'Spice Melange', Plastone = 'Plastone', IronBar = 'Iron Ingot',
    T6Machinery = 'Advanced Machinery', Stone = 'Granite Stone' }

-- The user's two bases: the old one (A) with two storages, the new one (B) with a chest and the terminal.
local function world(o)
    o = o or {}
    local w = { open = false, saves = {}, saved = '', messages = {}, logged = {}, db = {}, nextId = 1000, moves = 0 }
    local function inv(key, base, slots, items)
        local i = { key = key, base = base, slots = slots, items = {}, label = key }
        for _, it in ipairs(items or {}) do
            i.items[#i.items + 1] = { id = it[1], template = it[2], count = it[3] }
            w.db[it[1]] = 'd' .. it[1]
        end
        return i
    end
    w.inv = {
        refined = inv('a1', 'A', 100, { { 1, 'Silicone', 17973 }, { 2, 'Plastone', 16296 } }),
        spice = inv('a2', 'A', 100, { { 3, 'MelangeSpice', 6182 } }),
        chest = inv('b1', 'B', 20, { { 4, 'Plastone', 10849 }, { 5, 'IronBar', 473 } }),
        term = inv('b9', 'B', o.termSlots or 600, o.termItems),
    }
    local function where(id)
        for _, i in pairs(w.inv) do
            for k, it in ipairs(i.items) do if it.id == id then return i, k end end
        end
    end
    local g = {}
    g.player = function() return {}, {} end
    g.terminals = function()
        if o.noTerminal then return {} end
        return { { key = 'b9', actor = { name = 'terminal' }, inv = w.inv.term, base = 'B', open = w.open, slots = w.inv.term.slots } }
    end
    g.everyStorage = function()
        local list = {}
        for _, name in ipairs({ 'refined', 'spice', 'chest' }) do
            local i = w.inv[name]
            list[#list + 1] = { key = i.key, base = i.base, inv = i, slots = i.slots, label = i.label, items = g.items(nil, i) }
        end
        return list
    end
    g.items = function(_, i)
        if i.unreadable then return nil end
        local l = {}
        for k, it in ipairs(i.items) do l[k] = { id = it.id, template = it.template, count = it.count } end
        return l
    end
    g.itemDb = function(_, id) return w.db[id] end
    g.context = function() return {} end
    g.move = function(_, id, to)
        w.moves = w.moves + 1
        if w.homeless and w.homeless[id] and to ~= w.inv.term then return false end
        local from, k = where(id)
        if not from then return false end
        if to.refuse or #to.items >= to.slots then return false end
        if w.checkWriteAhead and to == w.inv.term and not w.saved:find(w.db[id], 1, true) then w.writeAheadBroken = true end
        table.insert(to.items, table.remove(from.items, k))
        return true
    end
    g.itemName = function(t) return NAMES[t] or t end
    g.setHeader = function(_, text) w.header = text end
    g.showMessage = function(text) w.messages[#w.messages + 1] = text return true end
    w.g = g
    w.io = { save = function(text) w.saves[#w.saves + 1] = text w.saved = text return true end }
    return w
end
local function count(i, template)
    local n = 0
    for _, it in ipairs(i.items) do if not template or it.template == template then n = n + it.count end end
    return n
end
local function step(w, st, now) T.step(w.g, st, w.io, function(text) w.logged[#w.logged + 1] = text end, now or 1000) end

-- ---- records ------------------------------------------------------------------------------------------------------
local rec = { ['00aa'] = { terminal = 'b9', origin = 'a1', base = 7554225059888689570 }, ['00bb'] = { terminal = 'b9', origin = 'b1', base = -7172321575859589813 } }
local back = T.parse(T.serialize(rec))
check('records: saved and read back alike', back['00aa'].origin == 'a1' and back['00bb'].base == -7172321575859589813
    and back['00aa'].terminal == 'b9')
check('records: none: an empty file (removed)', T.serialize({}) == '')

-- ---- opening: everything gathered, in the order of the names, each recorded before it moves -----------------------------
local w = world()
local st = T.newState()
w.open, w.checkWriteAhead = true, true
step(w, st)
local order = {}
for _, it in ipairs(w.inv.term.items) do order[#order + 1] = NAMES[it.template] .. ' ' .. it.count end
check('open: every stack of every base in the terminal', #w.inv.term.items == 5 and #w.inv.refined.items == 0
    and #w.inv.spice.items == 0 and #w.inv.chest.items == 0)
check('open: in the order of the names, the biggest first',
    table.concat(order, ', ') == 'Iron Ingot 473, Plastone 16296, Plastone 10849, Silicone Block 17973, Spice Melange 6182')
check('open: each stack recorded before it moved (write-ahead)', not w.writeAheadBroken and w.saves[1] ~= nil)
check('open: the record names its storage and base', st.records.d1.origin == 'a1' and st.records.d1.base == 'A'
    and st.records.d4.origin == 'b1' and st.records.d4.terminal == 'b9')
check('open: the title says what it shows', w.header == 'Every base: 5 stacks from 3 storages in 2 bases')

-- the player takes the Spice Melange and puts 50 Granite Stone in
for k, it in ipairs(w.inv.term.items) do if it.template == 'MelangeSpice' then table.remove(w.inv.term.items, k) break end end
table.insert(w.inv.term.items, { id = 77, template = 'Stone', count = 50 })
w.db[77] = 'd77'
step(w, st, 1001)
check('open: nothing goes back while it is open', #w.inv.term.items == 5)

-- ---- closing: each stack home ----------------------------------------------------------------------------------------
w.open = false
step(w, st, 1002)
check('close: the gathered stacks back in their own storages', count(w.inv.refined, 'Silicone') == 17973
    and count(w.inv.refined, 'Plastone') == 16296 and count(w.inv.chest, 'Plastone') == 10849 and count(w.inv.chest, 'IronBar') == 473)
check('close: what the player took stays taken (its record dropped)', count(w.inv.spice) == 0 and st.records.d3 == nil)
check('close: what the player put in goes into this base\'s storage', count(w.inv.chest, 'Stone') == 50)
check('close: the terminal is empty, no records left, the file emptied', #w.inv.term.items == 0 and next(st.records) == nil
    and w.saved == '')
check('close: the title back to its idle line', w.header == 'Every base\'s storage: open it to see it all')

-- ---- an over-full storage takes nothing back: another storage of its base does ----------------------------------------
w = world()
st = T.newState()
w.open = true
step(w, st)
w.open = false
w.inv.refined.refuse = true
step(w, st, 1002)
check('close: refused by its own storage: into another storage of the same base', count(w.inv.spice, 'Silicone') == 17973
    and count(w.inv.spice, 'Plastone') == 16296 and count(w.inv.chest, 'Silicone') == 0 and #w.inv.term.items == 0)

-- ---- fits nowhere: stays in the terminal, said once, tried again a minute later ----------------------------------------
w = world()
st = T.newState()
w.open = true
step(w, st)
w.open = false
w.inv.refined.refuse, w.inv.spice.refuse = true, true
step(w, st, 2000)
check('nowhere: the old base\'s stacks stay in the terminal', count(w.inv.term) == 17973 + 16296 + 6182
    and count(w.inv.chest, 'Plastone') == 10849)
check('nowhere: said once, the title says so', #w.messages == 1 and w.messages[1]:find('3 stacks stayed in it', 1, true)
    and w.header:find('^3 stacks stayed here'))
check('nowhere: their records kept (they still belong to the old base)', st.records.d1 and st.records.d2 and st.records.d3)
local moves = w.moves
step(w, st, 2010)
check('nowhere: not tried again within a minute', w.moves == moves and #w.messages == 1)
w.inv.refined.refuse, w.inv.spice.refuse = false, false
step(w, st, 2061)
check('nowhere: tried again after a minute, and home', count(w.inv.term) == 0 and count(w.inv.refined) == 17973 + 16296
    and next(st.records) == nil)

-- ---- a crash while it was open: the records file sends everything home -----------------------------------------------
w = world({ termItems = { { 41, 'Silicone', 17973 }, { 42, 'MelangeSpice', 6182 }, { 43, 'Stone', 9 } } })
w.inv.refined.items, w.inv.spice.items = {}, {}
st = T.newState()
st.records = T.parse('d41 b9 a1 A\nd42 b9 a2 A\n') -- what terminal.txt held (the item ids are new after a load)
step(w, st, 3000)
check('recovery: the recorded stacks back in their storages', count(w.inv.refined, 'Silicone') == 17973
    and count(w.inv.spice, 'MelangeSpice') == 6182 and next(st.records) == nil)
check('recovery: an unrecorded stack goes into the terminal\'s own base', count(w.inv.chest, 'Stone') == 9)

-- records of a terminal not loaded yet stay (a load: the terminal not there yet)
w = world({ noTerminal = true })
st = T.newState()
st.records = T.parse('d41 b9 a1 A\n')
step(w, st, 3000)
check('recovery: nothing dropped while the terminal is not loaded', st.records.d41 ~= nil)
w = world()
w.inv.term.unreadable = true
st = T.newState()
st.records = T.parse('d41 b9 a1 A\n')
step(w, st, 3000)
check('recovery: nothing dropped while the terminal can\'t be read', st.records.d41 ~= nil)

-- ---- a big base: gathered over several ticks, the title counting ----------------------------------------------------
w = world()
for k = 1, 120 do
    w.inv.spice.items[#w.inv.spice.items + 1] = { id = 500 + k, template = 'IronBar', count = k }
    w.db[500 + k] = 'd' .. (500 + k)
end
w.inv.spice.slots = 200
st = T.newState()
w.open = true
step(w, st)
check('budget: at most ' .. T.MOVES_PER_TICK .. ' stacks a tick', #w.inv.term.items == T.MOVES_PER_TICK
    and w.header:find('^Gathering: 50 of 125 stacks'))
step(w, st)
step(w, st)
check('budget: all of it after a few ticks', #w.inv.term.items == 125 and w.header:find('^Every base: 125 stacks'))
w.open = false
step(w, st, 1002)
check('budget: going back over ticks too', #w.inv.term.items == 125 - T.MOVES_PER_TICK and w.header:find('^Putting things back'))
step(w, st, 1003)
step(w, st, 1004)
check('budget: all home', #w.inv.term.items == 0 and count(w.inv.spice, 'IronBar') == 120 * 121 / 2)

-- ---- a full terminal: the rest stays where it is, said in the title ---------------------------------------------------
w = world({ termSlots = 3 })
st = T.newState()
w.open = true
step(w, st)
check('full: the terminal takes what fits', #w.inv.term.items == 3 and w.header:find('(full: 2 more not shown)', 1, true))
local inTerm = {}
for _, it in ipairs(w.inv.term.items) do inTerm[w.db[it.id]] = true end
local onlyMoved = true
for db in pairs(st.records) do if not inTerm[db] then onlyMoved = false end end
check('full: only what moved is recorded', onlyMoved)

-- ---- a stack that fits nowhere never holds up the others (live 2026-12-03: 1016 filters of 5080 volume, more than any
-- "4000" storage, were tried in all 53 of their base every tick, and 305 stacks waited behind them) --------------------
w = world()
for k = 1, 60 do -- a base of 60 storages (more places than a tick's moves)
    w.inv['extra' .. k] = { key = 'ax' .. k, base = 'A', slots = 100, items = {}, label = 'extra' .. k }
end
local every = w.g.everyStorage
w.g.everyStorage = function()
    local list = every()
    for k = 1, 60 do
        local i = w.inv['extra' .. k]
        list[#list + 1] = { key = i.key, base = i.base, inv = i, slots = i.slots, label = i.label, items = w.g.items(nil, i) }
    end
    return list
end
st = T.newState()
w.open = true
step(w, st)
w.open = false
w.homeless = { [1] = true } -- the Silicone: refused everywhere
step(w, st, 5000)
step(w, st, 5001)
check('nowhere, many places: the others are home within two ticks (the old code: never)', count(w.inv.refined, 'Plastone') == 16296
    and count(w.inv.spice) == 6182 and count(w.inv.chest) == 10849 + 473)
local ticks = 2
while st.records.d1 and not st.stuck.d1 and ticks < 10 do
    step(w, st, 5000 + ticks)
    ticks = ticks + 1
end
check('nowhere, many places: tried in all its places over a few ticks, then set aside', st.stuck.d1 ~= nil and ticks < 10
    and w.header:find('stayed here', 1, true))
-- with a fit check (the game side's G.fits), places it can't fit aren't even tried
w = world()
st = T.newState()
w.open = true
step(w, st)
w.open = false
local tried = 0
w.g.fits = function(_, s0, it) if it.template == 'Silicone' then return false end return true end
local mv = w.g.move
w.g.move = function(c0, id, to) if id == 1 then tried = tried + 1 end return mv(c0, id, to) end
step(w, st, 6000)
check('fit check: a stack fitting nowhere is set aside at once, no move tried', tried == 0 and st.stuck.d1 ~= nil
    and count(w.inv.refined, 'Plastone') == 16296)

check('title: its name, then its status', T.title(T.newState(), { key = 'x', label = 'Vault' }, 0)
    == 'Vault\nEvery base\'s storage: open it to see it all')

print(string.format('terminal_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
