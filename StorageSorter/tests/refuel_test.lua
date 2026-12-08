-- Offline checks for Scripts/refuel.lua: a refuel session over a fake world (a backpack, a parking inventory, a base storage, a
-- tank), with failures injected at every step. The rule under test: the player's own fuel cells end in the slots they started in
-- whatever happens, and nothing is lost.
--   lua5.4 StorageSorter/tests/refuel_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local R = dofile(here .. '/Scripts/refuel.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

-- w: { bag = { [id] = cell }, sub = {}, store = {}, need (fuel the tank still takes), rate (units a tick), t, journal, subSlots, fail = {...} }
-- A cell: { id, template, amount, slot }. The game's refuel drains the SMALLEST cell in the bag, a tick at a time.
local nextId = 100
local function cell(template, amount, slot) nextId = nextId + 1 return { id = nextId, template = template, amount = amount, slot = slot } end
local function world(o)
    local w = { bag = {}, sub = {}, store = {}, need = o.need or 1000, rate = o.rate or 400, t = 0, journal = nil, subSlots = o.subSlots or 10,
        fail = o.fail or {}, sent = 0, draining = nil, said = nil, calls = {} }
    for _, c in ipairs(o.bag or {}) do w.bag[c.id] = c end
    for _, c in ipairs(o.store or {}) do c.store = 'chest'; w.store[c.id] = c end
    local ops = {}
    local function list(t, pred) local l = {} for _, c in pairs(t) do if not pred or pred(c) then l[#l + 1] = c end end table.sort(l, function(a, b) return a.id < b.id end) return l end
    function ops.own() return list(w.bag, function(c) return not c.staged end) end
    function ops.parkRoom() local n = 0 for _ in pairs(w.sub) do n = n + 1 end return w.subSlots - n end
    function ops.park(c) if w.fail.park == c.id then return false end w.bag[c.id] = nil w.sub[c.id] = c return true end
    function ops.unpark(c)
        if w.fail.unpark == c.id then return false end
        local at = w.sub[c.id]
        if not at then return false end
        for _, o2 in pairs(w.bag) do if o2.slot == c.slot then c = { id = c.id, slot = nil } end end -- the slot is taken: any free one
        w.sub[at.id] = nil
        at.slot = c.slot or 99
        w.bag[at.id] = at
        return true
    end
    function ops.cells() return list(w.store) end
    function ops.stage(c) if w.fail.stage then return false end w.store[c.id] = nil c.staged = true w.bag[c.id] = c return true end
    function ops.unstage(c) if w.fail.unstage then return false end w.bag[c.id] = nil c.staged = nil w.store[c.id] = c return true end
    function ops.amount(id) local c = w.bag[id] or w.store[id] if c then return c.amount end end
    function ops.send()
        w.sent = w.sent + 1
        if w.fail.send then return false, 'the player is not on foot' end
        if w.fail.ignored then return true end -- the game ignores it silently
        local best
        for _, c in pairs(w.bag) do if not best or c.amount < best.amount then best = c end end
        if not best then return true end
        w.draining = best
        if w.need <= 0 then w.said = { full = true } w.draining = nil end
        return true
    end
    function ops.signal() local s = w.said w.said = nil return s end
    function ops.journal(l) if w.fail.journal and l then return false end w.journal = l return true end
    function ops.now() return w.t end
    -- the game drains the cell a tick at a time; a deleted cell when emptied; a signal when the tank fills
    function w.tick()
        w.t = w.t + 1
        local c = w.draining
        if c and w.bag[c.id] then
            local take = math.min(w.rate, c.amount, w.need)
            c.amount, w.need = c.amount - take, w.need - take
            if w.need <= 0 then w.draining, w.said = nil, { relative = 1.0 }
            elseif c.amount <= 0 then w.bag[c.id], w.draining, w.said = nil, nil, { relative = 1 - w.need / 2500 } end
        end
    end
    w.ops = ops
    return w
end

local function run(w, limit)
    local s, why = R.begin(w.ops)
    if not s then return nil, why end
    for _ = 1, limit or 80 do
        if R.step(s, w.ops) == 'done' then return s end
        w.tick()
    end
    return s
end

local function slots(w) local m = {} for _, c in pairs(w.bag) do if not c.staged then m[c.id] = c.slot end end return m end

-- ---- a normal session: the player's emergency cell is parked, the least-fuel cell goes first, all comes back ------------
local mine = cell('FuelCanister_Large', 612.5, 7)
local w = world({ bag = { mine }, store = { cell('FuelCanister_Large', 800, 0), cell('FuelCanister', 120, 0), cell('FuelCanister_Medium', 400, 0) }, need = 500 })
local s = run(w)
check('a session ends', s and s.phase == 'done')
check('the tank got full', s.result == 'full' and w.need == 0)
check('the player\'s own cell never drained and is back in slot 7', mine.amount == 612.5 and w.bag[mine.id] and w.bag[mine.id].slot == 7)
check('nothing of theirs is left parked, the journal is gone', next(w.sub) == nil and w.journal == nil)
local amounts = {}
for _, c in pairs(w.store) do amounts[#amounts + 1] = c.template .. '=' .. c.amount end
table.sort(amounts)
check('the least fuel went first: the 120 is used up, the 400 gave 380 and goes back with 20, the 800 is untouched',
    #amounts == 2 and amounts[1] == 'FuelCanister_Large=800' and amounts[2] == 'FuelCanister_Medium=20')
check('a part-used cell goes back to its storage (none was left staged)', (function() for _, c in pairs(w.bag) do if c.staged then return false end end return true end)())

-- ---- the cells run out before the tank is full ------------------------------------------------------------------------
w = world({ bag = {}, store = { cell('FuelCanister', 200, 0) }, need = 1000 })
s = run(w)
check('cells ran out: the tank is not full, the session says so', s.result == 'cells' and w.need == 800)

-- ---- already full: told by the game -------------------------------------------------------------------------------------
w = world({ bag = { cell('FuelCanister', 150, 2) }, store = { cell('FuelCanister_Large', 800, 0) }, need = 0 })
s = run(w)
check('a full tank is the game\'s word, the cell goes back unused', s.result == 'full' and (function() for _, c in pairs(w.store) do return c.amount == 800 end end)())

-- ---- no word and no drain: not "full" (the request may have been ignored) -------------------------------------------------
w = world({ bag = {}, store = { cell('FuelCanister_Large', 800, 0) }, need = 1000, fail = { ignored = true } })
s = run(w)
check('an ignored request is "nodrain", never "full"', s.result == 'nodrain')
check('and the cell is back in its storage', (function() for _, c in pairs(w.store) do return c.amount == 800 end end)())

-- ---- failures: every one restores the player's cells -------------------------------------------------------------------
local function ownBack(w2, c, slot) return w2.bag[c.id] and w2.bag[c.id].slot == slot and next(w2.sub) == nil end
local a = cell('FuelCanister', 50, 4)
local b = cell('FuelCanister_Large', 800, 9)
w = world({ bag = { a, b }, store = { cell('FuelCanister_Large', 800, 0) }, fail = { stage = true } })
s = run(w)
check('staging fails: failed, and both own cells are back in their slots', s.result == 'failed' and ownBack(w, a, 4) and w.bag[b.id].slot == 9 and w.journal == nil)

a = cell('FuelCanister', 50, 4)
b = cell('FuelCanister_Large', 800, 9)
w = world({ bag = { a, b }, store = { cell('FuelCanister_Large', 800, 0) }, fail = { send = true } })
s = run(w)
check('the request cannot be sent (not on foot): failed with the reason, cells back', s.result == 'failed' and s.why == 'the player is not on foot' and w.bag[a.id].slot == 4 and w.bag[b.id].slot == 9)

a = cell('FuelCanister', 50, 4)
b = cell('FuelCanister_Large', 800, 9)
w = world({ bag = { a, b }, store = { cell('FuelCanister_Large', 800, 0) }, fail = { park = b.id } })
local s2, why = run(w)
check('parking fails partway: nothing started, the first cell is back, the journal is gone', s2 == nil and why:find('parked') and w.bag[a.id] and w.bag[a.id].slot == 4 and w.bag[b.id].slot == 9 and next(w.sub) == nil and w.journal == nil)

w = world({ bag = { cell('FuelCanister', 50, 4), cell('FuelCanister_Large', 800, 9) }, store = { cell('FuelCanister_Large', 800, 0) }, subSlots = 1 })
s2, why = run(w)
check('no room to park: postponed, nothing moved', s2 == nil and why:find('room') and next(w.sub) == nil and w.journal == nil)
w = world({ bag = {}, store = {} })
s2, why = run(w)
check('no cells in the base: nothing to do', s2 == nil and why:find('no fuel cells'))

-- the restore finds its slot taken: any free one, never lost
a = cell('FuelCanister', 50, 4)
w = world({ bag = { a }, store = { cell('FuelCanister_Large', 800, 0) }, need = 100 })
s = R.begin(w.ops)
w.bag[999] = { id = 999, template = 'Water', amount = 1, slot = 4 } -- the player put something in slot 4 meanwhile
for _ = 1, 40 do if R.step(s, w.ops) == 'done' then break end w.tick() end
check('the slot was taken meanwhile: the cell is back in the backpack (any slot), not lost', w.bag[a.id] ~= nil and next(w.sub) == nil)

-- the restore itself fails: the journal stays, and says how many
a = cell('FuelCanister', 50, 4)
w = world({ bag = { a }, store = { cell('FuelCanister_Large', 800, 0) }, need = 100, fail = { unpark = a.id } })
s = run(w)
check('an unparked cell that cannot be put back keeps the journal and is counted', s.stuck == 1 and w.journal ~= nil and w.sub[a.id] ~= nil)

-- abort mid-drain: everything back
a = cell('FuelCanister_Large', 700, 3)
w = world({ bag = { a }, store = { cell('FuelCanister_Large', 800, 0) }, need = 2000, rate = 100 })
s = R.begin(w.ops)
R.step(s, w.ops) w.tick() R.step(s, w.ops)
R.abort(s, w.ops, 'the world is changing')
check('aborted mid-drain: the part-used cell is back in the storage, the own cell in its slot', s.result == 'failed' and w.bag[a.id].slot == 3 and (function() for _, c in pairs(w.bag) do if c.staged then return false end end return true end)())

-- ---- the journal and the recovery after a restart --------------------------------------------------------------------------
local text = R.serialize({ { template = 'FuelCanister_Large', amount = 612.5, slot = 7 }, { template = 'FuelCanister', amount = 50, slot = 4 } })
local entries = R.parse(text)
check('the journal round-trips', #entries == 2 and entries[1].template == 'FuelCanister_Large' and entries[1].amount == 612.5 and entries[2].slot == 4)
check('a damaged line is skipped', #R.parse('; x\nnonsense\nFuelCanister 5 2\n') == 1)
local put = {}
local back, inPlace, missing = R.recover(entries, {
    bagCells = function() return {} end,
    stored = function() return { { id = 1, template = 'FuelCanister', amount = 50.2 }, { id = 2, template = 'Water', amount = 1 }, { id = 3, template = 'FuelCanister_Large', amount = 612.5 }, { id = 4, template = 'FuelCanister_Large', amount = 800 } } end,
    unpark = function(c) put[#put + 1] = c.id .. ':' .. c.slot return true end })
check('recovery puts back the cells that match an entry, to their slots, and no other', back == 2 and inPlace == 0 and missing == 0 and #put == 2 and put[1] == '3:7' and put[2] == '1:4')
back, inPlace, missing = R.recover(entries, { bagCells = function() return {} end, stored = function() return {} end, unpark = function() return true end })
check('entries with no cell left are counted missing (the journal stays)', back == 0 and inPlace == 0 and missing == 2)
put = {}
back, inPlace, missing = R.recover(entries, {
    bagCells = function() return { { id = 9, template = 'FuelCanister_Large', amount = 612.5 }, { id = 8, template = 'FuelCanister', amount = 50 } } end,
    stored = function() return { { id = 3, template = 'FuelCanister_Large', amount = 612.5 }, { id = 1, template = 'FuelCanister', amount = 50 } } end,
    unpark = function(c) put[#put + 1] = c.id return true end })
check('cells already in the backpack (the save came before the parking, or after the restore) are in place: nothing is moved', back == 0 and inPlace == 2 and missing == 0 and #put == 0)

-- the backpack cannot be read: nothing starts (a cell not seen is a cell the game may use)
w = world({ bag = { cell('FuelCanister', 50, 4) }, store = { cell('FuelCanister_Large', 800, 0) } })
w.ops.own = function() return nil end
s2, why = run(w)
check('an unreadable backpack: postponed, nothing moved', s2 == nil and why:find('backpack') and w.journal == nil and next(w.sub) == nil)

-- several cells near the parked amount: the closest one is the one put back (live 2026-12-08: a 799.8 stood in for an 800.0)
put = {}
back, inPlace, missing = R.recover({ { template = 'FuelCanister_Large', amount = 800, slot = 9 } }, {
    bagCells = function() return {} end,
    stored = function() return { { id = 1, template = 'FuelCanister_Large', amount = 799.8 }, { id = 2, template = 'FuelCanister_Large', amount = 800 }, { id = 3, template = 'FuelCanister_Large', amount = 751.1 } } end,
    unpark = function(c) put[#put + 1] = c.id return true end })
check('the cell closest in amount is put back, not the first within the tolerance', back == 1 and put[1] == 2)

-- the journal cannot be written: nothing is moved at all
a = cell('FuelCanister', 50, 4)
w = world({ bag = { a }, store = { cell('FuelCanister_Large', 800, 0) }, fail = { journal = true } })
s2, why = run(w)
check('no journal, no move: the own cell never left the backpack', s2 == nil and why:find('written') and w.bag[a.id] and w.bag[a.id].slot == 4 and next(w.sub) == nil)

print(string.format('refuel_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
