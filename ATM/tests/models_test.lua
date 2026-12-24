-- Offline checks for Scripts/models.lua: the ATM's models in the user's order, cycling and the models file.
--   lua5.4 ATM/tests/models_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'ATM'
local M = dofile(here .. '/Scripts/models.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

local L = M.LIST
check('nine models', #L == 9)
check('the user\'s order: the faction console first, the CHOAM terminal, the three Harkonnen ones, the smugglers\', '
    .. 'the Atreides one, then Urbano Montag and Landsraad Dyvetz',
    L[1].path:find('SM_Env_Prop_Neut_Console_FactionTrainer', 1, true) and L[2].path:find('Choam_Terminal_Comms01', 1, true)
    and L[3].path:find('Hark_Terminal_Comms01', 1, true) and L[4].path:find('Hark_Terminal_Comms02', 1, true)
    and L[5].path:find('Hark_Terminal_Comms03', 1, true) and L[6].path:find('Smug_Terminal_Comms01', 1, true)
    and L[7].path:find('Atre_Terminal_Comms_01', 1, true) and L[8].path:find('SK_Urbano_Montag', 1, true)
    and L[9].path:find('SK_Landsraad_Dyvetz', 1, true))
check('every path is a full object path (package.name, name repeated)', (function()
    for _, m in ipairs(L) do
        local pkg, name = m.path:match('^(/Game/.+)/([^/.]+)%.([^/.]+)$')
        local tail = m.path:match('/([^/]+)$')
        local a, b = tail:match('^([^.]+)%.([^.]+)$')
        if not (pkg and a and a == b) then return false end
    end
    return true
end)())
check('terminals are static meshes, the two people characters', (function()
    for i, m in ipairs(L) do
        local want = i <= 7 and 'static' or 'character'
        if m.kind ~= want then return false end
        if (want == 'static') ~= (m.path:match('/SM_[^/]+$') ~= nil) then return false end
    end
    return true
end)())
check('every model has a name and bounds standing on its pivot, the front (+Y) the deeper side', (function()
    for _, m in ipairs(L) do
        local b = m.bounds
        if not (m.name ~= '' and #b == 6 and b[1] < b[2] and b[3] < b[4] and b[5] < b[6]) then return false end
        if math.abs(b[5]) > 1 then return false end      -- on its pivot, within a centimetre
        if math.abs(b[1] + b[2]) > 1 then return false end -- centred left to right
        if b[4] <= -b[3] then return false end             -- reaches further to the front than to the back
    end
    return true
end)())

-- the boxes: the Faction Console as measured (X -65..65, Y -32..46.3, Z 0..197.4)
local fc = M.box(L[1])
check('a box is the bounds', fc.center.x == 0 and math.abs(fc.center.y - 7.15) < 1e-9 and math.abs(fc.center.z - 98.7) < 1e-9
    and fc.half.x == 65 and math.abs(fc.half.y - 39.15) < 1e-9 and math.abs(fc.half.z - 98.7) < 1e-9)
local fm = M.box(L[1], 5)
check('a margin grows every side but the floor', fm.half.x == 70 and math.abs(fm.half.y - 44.15) < 1e-9
    and math.abs(fm.center.z - 101.2) < 1e-9 and math.abs(fm.half.z - 101.2) < 1e-9 and fm.center.z - fm.half.z == 0)
local hk2 = M.box(L[4])
check('a model reaching under its pivot boxes from the floor', math.abs(hk2.center.z - hk2.half.z) < 1e-9)
local person = M.box(L[8])
check('a character is a person-sized box, not its T-pose', person.half.x == 30 and person.half.z == 92 and person.center.z == 92)

check('title: the name given in Manage first', M.title(L[1], 'Guild Bank') == 'Guild Bank' and M.title(L[8], 'Bob') == 'Bob')
check('title: a character is called by its name, a terminal "ATM"', M.title(L[8], '') == 'Urbano Montag'
    and M.title(L[9]) == 'Velma Udec' and M.title(L[3], '') == 'ATM' and M.title(nil, nil) == 'ATM')
check('the woman is Velma Udec, though her mesh is filed as Landsraad Dyvetz', L[9].name == 'Velma Udec'
    and L[9].path:find('Landsraad_Dyvetz', 1, true))
check('the characters speak, each in their own conversation; the terminals are silent in Urbano\'s', (function()
    for _, m in ipairs(L) do
        local bank, spoken = M.bank(m)
        if spoken ~= (m.kind == 'character') or bank.tree:find('smwql', 1, true) and m.name ~= 'Velma Udec' then return false end
    end
    return M.bank(L[9]).tree:find('smwql', 1, true) and M.bank(L[8]).tree:find('nf7w0', 1, true) and M.HIDDEN_BODY == L[8].path
end)())
check('get: the model by path, the default otherwise', M.get(L[6].path) == L[6] and M.get(nil) == L[1] and M.get('/x.y') == L[1])

-- the hum (2026-11-30): the game's ambient rules list six of the seven terminals; the item's own part and row (what a
-- placed ATM and its build preview appear as) must be the silent one
check('six terminals hum, Harkonnen Terminal 2 does not, the characters are no meshes of the rules', (function()
    for i, m in ipairs(L) do if (m.hums == true) ~= (i <= 7 and i ~= 4) then return false end end
    return true
end)())
-- WiseCore/pieces.lua (plain data, loaded with no globals as WiseCore loads it): the model WiseCore gives the build
-- preview and every new ATM (and the row's model, which picks the decal overlay)
local pieces = load(io.open(here .. '/WiseCore/pieces.lua'):read('a'), 'pieces.lua', 't', {})()
local atm = pieces[1]
check('pieces.lua: one piece, WC_ATM, on the Small Storage Container', #pieces == 1 and atm.row == 'WC_ATM'
    and atm.base == 'SpiceSilo_Placeable')
local part = atm.model and atm.model.part == 'SM_Base' and atm.model.mesh
check('pieces.lua: its model is one of the ATM\'s terminals that does not hum', part and M.get(part).path == part
    and M.get(part).kind == 'static' and not M.get(part).hums)
check('pieces.lua: the container\'s crate body is hidden', atm.hide and atm.hide[1] == 'SkeletalMeshComponent')
check('the front is +Y: speakers turn 90 degrees from the piece', M.FRONT_YAW == 90)

check('index: the default for nothing or an unknown path', M.index(nil) == 1 and M.index('') == 1 and M.index('/Game/Gone.Gone') == 1)
check('index of each', M.index(L[5].path) == 5 and M.index(L[9].path) == 9)
check('next after the default', M.next(nil).path == L[2].path and select(2, M.next(nil)) == 2)
check('next after the last wraps to the first', M.next(L[9].path).path == L[1].path)
check('previous before the first wraps to the last', M.previous(nil).path == L[9].path and select(2, M.previous(L[1].path)) == 9)
check('previous then next comes back', M.next(M.previous(L[4].path).path).path == L[4].path)
check('nine presses go all the way round', (function()
    local p = L[3].path
    for _ = 1, 9 do p = M.next(p).path end
    return p == L[3].path
end)())

check('a key to the centimetre', M.key(1234.4, -56.6, 7.5) == '1234,-57,8')
local map = M.parse(M.serialize({ ['1,2,3'] = L[2].path, ['-4,5,-6'] = L[9].path, ['7,8,9'] = '', ['5,5,5'] = L[1].path }))
check('the models file round-trips, the default and empty ones left out', map['1,2,3'] == L[2].path
    and map['-4,5,-6'] == L[9].path and map['7,8,9'] == nil and map['5,5,5'] == nil)
check('comments and junk are ignored', next(M.parse('; comment\nnot a line\n')) == nil)

-- a moved ATM takes its model along
local chosen, at = { ['1,2,3'] = L[3].path, ['9,9,9'] = L[8].path }, {}
check('first seen: nothing to follow', M.follow(chosen, at, 'e1', '1,2,3') == false and chosen['1,2,3'] == L[3].path)
check('seen again in place: nothing changes', M.follow(chosen, at, 'e1', '1,2,3') == false)
check('moved: its model goes with it', M.follow(chosen, at, 'e1', '4,5,6') == true and chosen['4,5,6'] == L[3].path
    and chosen['1,2,3'] == nil)
check('another ATM keeps its own', chosen['9,9,9'] == L[8].path and M.follow(chosen, at, 'e2', '9,9,9') == false)

print(string.format('models_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
