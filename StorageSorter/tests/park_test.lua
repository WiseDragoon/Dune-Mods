-- Offline checks for Scripts/park.lua (the rules that keep favorites out of the game's own Quick Deposit).
--   lua5.4 StorageSorter/tests/park_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local P = dofile(here .. '/Scripts/park.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

local function item(id, slot, template, count) return { id = id, slot = slot, template = template, count = count or 1 } end
local items = { item(10, 0, 'Ammo', 500), item(11, 3, 'Scanner', 1), item(12, 4, 'Boots', 1), item(13, 61, 'Ring', 1) }
local fav = { [11] = true, [12] = true, [13] = true }
local isFav = function(it) return fav[it.id] == true end

-- ---- what to park ----------------------------------------------------------------------------------------------------------------
local list, left = P.pick(items, isFav, 10)
check('every favorite is picked, in slot order, the rest is not', #list == 3 and list[1].id == 11 and list[3].id == 13 and left == 0)
list, left = P.pick(items, isFav, 2)
check('with room for two, two are picked and one is counted as left', #list == 2 and left == 1)
list, left = P.pick(items, function() return false end, 10)
check('no favorite, nothing to park', #list == 0 and left == 0)
list, left = P.pick(items, isFav, 0)
check('no room, none picked', #list == 0 and left == 3)

-- ---- when to return them ------------------------------------------------------------------------------------------------------------
local sigA = P.signature({ item(10, 0, 'Ammo', 500), item(14, 5, 'Iron', 40) })
local sigB = P.signature({ item(10, 0, 'Ammo', 500) })
check('the signature does not depend on the order and tells a change', P.signature({ item(14, 5, 'Iron', 40), item(10, 0, 'Ammo', 500) }) == sigA and sigA ~= sigB)

local st = P.new()
check('nothing parked, nothing to do', P.isOpen(st) == false and P.step(st, sigA) == false)
P.open(st, { { id = 11, key = '1', template = 'Scanner', slot = 3 } }, sigA)
check('open', P.isOpen(st) == true)
check('the tap: the backpack is still the same, so wait', P.step(st, sigA) == false and P.step(st, sigA) == false)
check('then the game deposits: it changed, wait for it to settle', P.step(st, sigB) == false)
check('one still tick is not enough', P.step(st, sigB) == false)
check('two still ticks: return them', P.step(st, sigB) == true)

st = P.new()
P.open(st, { { id = 11, key = '1', template = 'Scanner', slot = 3 } }, sigA)
local fired
for i = 1, P.TIMEOUT + 2 do
    if P.step(st, sigA) then fired = i break end
end
check('a tap that took nothing: they come back after the timeout', fired == P.TIMEOUT)

st = P.new()
P.open(st, { { id = 11, key = '1', template = 'Scanner', slot = 3 } }, sigA)
P.step(st, sigB) P.step(st, sigA) -- changed, and changed again (the player picked something up)
check('a change that goes on keeps them parked until it is still', P.step(st, sigA) == false and P.step(st, sigA) == true)

-- ---- the return ---------------------------------------------------------------------------------------------------------------------
st = P.new()
P.open(st, { { id = 11, key = '1', template = 'Scanner', slot = 3 }, { id = 12, key = '2', template = 'Boots', slot = 4 } }, sigA)
local remaining, gaveUp = P.returned(st, { [11] = true })
check('one back, one still to return, the park stays open', #remaining == 1 and remaining[1].id == 12 and gaveUp == nil and P.isOpen(st))
remaining, gaveUp = P.returned(st, { [12] = true })
check('all back: the park is over', #remaining == 0 and not P.isOpen(st))

st = P.new()
P.open(st, { { id = 11, key = '1', template = 'Scanner', slot = 3 } }, sigA)
local gave
for i = 1, P.GIVE_UP do
    local _, g = P.returned(st, {})
    if g then gave = i end
end
check('an item that cannot be returned is given up after a number of tries, and reported', gave == P.GIVE_UP and not P.isOpen(st))

-- ---- the journal ----------------------------------------------------------------------------------------------------------------------
local text = P.serialize({ { id = 11, key = '50487605', template = 'Scanner', slot = 3 }, { id = 13, key = '123', template = 'Ring', slot = 61 } })
local back = P.parse(text)
check('the journal reads back', #back == 2 and back[1].key == '50487605' and back[1].template == 'Scanner' and back[1].slot == 3
    and back[2].slot == 61)
check('nothing parked, no journal', P.serialize({}) == '')
check('a damaged journal gives what can be read', #P.parse('; x\nnonsense\n77 Ammo 2\n88 Ammo\n') == 1 and #P.parse(nil) == 0)

-- ---- markers: away while their base is in use, back a few ticks after it stops ------------------------------------------------------
local function marker(id, base, key) return { id = id, key = key or tostring(id), template = 'Healkit', slot = 2, from = 'ab12', list = 'black', base = base } end
st = P.new()
P.open(st, { marker(1, 7) }, nil)
P.open(st, { marker(2, 8) }, nil)
check('more are added to the park under way', P.isOpen(st) and #st.open.parked == 2)
local inUse = { [7] = true }
local needed = function(p) return inUse[p.base] == true end
for _ = 1, P.IDLE + 2 do P.due(st, needed) end
local due = P.due(st, needed)
check('the one of the base not in use is due, the other is not', #due == 1 and due[1].id == 2)
inUse = {}
for _ = 1, P.IDLE - 1 do P.due(st, needed) end
check('the other is due only after IDLE ticks without need', #P.due(st, needed) == 2)
inUse = { [7] = true }
check('a base in use again: not due, the count starts over', #P.due(st, needed) == 1 and st.open.parked[1].idle == 0)
check('nothing parked: nothing due', #P.due(P.new(), needed) == 0)

st = P.new()
P.open(st, { marker(1, 7), marker(2, 8) }, nil)
local left2, gave2 = P.returned(st, { [1] = true }, { marker(1, 7) })
check('one back: the other stays parked, the park stays open', #left2 == 1 and left2[1].id == 2 and gave2 == nil and P.isOpen(st))
for _ = 1, P.GIVE_UP do left2, gave2 = P.returned(st, {}, { st.open and st.open.parked[1] or marker(2, 8) }) end
check('tried again and again, one that cannot go back is given up alone, and the park is over', gave2 and #gave2 == 1 and gave2[1].id == 2 and not P.isOpen(st))
st = P.new()
P.open(st, { marker(1, 7), marker(2, 8) }, nil)
for _ = 1, P.GIVE_UP + 3 do P.returned(st, {}, { st.open.parked[1] }) end
check('a record not tried is not given up', P.isOpen(st) and #st.open.parked == 1 and st.open.parked[1].id == 2)

text = P.serialize({ marker(1, 7, '50487605'), { id = 3, key = '99', template = 'Ring', slot = 61 } }, P.MARKERS_HEADER)
back = P.parse(text)
check('the markers\' journal reads back with chest and list', #back == 2 and back[1].from == 'ab12' and back[1].list == 'black' and back[1].key == '50487605')
check('a favorite\'s line has no chest or list', back[2].from == nil and back[2].list == nil and back[2].slot == 61)
check('the journal of the earlier version still reads', #P.parse('; x\n77 Ammo 2\n') == 1)

print(string.format('park: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
