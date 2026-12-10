-- Offline checks for Scripts/favorites.lua: the favorites list (database ids), its file and its toggle.
--   lua5.4 StorageSorter/tests/favorites_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local F = dofile(here .. '/Scripts/favorites.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

-- The id from the game's 8 bytes (live 2026-12-10: HeavyAmmo's stack read 35 61 02 03 00 00 00 00)
check('an id from its 8 little-endian bytes', F.idOf('\x35\x61\x02\x03\0\0\0\0') == '50487605')
check('the biggest id keeps all its digits', F.idOf('\xff\xff\xff\xff\xff\xff\xff\x7f') == '9223372036854775807')
check('not 8 bytes: no id', F.idOf('\x35\x61') == nil and F.idOf(nil) == nil and F.idOf('') == nil)

local st = F.new()
check('nothing is a favorite at first', not F.has(st, '50487605', 'HeavyAmmo') and F.count(st) == 0)
check('toggling marks it', F.toggle(st, '50487605', 'HeavyAmmo') == true and F.has(st, '50487605', 'HeavyAmmo'))
check('the other part of a split (a new id) is not a favorite', not F.has(st, '62980101', 'HeavyAmmo'))
check('an id handed out again to another item is not a favorite', not F.has(st, '50487605', 'Ammo'))
check('no id, no favorite', not F.has(st, nil, 'HeavyAmmo'))
check('toggling again unmarks it', F.toggle(st, '50487605', 'HeavyAmmo') == false and not F.has(st, '50487605', 'HeavyAmmo')
    and F.count(st) == 0)
F.toggle(st, '90', 'B1C4_Unique_RepairTool1')
F.toggle(st, '7', 'ZantaraSignetRing')
F.toggle(st, '50487605', 'HeavyAmmo')
check('three favorites', F.count(st) == 3)

-- the file
local text = F.serialize(st)
check('the file lists them by id (a number, not a text order), with a note first', text:match('^;[^\n]*\n7 ZantaraSignetRing\n90 B1C4_Unique_RepairTool1\n50487605 HeavyAmmo\n$') ~= nil)
local back = F.parse(text)
check('the file reads back the same', F.count(back) == 3 and F.has(back, '7', 'ZantaraSignetRing') and F.has(back, '90', 'B1C4_Unique_RepairTool1')
    and F.has(back, '50487605', 'HeavyAmmo'))
check('written again it is the same text', F.serialize(back) == text)
check('a missing or empty file is an empty list', F.count(F.parse(nil)) == 0 and F.count(F.parse('')) == 0)
check('lines it does not understand are left out', F.count(F.parse('; note\nnonsense\n12 Iron\n\r\n  34   Copper  \n-5 Bad\n77\n')) == 2)

print(string.format('favorites: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
