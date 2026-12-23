-- Offline test for WiseCore/Scripts/pieces.lua (the piece files): lua5.4 WiseCore/tests/pieces_test.lua
local P = dofile('WiseCore/Scripts/pieces.lua')
local passed, failed = 0, 0
local function check(cond, what)
    if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end
end

local function good()
    return { row = 'WC_Test', base = 'SpiceSilo_Placeable', name = 'Test', section = 'Storage' }
end
local function bad(change, what)
    local p = good()
    change(p)
    check(#P.check(p) > 0, 'refused: ' .. what)
end

check(#P.check(good()) == 0, 'the smallest piece is fine')
local full = good()
full.unlock, full.cost, full.icon = 'BasicContainer_Patent', { IronBar = 10, AluminiumBar = 20 }, 'Icons/T.png'
full.model = { mesh = '/Game/A/B.B', part = 'SM_Base', location = { 0, 0, 1 }, rotation = { 0, 90, 0 }, scale = { 1, 1, 1 } }
full.hide, full.values = { 'SkeletalMeshComponent' }, { m_InventoryMaxItemCount = 0, m_bCanConnectToInventoryCircuit = false }
full.placement = { box = { offset = { 0, 7, 105 }, extent = { 65, 39, 95 } }, corners = { { -65, -32 }, { 65, 46 } } }
check(#P.check(full) == 0, 'every field, well formed, is fine: ' .. table.concat(P.check(full), '; '))

full.previewMeshes = { '/Game/A/Arm.Arm', '/Game/A/Claws.Claws' }
check(#P.check(full) == 0, 'previewMeshes: a list of /Game paths is fine: ' .. table.concat(P.check(full), '; '))
bad(function(p) p.previewMeshes = {} end, 'previewMeshes that is empty')
bad(function(p) p.previewMeshes = '/Game/A/Arm.Arm' end, 'previewMeshes that is not a list')
bad(function(p) p.previewMeshes = { 'SM_Arm' } end, 'a preview mesh that is not a /Game path')
bad(function(p) p.previewMeshes = { '/Game/A/Arm.Arm', 7 } end, 'a preview mesh that is not a string')
bad(function(p) p.previewMeshes = {} for i = 1, 17 do p.previewMeshes[i] = '/Game/A/B' .. i .. '.B' .. i end end, 'more than 16 preview meshes')
full.previewMeshes = nil

full.placementGate = true
check(#P.check(full) == 0, 'placementGate = true is fine')
bad(function(p) p.placementGate = 'yes' end, 'placementGate that is not a boolean')

bad(function(p) p.row = 'ATM' end, 'a row without the WC_ prefix (NBS names, the game\'s rows)')
bad(function(p) p.row = 'WC_Lift_2' end, 'a row ending in _<digits> (an FName number: the name would not match)')
bad(function(p) p.row = 'WC_A-B' end, 'a row with other characters')
bad(function(p) p.row = 'WC_1x1' end, 'a row whose name starts with a digit after WC_')
bad(function(p) p.base = nil end, 'no base')
bad(function(p) p.name = '' end, 'an empty name')
bad(function(p) p.section = nil end, 'no section')
bad(function(p) p.cost = { IronBar = 0 } end, 'a cost of 0')
bad(function(p) p.cost = { IronBar = 2.5 } end, 'a fractional cost')
bad(function(p) p.cost = {} end, 'an empty cost')
bad(function(p) p.icon = '../Other/x.png' end, 'an icon outside the mod folder')
bad(function(p) p.icon = 'C:/x.png' end, 'an absolute icon path')
bad(function(p) p.icon = 'Icons/x.jpg' end, 'an icon that is not a PNG')
bad(function(p) p.model = { mesh = 'SM_Thing' } end, 'a model that is not a /Game path')
bad(function(p) p.model = { mesh = '/Game/A/B.B', location = { 0, 0 } } end, 'a model location with two numbers')
bad(function(p) p.hide = { 'Bad Name' } end, 'a hidden part with a space')
bad(function(p) p.values = { m_DisplayName = 'x' } end, 'a value that is a string (only numbers and booleans)')
bad(function(p) p.values = { RowStruct = 1 } end, 'a value that is not an m_ field')
bad(function(p) p.placement = { box = { offset = { 0, 0 } } } end, 'a placement box without an extent')
bad(function(p) p.placement = { corners = { { 1, 2, 3 } } } end, 'a corner with three numbers')
bad(function(p) p.iconFrom = 'Some Row' end, 'an iconFrom that is not a row name')
bad(function(p) p.icon, p.iconFrom = 'Icons/T.png', 'SomeRow' end, 'both icon and iconFrom')
bad(function(p) p.tables = {} end, 'an empty tables list')
bad(function(p) p.tables = { { path = 'DT_X', from = 'Row' } } end, 'a table path that is not a /Game path')
bad(function(p) p.tables = { { path = '/Game/D/DT_X.DT_X' } } end, 'a table without a from row')
bad(function(p) p.tables = { { path = '/Game/D/DT_X.DT_X', from = 'Row', values = { m_Name = 'x' } } } end, 'a table value that is a string')
local good2 = good()
good2.iconFrom, good2.tables = 'MTX_Row_Placeable', { { path = '/Game/D/DT_X.DT_X', from = 'Row', values = { m_Rate = 0, m_bOn = false } } }
check(#P.check(good2) == 0, 'iconFrom and tables, well formed, are fine: ' .. table.concat(P.check(good2), '; '))

-- ---- enabled mods and files -----------------------------------------------------------------------------------------
local files = {}
local function read(path) return files[path] end
files['/L/State/active-mods.txt'] = 'WPS_Framework : 1\nATM : 1\nOff : 0\nDupe : 1\nBroken : 1\nNoPieces : 1\n'
check(table.concat(P.enabledMods('/L/Mods', read), ',') == 'WPS_Framework,ATM,Dupe,Broken,NoPieces', 'enabled mods, in order')
files['/L/Mods/ATM/WiseCore/pieces.lua'] = [[return { { row = 'WC_ATM', base = 'SpiceSilo_Placeable', name = 'ATM', section = 'Storage' },
    { row = 'Bad', base = 'X', name = 'X', section = 'Storage' } }]]
files['/L/Mods/Off/WiseCore/pieces.lua'] = [[return { { row = 'WC_Off', base = 'X', name = 'X', section = 'Storage' } }]]
files['/L/Mods/Dupe/WiseCore/pieces.lua'] = [[return { { row = 'WC_ATM', base = 'X', name = 'Other', section = 'Storage' } }]]
files['/L/Mods/Broken/WiseCore/pieces.lua'] = [[return { os.exit() }]]
local found, notes = P.collect('/L/Mods', read)
check(#found == 1 and found[1].piece.row == 'WC_ATM' and found[1].mod == 'ATM' and found[1].dir == '/L/Mods/ATM',
    'one piece found: the ATM\'s (the disabled mod\'s left out)')
local text = table.concat(notes, '\n')
check(text:find('ATM piece 2 (Bad) skipped: row', 1, true), 'a bad piece is skipped and named: ' .. text)
check(text:find('WC_ATM is already defined by ATM', 1, true), 'a second mod using the same row is refused')
check(text:find('Broken/WiseCore/pieces.lua: error', 1, true), 'a piece file has no globals (os.exit is not there)')
check(not text:find('NoPieces', 1, true), 'a mod without pieces is not mentioned')

files['/L/State/active-mods.txt'] = nil
files['/L/Mods/mods.txt'] = 'ATM : 1\n'
check(#P.collect('/L/Mods', read) == 1, 'UE4SS\'s own mods.txt when the launcher\'s list is not there')
files['/L/Mods/mods.txt'] = nil
local none, why = P.collect('/L/Mods', read)
check(#none == 0 and why[1]:find('no list of enabled mods', 1, true), 'no list at all: nothing, and it says so')

files['/x/WiseCore/pieces.lua'] = 'return {'
local list, err = P.loadFile('/x/WiseCore/pieces.lua', read)
check(list == nil and err:find('syntax', 1, true), 'a syntax error is reported')
files['/x/WiseCore/pieces.lua'] = 'return 5'
check(select(2, P.loadFile('/x/WiseCore/pieces.lua', read)):find('list of pieces', 1, true), 'a file returning no list')

-- settings in a piece file: [<mod id>] of <mod>/mod.ini, whole numbers kept in range, the default otherwise
files['/L/Mods/Gate/WiseCore/pieces.lua'] = [[return { { row = 'WC_Gate', base = 'SpiceSilo_Placeable', name = 'Gate', section = 'Storage',
    values = { m_PowerConsumption = setting('ConsolePower', 500, 0, 1000) } } }]]
local function power(ini)
    files['/L/Mods/Gate/mod.ini'] = ini
    local l, e = P.loadFile('/L/Mods/Gate/WiseCore/pieces.lua', read, 'Gate')
    return l and l[1].values.m_PowerConsumption, e
end
check(power(nil) == 500, 'no mod.ini: the default')
check(power('[Gate]\nOther=3\n') == 500, 'no such key: the default')
check(power('[Gate]\nConsolePower=250\n') == 250, 'a value')
check(power('[Gate]\nConsolePower=0\n') == 0, 'zero is a value, not a missing one')
check(power('[Gate]\nConsolePower=9000\n') == 1000 and power('[Gate]\nConsolePower=-5\n') == 0, 'kept between min and max')
check(power('[Gate]\nConsolePower=333.7\n') == 333, 'a whole number')
check(power('[Gate]\nConsolePower=lots\n') == 500 and power('[Gate]\nConsolePower=\n') == 500, 'not a number: the default')
check(power('[Other]\nConsolePower=250\n[Gate]\n') == 500, 'another mod\'s section is not read')
check(power('; ConsolePower=250\n[Gate]\n; ConsolePower=250\nConsolePower = 120 \n') == 120, 'comments skipped, spaces around = allowed')
check(power('[Gate]\r\nConsolePower=77\r\n') == 77, 'Windows line ends')
local noMod = P.loadFile('/L/Mods/Gate/WiseCore/pieces.lua', read)
check(noMod and noMod[1].values.m_PowerConsumption == 500, 'loadFile without a mod id: every setting is its default')
files['/L/Mods/Bad/WiseCore/pieces.lua'] = [[return { { row = 'WC_Bad', base = 'X', name = 'X', section = 'Storage', values = { m_A = setting('A', 1.5, 0, 9) } } }]]
check(select(2, P.loadFile('/L/Mods/Bad/WiseCore/pieces.lua', read, 'Bad')):find('error', 1, true), 'a setting call with a fractional default is an error, reported')

do -- Portals' own file: the console's power comes from its mod.ini (the shipped one: the default)
    local pf = io.open('Portals/WiseCore/pieces.lua')
    if pf then
        local text = pf:read('a')
        pf:close()
        local function consolePower(ini)
            local l = assert(P.loadFile('/M/Portals/WiseCore/pieces.lua', function(path)
                return ({ ['/M/Portals/WiseCore/pieces.lua'] = text, ['/M/Portals/mod.ini'] = ini })[path]
            end, 'Portals'))
            for _, piece in ipairs(l) do if piece.row == 'WC_PortalConsole' then return piece.values.m_PowerConsumption end end
        end
        check(consolePower(nil) == 500 and consolePower('[Portals]\nConsolePower=120\n') == 120, 'the Portal Console\'s power follows [Portals] ConsolePower')
        check(consolePower('[Portals]\nConsolePower=0\n') == 0 and consolePower('[Portals]\nConsolePower=7000\n') == 1000, 'it can be 0, and is at most 1000')
    end
end

-- the shipped piece files are all valid (every <Mod>/WiseCore/pieces.lua in the repository)
local shipped = {}
for line in io.popen('ls -d */WiseCore/pieces.lua 2>/dev/null'):lines() do shipped[#shipped + 1] = line:match('^([^/]+)/') end
check(#shipped >= 2, 'piece files found: ' .. table.concat(shipped, ', '))
local rows = {}
for _, mod in ipairs(shipped) do
    local f = io.open(mod .. '/WiseCore/pieces.lua')
    local pieces = assert(P.loadFile(mod .. '/WiseCore/pieces.lua', function() return f:read('a') end))
    f:close()
    for i, p in ipairs(pieces) do
        local problems = P.check(p)
        check(#problems == 0, mod .. ' piece ' .. i .. ' is valid: ' .. table.concat(problems, '; '))
        check(not rows[p.row], mod .. ' piece ' .. tostring(p.row) .. ': its row is not used by another mod (' .. tostring(rows[p.row]) .. ')')
        rows[p.row] = mod
    end
end

-- every mod shipping WiseCore pieces requires WiseCore and no longer NBS Core (a multi-line requires list slipped
-- past an edit once: Model Viewer 0.4.0-0.4.4 and Blood Tanks 0.3.0 still asked the launcher for NBS Core)
for _, mod in ipairs(shipped) do
    local f = io.open(mod .. '/mod.json')
    local manifest = f and f:read('a') or ''
    if f then f:close() end
    check(manifest:find('"id"%s*:%s*"WiseCore"') ~= nil, mod .. '/mod.json requires WiseCore')
    check(manifest:find('"NBSCore"') == nil, mod .. '/mod.json no longer names NBSCore (requires or loadAfter)')
end

-- the row files (<Mod>/WiseCore/rows.lua): a list of row edits
local ITEMS, MODULES = '/Game/Dune/Systems/Items/CDT_BaseItems.CDT_BaseItems', '/Game/Dune/Systems/Vehicles/Modules/DT_Modules.DT_Modules'
local function edit() return { tables = { ITEMS }, row = 'Part_7', from = 'Part_6' } end
local function badEdit(change, what)
    local e = edit()
    change(e)
    check(#P.checkRow(e) > 0, 'row edit refused: ' .. what)
end
check(#P.checkRow(edit()) == 0, 'the smallest row edit (a copy) is fine')
local fullEdit = { tables = { ITEMS, MODULES }, row = 'OrnithopterTransportEngine_7', from = 'OrnithopterTransportEngine_6',
    values = { m_Weight = 2, m_bFlag = true, bIsDeprecated = false, ['Weapon.m_Range'] = 5 }, tags = { ['StaticData.ItemTags'] = { 'Items.A.B' } }, text = { ['StaticData.Name'] = 'Dropship Drive', Name = 'x' },
    soft = { m_StaticMesh = '/Game/A/B.B', m_StaticWeaponCollisionOverride = '/Game/A/B.B' } }
check(#P.checkRow(fullEdit) == 0, 'every field, well formed, is fine: ' .. table.concat(P.checkRow(fullEdit), '; '))
check(#P.checkRow({ tables = { MODULES }, row = 'A_7', soft = { m_StaticMesh = '/Game/A/B.B' } }) == 0, 'an edit without a copy is fine')
badEdit(function(e) e.tables = nil end, 'no tables')
badEdit(function(e) e.tables = {} end, 'an empty list of tables')
badEdit(function(e) e.tables = { 'CDT_BaseItems' } end, 'a table that is not a /Game path')
badEdit(function(e) e.tables = { ITEMS, ITEMS, ITEMS, ITEMS, ITEMS } end, 'five tables')
badEdit(function(e) e.row = nil end, 'no row')
badEdit(function(e) e.row = 'Part 7' end, 'a row name with a space')
badEdit(function(e) e.from = 'Part_7' end, 'a copy of itself')
badEdit(function(e) e.from = 'Part-6' end, 'a copy source with a dash')
badEdit(function(e) e.values = { Weight = 2 } end, 'a value field not starting with m_')
badEdit(function(e) e.values = { m_Weight = 'heavy' } end, 'a value that is not a number or boolean')
badEdit(function(e) e.values = { ['m_Weapon.Range'] = 2 } end, 'a value path that does not end in a field starting with m_')
badEdit(function(e) e.values = { ['Weapon..m_Range'] = 2 } end, 'a value path with an empty step')
badEdit(function(e) e.objects = { ['StaticData.InfoCard'] = 'DA_Card' } end, 'an object reference that is not a /Game path')
check(#P.checkRow({ tables = { ITEMS }, row = 'Part_7', objects = { ['StaticData.InfoCard'] = '/Game/A/DA_B.DA_B' } }) == 0, 'an object reference is an edit of its own')
badEdit(function(e) e.text = { ['StaticData.Name'] = '' } end, 'an empty text')
badEdit(function(e) e.text = { ['StaticData..Name'] = 'x' } end, 'a text path with an empty step')
badEdit(function(e) e.text = { ['StaticData.Name'] = string.rep('x', 401) } end, 'a text over 400 characters')
badEdit(function(e) e.soft = { m_StaticMesh = 'SM_Drive' } end, 'a soft reference that is not a /Game path')
badEdit(function(e) e.soft = { ['m_A..m_B'] = '/Game/A/B.B' } end, 'a soft path with an empty step')
badEdit(function(e) e.ids = { ['m_A.m_Slots'] = { list = 'm_List', add = 'Shield' } } end, 'an id without the one it goes with')
badEdit(function(e) e.ids = { ['m_A.m_Slots'] = { list = 'm_List', add = 'Shield', with = 'Shield' } } end, 'an id that goes with itself')
badEdit(function(e) e.ids = { ['m_A.m_Slots'] = 'Shield' } end, 'an id with no list')
badEdit(function(e) e.ids = { ['m_A.m_Items'] = { add = 'Held', instead = 'OneShot' } } end, 'an id in the place of another without its field')
badEdit(function(e) e.ids = { ['m_A.m_Items'] = { id = 'TemplateId', add = 'Held', instead = 'Held' } } end, 'an id in its own place')
badEdit(function(e) e.ids = { ['m_A.m_Items'] = { id = 'TemplateId', add = 'Held', instead = 'OneShot', with = 'Boost_6' } } end, 'an id added and replaced at once')
check(#P.checkRow({ tables = { MODULES }, row = 'Hulk', ids = { ['m_A.m_Items'] = { id = 'TemplateId', add = 'Held', instead = 'OneShot' } } }) == 0,
    'an id in the place of another')
check(#P.checkRow({ tables = { MODULES }, row = 'Hulk', ids = { ['m_A.m_Slots'] = { list = 'm_List', add = 'Shield', with = 'Boost_6' } } }) == 0,
    'an id added to a list is an edit of its own')
check(#P.checkRow({ tables = { ITEMS }, row = 'Part_7', soft = { RenderedIcon = '/Game/A/B.B', ['m_A.m_B'] = '/Game/A/B.B' } }) == 0, 'soft references by path')
badEdit(function(e) e.tags = { ['StaticData.ItemTags'] = {} } end, 'an empty list of tags')
badEdit(function(e) e.tags = { ['StaticData.ItemTags'] = { 'Items..B' } } end, 'a tag with an empty step')
badEdit(function(e) e.class = '/Game/A/BP_B.BP_B_C' end, 'a class and a row in one edit')
check(#P.checkRow({ class = '/Game/A/BP_B.BP_B_C', values = { m_bFlag = false } }) == 0, 'a class edit is fine')
check(#P.checkRow({ class = '/Game/A/BP_B.BP_B', values = { m_bFlag = false } }) > 0, 'refused: a class path without its _C')
check(#P.checkRow({ class = '/Game/A/BP_B.BP_B_C' }) > 0, 'refused: a class edit with nothing to do')
local tree = { asset = '/Game/A/DA_T.DA_T', lists = { SubCategories = { add = '/Game/A/DA_X.DA_X', after = '/Game/A/DA_Y.DA_Y' } },
    soft = { ['m_A.m_B'] = '/Game/A/AD_X.AD_X' }, objects = { ['m_A.m_C'] = '/Game/A/AD_X.AD_X' } }
check(#P.checkRow(tree) == 0, 'an asset edit is fine')
tree.class = '/Game/A/BP_B.BP_B_C'
check(#P.checkRow(tree) > 0, 'refused: a class and an asset in one edit')
check(#P.checkRow({ asset = '/Game/A/DA_T.DA_T', lists = { SubCategories = { add = '/Game/A/DA_X.DA_X' } } }) > 0, 'refused: a list entry without its place')
check(#P.checkRow({ tables = { ITEMS }, row = 'Part_7' }) > 0, 'refused: an edit that does nothing')
check(#P.checkRow(5) > 0, 'refused: a row edit that is not a table')

-- collectRows: the enabled mods' row files, the broken edits named and skipped, the rest kept
files['/L/Mods/mods.txt'] = nil
files['/L/State/active-mods.txt'] = 'WiseCore : 1\nRowsA : 1\nRowsB : 0\nRowsC : 1\n'
files['/L/Mods/RowsA/WiseCore/rows.lua'] = "return { { tables = { '" .. ITEMS .. "' }, row = 'Part_7', from = 'Part_6', values = { m_Weight = setting('Weight', 3, 0, 9) } },"
    .. " { tables = { 'oops' }, row = 'Bad_7', from = 'Bad_6' } }"
files['/L/Mods/RowsA/mod.ini'] = '[RowsA]\nWeight=5\n'
files['/L/Mods/RowsB/WiseCore/rows.lua'] = "return { { tables = { '" .. ITEMS .. "' }, row = 'Off_7', from = 'Off_6' } }"
files['/L/Mods/RowsC/WiseCore/rows.lua'] = 'return {'
local edits, editNotes = P.collectRows('/L/Mods', read)
check(#edits == 1 and edits[1].mod == 'RowsA' and edits[1].edit.row == 'Part_7' and edits[1].edit.values.m_Weight == 5,
    'collectRows: the valid edit of an enabled mod, with its setting read from that mod\'s mod.ini')
check(#editNotes == 2 and editNotes[1]:find('RowsA row edit 2 (Bad_7) skipped: tables', 1, true) and editNotes[2]:find('RowsC/WiseCore/rows.lua: syntax', 1, true),
    'collectRows: a bad edit and a broken file are named, not fatal: ' .. table.concat(editNotes, ' | '))
check(#(P.collectRows('/L/Mods', function() return nil end)) == 0, 'collectRows: no list of mods, no edits')

-- the shipped row files are all valid, and their mods require WiseCore
local shippedRows = {}
for line in io.popen('ls -d */WiseCore/rows.lua 2>/dev/null'):lines() do shippedRows[#shippedRows + 1] = line:match('^([^/]+)/') end
for _, mod in ipairs(shippedRows) do
    local f = io.open(mod .. '/WiseCore/rows.lua')
    local list = assert(P.loadFile(mod .. '/WiseCore/rows.lua', function() return f:read('a') end))
    f:close()
    for i, e in ipairs(list) do
        local problems = P.checkRow(e)
        check(#problems == 0, mod .. ' row edit ' .. i .. ' is valid: ' .. table.concat(problems, '; '))
    end
    local m = io.open(mod .. '/mod.json')
    local manifest = m and m:read('a') or ''
    if m then m:close() end
    check(manifest:find('"id"%s*:%s*"WiseCore"') ~= nil, mod .. '/mod.json requires WiseCore (it ships a row file)')
end

print(string.format('pieces_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
