-- Offline checks for Scripts/deposit.lua (Quick Deposit on a Storage Terminal or a Dump), with a fake game: inventories as
-- lists of stacks, the real planner (Scripts/plan.lua) and a runner that makes the moves the planner asks for.
--   lua5.4 StorageSorter/tests/deposit_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local D = dofile(here .. '/Scripts/deposit.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

local function item(name, stack, size) return { name = name, tags = {}, stack = stack or 500, size = size or 1 } end
local CATALOG = { Iron = item('Iron Ingot'), Copper = item('Copper Ingot'), Granite = item('Granite Stone'),
    Battery = item('Battery', 10) }

-- A world: storages { id, base, kind, name, slots, volume, items = { { id, template, count } } } and the backpack.
local function world(spec)
    local w = { stores = {}, moved = {}, messages = {}, logs = {}, sorters = spec.sorters or {}, mayUse = spec.mayUse ~= false,
        refuse = spec.refuse, names = {} }
    for _, s in ipairs(spec.stores) do
        local copy = { id = s.id, base = s.base, kind = s.kind or 'storage', name = s.name or '', slots = s.slots or 45,
            volume = s.volume or 100000, items = {}, inv = s.id }
        for i, it in ipairs(s.items or {}) do copy.items[i] = { slot = i - 1, id = s.id .. '#' .. i, template = it[1], count = it[2] } end
        w.stores[#w.stores + 1] = copy
    end
    w.bag = { id = 'bag', kind = 'output', name = '', slots = 60, volume = 0, items = {}, inv = 'bag' }
    for i, it in ipairs(spec.bag or {}) do w.bag.items[i] = { slot = i - 1, id = 'bag#' .. i, template = it[1], count = it[2] } end
    return w
end

local function game(w, calls)
    local byInv = { bag = w.bag }
    for _, s in ipairs(w.stores) do byInv[s.id] = s end
    local function snapshot(s) -- the planner's view: a copy of the items
        local items = {}
        for i, it in ipairs(s.items) do items[i] = { slot = it.slot, id = it.id, template = it.template, count = it.count } end
        return { id = s.id, kind = s.kind, name = s.name, slots = s.slots, volume = s.volume, items = items, inv = s.inv }
    end
    local g = {}
    function g.player() return 'pc', 'pawn' end
    function g.backpackSource() return not w.noBag and { id = 'bag', inv = 'bag', kind = 'output', name = '', slots = 60, volume = 0 } or nil end
    function g.mayUseBase() return w.mayUse end
    function g.everyStorage()
        local list = {}
        for _, s in ipairs(w.stores) do list[#list + 1] = setmetatable({ base = s.base }, { __index = snapshot(s) }) end
        for _, e in ipairs(list) do e.items, e.kind, e.name = getmetatable(e).__index.items, getmetatable(e).__index.kind, getmetatable(e).__index.name end
        return list
    end
    function g.storages(totem)
        local list = {}
        for _, s in ipairs(w.stores) do if s.base == totem then list[#list + 1] = { id = s.id, inv = s.inv, kind = s.kind, name = s.name } end end
        return list
    end
    function g.read(_, stores)
        local list, byId = {}, {}
        for _, st in ipairs(stores) do list[#list + 1] = snapshot(byInv[st.id]); byId[st.id] = st end
        return list, CATALOG, byId
    end
    function g.isFavorite(_, it) return w.favorites ~= nil and w.favorites[it.id] == true end
    function g.names() return {} end
    function g.refusals() return {} end
    function g.run(_, _, moves)
        calls.runs = (calls.runs or 0) + 1
        local done = 0
        for _, mv in ipairs(moves) do
            local from, to = byInv[mv.from], byInv[mv.to]
            if w.refuse then return done, 'refused' end
            local src
            for _, it in ipairs(from.items) do if it.id == mv.id then src = it end end
            src.count = src.count - mv.count
            local onto
            for _, it in ipairs(to.items) do if it.template == mv.template then onto = it end end
            if onto then onto.count = onto.count + mv.count
            else to.items[#to.items + 1] = { slot = #to.items, id = mv.id .. '>', template = mv.template, count = mv.count } end
            for i = #from.items, 1, -1 do if from.items[i].count == 0 then table.remove(from.items, i) end end
            w.moved[#w.moved + 1] = string.format('%s %d %s -> %s', mv.from, mv.count, mv.template, mv.to)
            done = done + 1
        end
        return done
    end
    function g.showMessage(text) w.messages[#w.messages + 1] = text return true end
    return g
end

local function serve(w, kind, totem)
    local st, calls = D.newState(), {}
    local g = game(w, calls)
    local log = function(text) w.logs[#w.logs + 1] = text end
    check('a request is noted', D.request(st, kind, totem))
    local ticks = 0
    while st.job and ticks < 100 do
        D.step(g, st, log)
        ticks = ticks + 1
    end
    return st, ticks, calls
end
local function bagHas(w, template)
    for _, it in ipairs(w.bag.items) do if it.template == template then return it.count end end
    return 0
end
local function count(w, id, template)
    for _, s in ipairs(w.stores) do
        if s.id == id then for _, it in ipairs(s.items) do if it.template == template then return it.count end end end
    end
    return 0
end

-- ---- what a tap is for -----------------------------------------------------------------------------------------------
local rules = { terminalRow = 'WC_StorageTerminal', storageRows = { MediumStorageContainer_Placeable = true, SpiceSilo_Placeable = true },
    hasSorter = function(totem) return totem == 1 end }
check('a Terminal', D.kind({ row = 'WC_StorageTerminal', name = '', totem = 7 }, rules) == 'terminal')
check('a Terminal is for every base: no sorter needed', D.kind({ row = 'WC_StorageTerminal', name = 'Mine', totem = 2 }, rules) == 'terminal')
check('a storage named Dump in a base with a sorter', D.kind({ row = 'MediumStorageContainer_Placeable', name = 'Dump', totem = 1 }, rules) == 'dump')
check('any case', D.kind({ row = 'SpiceSilo_Placeable', name = ' dump. ', totem = 1 }, rules) == 'dump')
check('a Dump in a base without a sorter is a plain chest', D.kind({ row = 'MediumStorageContainer_Placeable', name = 'Dump', totem = 2 }, rules) == nil)
check('a storage with another name', D.kind({ row = 'MediumStorageContainer_Placeable', name = 'Dump Iron', totem = 1 }, rules) == nil)
check('a storage never renamed', D.kind({ row = 'MediumStorageContainer_Placeable', name = '', totem = 1 }, rules) == nil)
check('the sorter itself, even named Dump', D.kind({ row = 'WC_StorageSorter', name = 'Dump', totem = 1 }, rules) == nil)
check('a build preview', D.kind(nil, rules) == nil)

-- ---- a Terminal: every base's storage is the network, the stacks go into the terminal's own base ----------------------
local function base()
    return {
        stores = {
            { id = 'a-iron', base = 1, name = 'Iron', items = { { 'Iron', 5 } } },
            { id = 'a-plain', base = 1, items = {} },
            { id = 'a-dump', base = 1, name = 'Dump', items = { { 'Granite', 3 } } },
            { id = 'b-copper', base = 2, items = { { 'Copper', 9 } } },
        },
        bag = { { 'Iron', 40 }, { 'Copper', 30 }, { 'Granite', 10 }, { 'Battery', 2 } },
        sorters = { 1 },
    }
end
local w = world(base())
local st, ticks = serve(w, 'terminal', 1)
check('Iron went to "Iron"', count(w, 'a-iron', 'Iron') == 45 and bagHas(w, 'Iron') == 0)
check('Copper, held in another base, went into this base\'s default storage', count(w, 'a-plain', 'Copper') == 30 and bagHas(w, 'Copper') == 0)
check('Granite is only in a Dump (not in the network): it stays', bagHas(w, 'Granite') == 10 and count(w, 'a-dump', 'Granite') == 3)
check('a Battery nobody holds stays', bagHas(w, 'Battery') == 2)
check('nothing stayed that the network holds: no message', #w.messages == 0)
check('the job ended', st.job == nil and ticks <= 3)
check('the Dump and the other base were left as they were', count(w, 'a-dump', 'Granite') == 3 and count(w, 'b-copper', 'Copper') == 9)

-- ---- a Dump: its own base is the network ---------------------------------------------------------------------------------
w = world(base())
serve(w, 'dump', 1)
check('Iron went to "Iron"', count(w, 'a-iron', 'Iron') == 45)
check('Copper is held only in another base: not in the Dump\'s network, it stays', bagHas(w, 'Copper') == 30 and count(w, 'a-plain', 'Copper') == 0)

-- ---- favorites: never taken, never counted as left over ---------------------------------------------------------------------
spec = base()
w = world(spec)
w.favorites = { ['bag#1'] = true, ['bag#4'] = true } -- the Iron stack and the Battery stack (nobody holds Batteries)
st = serve(w, 'terminal', 1)
check('a favorite Iron stack stays in the backpack although "Iron" holds Iron', bagHas(w, 'Iron') == 40 and count(w, 'a-iron', 'Iron') == 5)
check('the other stacks are put away as before', count(w, 'a-plain', 'Copper') == 30 and bagHas(w, 'Copper') == 0)
check('a favorite is not counted as a stack that found no room', #w.messages == 0 and st.job == nil)

spec = base()
spec.stores = { { id = 'a-iron', base = 1, name = 'Iron', slots = 1, volume = 5, items = { { 'Iron', 5 } } } }
w = world(spec)
w.favorites = { ['bag#1'] = true } -- the Iron stack: it would find no room in the full storage and be told about, but it is a favorite
serve(w, 'terminal', 1)
check('a favorite that would find no room is not told about either', #w.messages == 0)
check('the favorite Iron did not move', bagHas(w, 'Iron') == 40 and count(w, 'a-iron', 'Iron') == 5)

-- ---- no room: the stack stays, and the player is told ----------------------------------------------------------------------
local spec = base()
spec.stores = { { id = 'a-iron', base = 1, name = 'Iron', slots = 1, volume = 5, items = { { 'Iron', 5 } } } }
w = world(spec)
serve(w, 'terminal', 1)
check('a full storage takes nothing', bagHas(w, 'Iron') == 40 and count(w, 'a-iron', 'Iron') == 5)
check('told once, in words', #w.messages == 1 and w.messages[1] == 'Quick Deposit: 1 stack stayed in your backpack (no room for it in this base\'s storage)')

-- ---- a part fits: the brim is filled ------------------------------------------------------------------------------------
spec = base()
spec.stores = { { id = 'a-iron', base = 1, name = 'Iron', slots = 45, volume = 12, items = { { 'Iron', 5 } } } }
w = world(spec)
serve(w, 'terminal', 1)
check('the brim is filled (7 more fit), the rest stays and is told', count(w, 'a-iron', 'Iron') == 12 and bagHas(w, 'Iron') == 33 and #w.messages == 1)

-- ---- many stacks: a few moves a tick, until nothing more moves --------------------------------------------------------------
spec = { stores = {}, bag = {}, sorters = { 1 } }
for i = 1, 5 do
    local t = 'T' .. i
    CATALOG[t] = item('Thing ' .. i)
    spec.stores[#spec.stores + 1] = { id = 'a-' .. i, base = 1, name = 'Thing ' .. i, items = { { t, 1 } } }
    spec.bag[#spec.bag + 1] = { t, 7 }
end
w = world(spec)
local keep = D.MOVES
D.MOVES = 2
st, ticks = serve(w, 'terminal', 1)
D.MOVES = keep
check('five stacks, two moves a tick: three ticks of moves and one to see nothing is left', ticks == 4 and #w.moved == 5)
check('every stack arrived', count(w, 'a-1', 'T1') == 8 and count(w, 'a-5', 'T5') == 8 and #w.bag.items == 0)

-- ---- the guards ---------------------------------------------------------------------------------------------------------
local g2 = game(world(base()), {})
local st2 = D.newState()
check('a second tap while one is served does nothing', D.request(st2, 'terminal', 1) and not D.request(st2, 'dump', 1))
check('nothing to note without a kind', not D.request(D.newState(), nil, 1))

spec = base()
spec.mayUse = false
w = world(spec)
st = serve(w, 'terminal', 1)
check('a base the player may not use: nothing moves', #w.moved == 0 and st.job == nil)

spec = base()
w = world(spec)
w.noBag = true
st = serve(w, 'terminal', 1)
check('no backpack: nothing moves', #w.moved == 0 and st.job == nil)

spec = base()
spec.refuse = true
w = world(spec)
st = serve(w, 'terminal', 1)
check('every move refused: the request stops, with the reason in the log', st.job == nil and w.logs[#w.logs] == 'Quick Deposit stopped: refused')

print(string.format('deposit_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
