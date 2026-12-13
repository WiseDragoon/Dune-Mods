-- Offline checks for Scripts/lists.lua (the Blacklist and Trash chests).
--   lua5.4 StorageSorter/tests/lists_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local L = dofile(here .. '/Scripts/lists.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

-- ---- what a name makes a chest ------------------------------------------------------------------------------------------
check('Blacklist', L.kind('Blacklist') == 'black')
check('any case', L.kind('BLACKLIST') == 'black' and L.kind('blacklist') == 'black' and L.kind('TrAsH') == 'trash')
check('Trash', L.kind('Trash') == 'trash')
check('Trashlist', L.kind('Trashlist') == 'trash')
check('a dot or spaces around it do not matter', L.kind('.Trash.') == 'trash' and L.kind('  Blacklist ') == 'black')
check('two words: not a list', L.kind('Trash list') == nil and L.kind('Black list') == nil and L.kind('Trash Healkit') == nil)
check('a longer name is not a list', L.kind('Trashcan') == nil and L.kind('Blacklisted') == nil and L.kind('Iron Trash') == nil)
check('no name, nothing', L.kind('') == nil and L.kind(nil) == nil)
check('an ordinary name', L.kind('Iron') == nil and L.kind('Dump') == nil)

-- ---- the joined lists -----------------------------------------------------------------------------------------------------
local function chest(list, ...)
    local items = {}
    for _, t in ipairs({ ... }) do items[#items + 1] = { template = t, count = 1 } end
    return { list = list, items = items }
end
do
    local r = L.rules({ chest('black', 'Healkit', 'LightDart') })
    check('blacklist: the kinds inside', r.black.Healkit and r.black.LightDart and next(r.trash) == nil)
    check('rules of no chests are empty', not L.hasAny(L.rules({})) and not L.hasAny(L.rules(nil)))
    check('rules with a kind are not empty', L.hasAny(r))
end
do
    local r = L.rules({ chest('trash', 'Healkit'), chest('trash', 'Dart'), chest('black', 'Iron') })
    check('two Trash chests are joined', r.trash.Healkit and r.trash.Dart)
    check('a Blacklist next to them stays apart', r.black.Iron and not r.trash.Iron and not r.black.Healkit)
end
do
    local r = L.rules({ chest('black', 'Healkit'), chest('black', 'Dart') })
    check('two Blacklist chests are joined', r.black.Healkit and r.black.Dart)
end
do
    local r = L.rules({ chest('black', 'Healkit', 'Iron'), chest('trash', 'Healkit', 'Dart') })
    check('a kind in both is blacklisted', r.black.Healkit == true)
    check('and is not trash', r.trash.Healkit == nil and r.trash.Dart == true)
    check('and is told', r.both.Healkit == true)
end
do
    local r = L.rules({ chest('trash', 'Dart') }, { { list = 'black', template = 'Healkit' }, { list = 'trash', template = 'Iron' } })
    check('parked markers count as the chests\' own', r.black.Healkit and r.trash.Iron and r.trash.Dart)
    local conflict = L.rules({ chest('black', 'Iron') }, { { list = 'trash', template = 'Iron' } })
    check('a parked marker in conflict with a chest: black wins', conflict.black.Iron and not conflict.trash.Iron)
end
do -- a parked marker counts only while its chest is still a chest of its kind
    local chests = { { key = 'c1', list = 'black', items = {} }, { key = 'c2', list = 'trash', items = {} } }
    local parked = { { from = 'c1', list = 'black', template = 'Healkit' }, { from = 'c2', list = 'trash', template = 'Iron' } }
    local r = L.rules(chests, parked)
    check('the chest is there: its parked markers count', r.black.Healkit and r.trash.Iron)
    r = L.rules({ chests[2] }, parked)
    check('the chest was dismantled: its markers no longer count', r.black.Healkit == nil and r.trash.Iron == true)
    r = L.rules({ { key = 'c1', list = 'trash', items = {} }, chests[2] }, parked)
    check('the chest was renamed to the other kind: the old kind no longer counts', r.black.Healkit == nil)
end
check('a stack with no template is left out', not L.hasAny(L.rules({ { list = 'trash', items = { {} } } })))
check('a chest of no kind adds nothing', not L.hasAny(L.rules({ { list = nil, items = { { template = 'Iron' } } } })))

-- ---- marking the stacks -----------------------------------------------------------------------------------------------------
do
    local rules = L.rules({ chest('black', 'Healkit'), chest('trash', 'Scrap') })
    local storages = {
        { id = 'dump', kind = 'storage', name = 'Dump', items = { { template = 'Healkit', count = 5 }, { template = 'Iron', count = 9 }, { template = 'Scrap', count = 2 } } },
        { id = 'out', kind = 'output', name = '', items = { { template = 'Healkit', count = 5 }, { template = 'Scrap', count = 1 } } },
    }
    L.mark(storages, rules)
    local d, o = storages[1].items, storages[2].items
    check('a blacklisted stack in a Dump is marked', d[1].list == 'black')
    check('an ordinary stack is not', d[2].list == nil)
    check('a trash-listed stack in a Dump is marked', d[3].list == 'trash')
    check('machine outputs are never marked', o[1].list == nil and o[2].list == nil)
    L.mark(storages, L.rules({}))
    check('marks are redone each time: the old ones go', d[1].list == nil and d[3].list == nil)
end

-- ---- what goes to a bin --------------------------------------------------------------------------------------------------------
do
    local scrap = { ScrapIron = true, ScrapSteel = true }
    local rules = L.rules({ chest('trash', 'Healkit'), chest('black', 'ScrapSteel') })
    local set = L.trashSet(rules, scrap)
    check('scrap and trash together', set.ScrapIron and set.Healkit)
    check('a blacklisted scrap is not sent', set.ScrapSteel == nil)
    check('trash only (scrap off)', L.trashSet(rules, nil).Healkit and L.trashSet(rules, nil).ScrapIron == nil)
    check('scrap only (no lists)', L.trashSet(L.rules({}), scrap).ScrapIron == true)
    check('nothing to send: nil', L.trashSet(L.rules({}), nil) == nil)
end

-- ---- is any of it there ----------------------------------------------------------------------------------------------------------
do
    local stores = { { items = { { template = 'Iron' } } }, { items = { { template = 'Healkit' } } } }
    check('a stack of a listed kind is found', L.holdsAny(stores, { Healkit = true }))
    check('none of the kinds: not found', not L.holdsAny(stores, { Darts = true }) and not L.holdsAny({}, { Healkit = true }))
end

-- ---- what changed, for the log ---------------------------------------------------------------------------------------------------
do
    local a = L.rules({ chest('black', 'Healkit'), chest('trash', 'Iron') })
    local b = L.rules({ chest('black', 'Healkit', 'Dart'), chest('trash', 'Silk') })
    local text, removed = L.diff(a, b)
    check('diff: what was added and removed, by list', text == 'blacklist +Dart; trash +Silk -Iron' and removed == true)
    check('diff: nothing changed', L.diff(a, a) == nil)
    text, removed = L.diff(L.empty(), a, function(t) return t:upper() end)
    check('diff: names go through the name function, nothing removed', text == 'blacklist +HEALKIT; trash +IRON' and removed == false)
    local many = { chest('trash', 'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h') }
    text = L.diff(L.empty(), L.rules(many))
    check('diff: more than six names are cut', text == 'trash +a +b +c +d +e +f and 2 more added')
end

-- ---- the log line -----------------------------------------------------------------------------------------------------------------
check('summary', L.summary(L.rules({ chest('black', 'A', 'B'), chest('trash', 'C') })) == 'blacklist: 2 kinds, trash: 1 kind')
check('summary of a kind in both', L.summary(L.rules({ chest('black', 'A'), chest('trash', 'A') })):find('1 in both', 1, true) ~= nil)

print(string.format('lists_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
