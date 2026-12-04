-- Offline checks for Scripts/looks.lua: the sorter's looks list, names, cycling and the looks file.
--   lua5.4 StorageSorter/tests/looks_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local L = dofile(here .. '/Scripts/looks.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

local CIV = '/Game/Dune/Characters/BakedCOIs/CivilianNPCs/SK_Civilian_Common_02_BodyType_2.SK_Civilian_Common_02_BodyType_2'
local AMB = '/Game/Dune/Characters/BakedCOIs/NamedNPCs/SK_Ambrose_Lucifera_Ambrose_Lucifera_BodyType_1.SK_Ambrose_Lucifera_Ambrose_Lucifera_BodyType_1'
check('a named NPC keeps its name once', L.nameOf(AMB) == 'Ambrose Lucifera')
check('a civilian', L.nameOf(CIV) == 'Civilian Common 02')
check('an arena crowd figure', L.nameOf('/Game/Dune/NPCs/VATCrowd/Meshes/ArenaCrowd_07/SM_VAT_ArenaCrowd_07.SM_VAT_ArenaCrowd_07') == 'Arena Crowd 07')
check('a soldier', L.nameOf('/Game/X/SK_Atreides_Assault_BodyType_1.SK_Atreides_Assault_BodyType_1') == 'Atreides Assault')
check('other names stay whole', L.nameOf('/Game/X/SK_Buggy_Chassis.SK_Buggy_Chassis') == 'Buggy Chassis')
check('NPC prefix and cinematic suffix dropped', L.nameOf('/Game/X/SK_NPC_HarkonnenQuartermaster_MorphT.SK_NPC_HarkonnenQuartermaster_MorphT') == 'Harkonnen Quartermaster'
    and L.nameOf('/Game/X/SK_NPC_ArenaWatcher_03.SK_NPC_ArenaWatcher_03') == 'Arena Watcher 03')

local looks = L.list()
local n = #L.CHARACTERS
check('the user\'s 129 characters, nothing else built in', n == 129 and L.BUILT_IN == nil)
check('the container first, then the characters in the user\'s order', #looks == 1 + n and looks[1].path == nil
    and looks[1].name == 'Container' and looks[2].path == L.CHARACTERS[1] and looks[2].name == 'Arena Crowd 01'
    and looks[1 + n].path == L.CHARACTERS[n])
check('every character is on the human skeleton\'s baked meshes (SK_), each once', (function()
    local seen = {}
    for _, p in ipairs(L.CHARACTERS) do
        if seen[p] or not p:match('/SK_[^/]+%.SK_[^/]+$') then return false end
        seen[p] = true
    end
    return true
end)())
check('nothing from the Model Viewer', L.fromPicked == nil)

check('next after the container', L.next(looks, nil).path == L.CHARACTERS[1] and L.next(looks, '').path == L.CHARACTERS[1])
check('next after the last wraps to the container', L.next(looks, L.CHARACTERS[n]).path == nil)
check('an unknown look counts as the container', L.next(looks, '/Game/Gone.Gone').path == L.CHARACTERS[1])
check('previous before the first character is the container', L.previous(looks, L.CHARACTERS[1]).path == nil)
check('previous before the container wraps to the last', L.previous(looks, nil).path == L.CHARACTERS[n] and L.previous(looks, '').path == L.CHARACTERS[n])
check('previous then next comes back', L.next(looks, L.previous(looks, L.CHARACTERS[5]).path).path == L.CHARACTERS[5])
check('positions', L.position(looks, nil) == 1 and L.position(looks, L.CHARACTERS[n]) == n + 1 and L.position(looks, '/Gone') == 1)

check('a key to the centimetre', L.key(1234.4, -56.6, 7.5) == '1234,-57,8')
local map = L.parse(L.serialize({ ['1,2,3'] = CIV, ['-4,5,-6'] = AMB, ['7,8,9'] = '' }))
check('the looks file round-trips, the container left out', map['1,2,3'] == CIV and map['-4,5,-6'] == AMB and map['7,8,9'] == nil)
check('comments and junk are ignored', next(L.parse('; comment\nnot a line\n')) == nil)

-- a moved sorter takes its look along (the user: moving it reset its look)
local chosen, at = { ['1,2,3'] = CIV, ['9,9,9'] = AMB }, {}
check('first seen: nothing to follow', L.follow(chosen, at, 'e1', '1,2,3') == false and chosen['1,2,3'] == CIV)
check('seen again in place: nothing changes', L.follow(chosen, at, 'e1', '1,2,3') == false)
check('moved: its look goes with it', L.follow(chosen, at, 'e1', '4,5,6') == true and chosen['4,5,6'] == CIV and chosen['1,2,3'] == nil)
check('another sorter keeps its own', chosen['9,9,9'] == AMB and L.follow(chosen, at, 'e2', '9,9,9') == false)
chosen['7,7,7'] = AMB -- a stale line where no sorter stands
check('a sorter showing its container moved onto a stale line still shows its container',
    L.follow(chosen, { e3 = '8,8,8' }, 'e3', '7,7,7') == true and chosen['7,7,7'] == nil)
check('a container-look sorter moved where nothing was: nothing to save', L.follow(chosen, { e4 = '1,1,1' }, 'e4', '2,2,2') == false)

print(string.format('looks_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
