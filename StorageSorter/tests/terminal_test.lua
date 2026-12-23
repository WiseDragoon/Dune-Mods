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
        if w.stealFocus then w.focus = false end -- the game's list taking the keyboard from the search box (a guess)
        return true
    end
    g.itemName = function(t) return NAMES[t] or t end
    g.setHeader = function(_, text) w.header = text end
    g.showMessage = function(text) w.messages[#w.messages + 1] = text return true end
    g.query = function() return w.query, w.why end -- what is typed in the window's search box (nil: none to read now)
    g.searchHasFocus = function() return w.focus == true end -- the user is typing in the box
    g.searchFocus = function() -- gives the keyboard back if it was lost: true if it had to
        if w.focus then return false end
        w.focus, w.refocused = true, (w.refocused or 0) + 1
        return true
    end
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
local wentElsewhere = 0
for _, line in ipairs(w.logged) do
    if line:find('went into', 1, true) and line:find('its own storage would not take it', 1, true) then wentElsewhere = wentElsewhere + 1 end
end
check('close: a stack that did not go home is said in the log', wentElsewhere >= 1)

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

-- ---- the search box (the user, 2026-12-06): only the stacks whose name has every typed word are gathered ----------------
check('words: lower case, split at spaces', table.concat(T.words('  Iron  ORE '), '|') == 'iron|ore' and #T.words('') == 0
    and #T.words(nil) == 0)
check('query: lower case, single spaces', T.query('  Iron  ORE ') == 'iron ore' and T.query(nil) == '')
check('matches: every word part of the name, in any order', T.matches('Iron Ore', T.words('iron')) and T.matches('Iron Ore', T.words('ron re'))
    and T.matches('Iron Ore', T.words('ORE iron')) and not T.matches('Iron Ore', T.words('iron ingot')) and T.matches('Iron Ore', {}))
check('matches: Russian in any case', T.matches('Слиток железа', T.words('слиток')) and T.matches('Слиток железа', T.words('ЖЕЛЕЗА слит'))
    and not T.matches('Слиток железа', T.words('медь')))

local function total(w)
    local n = 0
    for _, i in pairs(w.inv) do for _, it in ipairs(i.items) do n = n + it.count end end
    return n
end
local function settle(w, st, from) -- the typed text stays the same long enough for the terminal to follow it
    for i = 0, T.SETTLE_TICKS + 1 do step(w, st, from + i) end
end

-- opened with something typed: only the matches come in
w = world()
st = T.newState()
w.open, w.query = true, 'plast'
local all = total(w)
step(w, st)
check('search: only the matching stacks are gathered', #w.inv.term.items == 2 and count(w.inv.term, 'Plastone') == 16296 + 10849
    and #w.inv.refined.items == 1 and #w.inv.chest.items == 1 and #w.inv.spice.items == 1)
check('search: the title says what it shows', w.header == 'Search "plast": 2 stacks')
check('search: only what moved is recorded', st.records.d2 and st.records.d4 and not st.records.d1 and not st.records.d5)

-- typing: nothing moves while the text keeps changing, it is followed once it stays
local m0 = w.moves
for k, text in ipairs({ 'i', 'ir', 'iro', 'iron' }) do
    w.query = text
    step(w, st, 1000 + k)
end
for i = 1, T.SETTLE_TICKS - 1 do step(w, st, 1010 + i) end -- the last key was seen one tick before these
check('typing: not followed key by key (every key would send the stacks back and forth)', w.moves == m0
    and #w.inv.term.items == 2)
step(w, st, 1020)
check('typing: followed once it stayed: the old matches home, the new ones in', #w.inv.term.items == 1
    and count(w.inv.term, 'IronBar') == 473 and count(w.inv.refined, 'Plastone') == 16296 and count(w.inv.chest, 'Plastone') == 10849)
check('typing: the title', w.header == 'Search "iron": 1 stack')
check('typing: the records follow (the iron gathered, the plastone home)', st.records.d5 and not st.records.d2 and not st.records.d4)

-- typed and typed back within the moment: nothing happens
m0 = w.moves
w.query = 'ir'
step(w, st, 1030)
step(w, st, 1031)
w.query = 'iron '
settle(w, st, 1032)
check('typing back: the same search again moves nothing', w.moves == m0 and #w.inv.term.items == 1)

-- what the player puts in stays through a new search; a new search that matches other stacks
table.insert(w.inv.term.items, { id = 77, template = 'Stone', count = 50 })
w.db[77] = 'd77'
w.query = 'spice'
settle(w, st, 1040)
check('new search: the player\'s own stack stays', count(w.inv.term, 'Stone') == 50)
check('new search: the old matches home, the new ones in', count(w.inv.term, 'MelangeSpice') == 6182
    and count(w.inv.term, 'IronBar') == 0 and count(w.inv.chest, 'IronBar') == 473 and #w.inv.spice.items == 0)

-- cleared: everything is gathered again in the order of the names
w.query = ''
settle(w, st, 1050)
local names = {}
for _, it in ipairs(w.inv.term.items) do if it.template ~= 'Stone' then names[#names + 1] = NAMES[it.template] .. ' ' .. it.count end end
check('cleared: every stack gathered again, in the order of the names', #w.inv.term.items == 6
    and table.concat(names, ', ') == 'Iron Ingot 473, Plastone 16296, Plastone 10849, Silicone Block 17973, Spice Melange 6182')
check('cleared: the title says every base again', w.header == 'Every base: 5 stacks from 3 storages in 2 bases')

-- nothing matches: an empty terminal, said in the title
w.query = 'zzz'
settle(w, st, 1060)
check('no match: nothing but the player\'s own stack in the terminal', #w.inv.term.items == 1 and w.header == 'Search "zzz": 0 stacks')

-- closed with a search typed: everything home, the player's stack to this base's storage
w.query = 'plast'
settle(w, st, 1070)
w.open = false
step(w, st, 1080)
check('close with a search: everything home, nothing lost', #w.inv.term.items == 0 and next(st.records) == nil
    and total(w) == all + 50 and count(w.inv.chest, 'Stone') == 50)

-- a stack that fits nowhere (its base is full) doesn't hold up a new search
w = world()
st = T.newState()
w.open, w.query = true, 'silicone'
step(w, st)
w.inv.refined.refuse, w.inv.spice.refuse = true, true
w.query = 'iron'
settle(w, st, 2000)
check('new search: a stack fitting nowhere stays, the new matches come in', count(w.inv.term, 'Silicone') == 17973
    and count(w.inv.term, 'IronBar') == 473 and st.stuck.d1 ~= nil)

-- the window closed and opened again while the stacks were still on their way home: a new search finishes the job first
w = world()
for k = 1, 120 do
    w.inv.spice.items[#w.inv.spice.items + 1] = { id = 500 + k, template = 'IronBar', count = k }
    w.db[500 + k] = 'd' .. (500 + k)
end
w.inv.spice.slots = 200
st = T.newState()
w.open = true
all = total(w)
for i = 1, 3 do step(w, st, 3000 + i) end
w.open = false
step(w, st, 3010) -- 50 of the 125 stacks go home
check('reopened: stacks still on their way home', #w.inv.term.items == 125 - T.MOVES_PER_TICK)
w.open, w.query = true, 'plast'
step(w, st, 3011)
check('reopened: the rest goes home first, nothing gathered meanwhile', #w.inv.term.items == 125 - 2 * T.MOVES_PER_TICK)
step(w, st, 3012)
check('reopened: then only the matches come in', #w.inv.term.items == 2 and count(w.inv.term, 'Plastone') == 16296 + 10849
    and total(w) == all)

-- the window has no box to read just now (still opening, its tab hidden): the search stays as it is
w = world()
st = T.newState()
w.open, w.query = true, 'plast'
step(w, st)
m0 = w.moves
w.query = nil
for i = 1, T.SETTLE_TICKS + 3 do step(w, st, 4000 + i) end
check('no box to read: the search stays, nothing moves', w.moves == m0 and #w.inv.term.items == 2
    and w.header == 'Search "plast": 2 stacks')
w.query = 'plast'
settle(w, st, 4100)
check('the box back with the same text: still nothing moves', w.moves == m0)
w.query = 'iron'
settle(w, st, 4200)
check('the box back with another text: followed', count(w.inv.term, 'IronBar') == 473 and count(w.inv.term, 'Plastone') == 0)

-- a window that could not get a box: the reason is said once, everything is gathered
w = world()
st = T.newState()
w.open, w.why = true, 'the game\'s search box could not be loaded'
for i = 1, 5 do step(w, st, 4300 + i) end
local told = 0
for _, line in ipairs(w.logged) do if line:find('no search box', 1, true) and line:find('could not be loaded', 1, true) then told = told + 1 end end
check('no box made: the reason said once, every stack gathered', told == 1 and #w.inv.term.items == 5)

-- the keyboard: the list changing under the box may take it from the user typing; the quiet ticks after the search's
-- moves give it back
w = world()
st = T.newState()
w.open, w.query, w.focus = true, '', true
step(w, st)
w.stealFocus, w.query = true, 'plast'
settle(w, st, 5000)
check('keyboard: taken by the list changing, given back', w.focus == true and w.refocused == 1 and #w.inv.term.items == 2)
local given = 0
for _, line in ipairs(w.logged) do if line:find('given back', 1, true) then given = given + 1 end end
check('keyboard: said once in the log', given == 1)
for i = 1, 6 do step(w, st, 5100 + i) end
check('keyboard: nothing more once it has it', w.refocused == 1)

-- the user was not typing in the box when the search was applied: its keyboard is not touched
w = world()
st = T.newState()
w.open, w.query, w.focus = true, '', false
step(w, st)
w.stealFocus, w.query = true, 'plast'
settle(w, st, 5200)
check('keyboard: left alone when the user was not typing in the box', w.focus == false and w.refocused == nil)

-- a search of many stacks moves over several ticks: the keyboard comes back after the last of them, not before
w = world()
for k = 1, 120 do
    w.inv.spice.items[#w.inv.spice.items + 1] = { id = 600 + k, template = 'IronBar', count = k }
    w.db[600 + k] = 'd' .. (600 + k)
end
w.inv.spice.slots = 200
st = T.newState()
w.open, w.query, w.focus = true, '', true
for i = 1, 4 do step(w, st, 5300 + i) end
check('many stacks: all gathered first', #w.inv.term.items == 125)
w.stealFocus, w.query = true, 'iron'
local lastMove, firstBack, tick = nil, nil, 5400
for i = 1, T.SETTLE_TICKS + 12 do
    tick = tick + 1
    local before = w.moves
    step(w, st, tick)
    if w.moves ~= before then lastMove = i end
    if w.refocused and not firstBack then firstBack = i end
end
check('many stacks: the search moved them over several ticks', lastMove and lastMove >= T.SETTLE_TICKS + 3)
check('many stacks: the keyboard back only after the last move', firstBack and firstBack > lastMove and w.focus == true)

-- no search box (it could not be made): everything is gathered as before
w = world()
w.g.query = nil
st = T.newState()
w.open = true
step(w, st)
check('no search box: every stack gathered', #w.inv.term.items == 5 and w.header == 'Every base: 5 stacks from 3 storages in 2 bases')

-- where a stack of the terminal goes: a specialized storage (Ice and Blood: it takes only some items) only if it holds the item
local homeStores = {
    { key = 'ammo', slots = 150, specialized = {}, items = { { id = 1, template = 'Darts', count = 40 } } },
    { key = 'bin', slots = 150, specialized = {}, items = {} },
    { key = 'chest', slots = 20, items = {} },
}
local homes = T.homes('Darts', nil, {}, { A = homeStores }, 'A')
check('homes: a specialized storage holding the item first, an empty one never', #homes == 2 and homes[1].key == 'ammo' and homes[2].key == 'chest')
homes = T.homes('Silicone', nil, {}, { A = homeStores }, 'A')
check('homes: a specialized storage not holding the item is left out', #homes == 1 and homes[1].key == 'chest')
homes = T.homes('Silicone', { origin = 'bin', base = 'A' }, { bin = homeStores[2] }, { A = homeStores }, 'A')
check('homes: ... but a recorded stack goes back to where it came from, whatever that is', #homes == 2 and homes[1].key == 'bin')

-- the player's own chests (`own`: named for nothing in the game) are never a place to put a stack, even one holding the item
local ownStores = {
    { key = 'mine', slots = 20, own = true, items = { { id = 1, template = 'Silicone', count = 5 } } },
    { key = 'chest', slots = 20, items = {} },
}
homes = T.homes('Silicone', nil, {}, { A = ownStores }, 'A')
check('homes: a chest of the player\'s own is left out, holding the item or not', #homes == 1 and homes[1].key == 'chest')
homes = T.homes('Silicone', { origin = 'mine', base = 'A' }, { mine = ownStores[1] }, { A = ownStores }, 'A')
check('homes: ... but a stack goes back to its own origin, whatever it is called', #homes == 2 and homes[1].key == 'mine' and homes[2].key == 'chest')

check('title: its name, then its status', T.title(T.newState(), { key = 'x', label = 'Vault' }, 0)
    == 'Vault\nEvery base\'s storage: open it to see it all')

print(string.format('terminal_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
