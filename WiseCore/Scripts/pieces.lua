-- WiseCore: the piece files. Every enabled mod may ship <Mod>/WiseCore/pieces.lua, a Lua file that returns a list of
-- pieces (plain data: it runs with no globals at all, except `setting`, below). This file finds them, loads them and checks them.
-- Nothing here touches the game, so it is tested offline (tests/pieces_test.lua).
--
-- setting('Name', default, min, max): the one function a piece file may call, so that a number in a piece can be a setting of
-- its mod. It is the whole number under that name in the [<mod id>] section of <mod>/mod.ini (the file the launcher's gear and
-- the mod's settings menus edit), kept between min and max; the default when the file, the section or the key is missing or
-- is not a number. A piece file is read once, when the game starts, so a changed setting applies at the next start.
-- Example (Portals): values = { m_PowerConsumption = setting('ConsolePower', 500, 0, 1000) }
--
-- A piece (fields marked * are required):
--   row*       the piece's row name: WC_ and letters, digits, underscores, not ending in _<digits>. It is written into
--              saves (placeables.building_type), so it NEVER changes once pieces are placed.
--   base*      the game row copied: its class, model, health, inventory... (CDT_PlaceableData, e.g.
--              'SpiceSilo_Placeable', the Small Storage Container). Without WiseCore a placed piece loads as this.
--   name*      the name in the build menu and on the piece
--   section*   the build-menu section (a DT_DuneBuildableUiSubcategory row: Storage, Utilities, Foundations,
--              Decorative...), shown in the WiseCore tab
--   unlock     the unlock set it comes with (a DT_BuildableUnlockableSetsData row, e.g. 'BasicContainer_Patent');
--              without one it needs no unlock
--   cost       { ItemId = amount, ... } (game item ids: IronBar, AluminiumBar, Stone...); without one, the base's cost
--   icon       a PNG, relative to the mod's folder (sRGB, see tools/srgb_png.py)
--   iconFrom   instead of icon: a game placeable row whose icon to use (e.g. 'MTX_SardaukarFightingDummy_Placeable')
--   model      { mesh = '/Game/...Mesh.Mesh', part = 'SM_Base', location = {x,y,z}, rotation = {pitch,yaw,roll},
--                scale = {x,y,z} }: the model shown instead of the base's, on placed pieces and the build preview
--   previewMeshes  { '/Game/...Mesh.Mesh', ... } (up to 16): meshes the piece's mod draws itself beside the build preview, as ghosts
--              (Scripts/shared/ghost.lua: the Storage Sorter's crane shows its arm, claws and props that way). A preview draws without
--              Nanite, so a prop mesh needs its non-Nanite geometry, which the game keeps only for a mesh loaded while a console
--              variable is on: WiseCore loads these at the main menu as it loads `model`, before anything else can load them
--   hide       { 'ComponentName', ... }: parts of the base hidden (and made non-colliding) on every piece
--   placement  { box = { offset = {x,y,z}, extent = {x,y,z} }, corners = { {x,y}, ... } }: the placement check box
--              (start it 5 to 15 cm above the floor) and the corner probes (x, y; the game's are 5 x 5 x 15 boxes)
--   values     { m_Field = number or boolean, ... }: other plain fields of the placeable row
--              (m_InventoryMaxItemCount = 0, m_bCanConnectToInventoryCircuit = false...)
--   placementGate  true: the piece's own mod decides, moment by moment, where it may stand. The row keeps the game's strict
--              check (overlaps, support, surface: "not enough support"); while the mod holds the gate open the row's
--              PlaceableCanBePlaced is swapped for "inside your base" only (the technique of the No Placement Block mod), so the piece can
--              go on top of other pieces, through walls, in mid-air. The mod opens and closes it with a UE4SS shared variable:
--              ModRef:SetSharedVariable('WiseCore.PlacementGate.' .. row, 1) (open) or 0 (closed, also what nil means). WiseCore
--              applies it within a frame (Scripts/main.lua) and only runs while some piece has a gate. The mod must close it
--              whenever the preview is not on a spot it accepts: with it open the game says yes to anything.
--   tables     { { path = '/Game/...DT_X.DT_X', from = 'GameRow', values = { m_Field = ... } }, ... }: rows of the
--              piece in other data tables the game reads by the piece's row name (the Blood Tank's
--              DT_PlaceableBlood_Settings row): a copy of `from` named like the piece, with these values
--
-- The row file (added after 1.1.5): <Mod>/WiseCore/rows.lua returns a list of row edits, for a mod that changes rows of the game's own data
-- tables and has no piece of its own to hang them on (Dropship: its vehicle parts are rows of the item and vehicle-module tables).
-- It runs like a piece file (no globals but `setting`) and WiseCore applies it at game start with the pieces, keeps the tables alive
-- and puts the rows back if the game rebuilds a table. An edit (fields marked * are required):
--   tables*    { '/Game/...DT_X.DT_X', ... } (1 to 4): the tables that get the row; each is found by path, else loaded
--   row*       the row's name, as the game spells it ('OrnithopterTransportEngine_7': a name ending in _<digits> is fine here)
--   from       a row of the same table copied as `row` when the table has no such row (the engine's AddRow); without it the row
--              must exist already and is only edited
--   values     { m_Field = number or boolean, ['m_Struct.m_Field'] = ..., ... }: plain fields (bField too: bIsDeprecated), of the row or, by
--              a dotted path, of the structs in it. All the fields below take such a path
--   text       { ['StaticData.Name'] = 'Text', ... }: text fields, 1 to 400 characters
--   soft       { m_StaticMesh = '/Game/...Mesh.Mesh', ... }: soft object references, the asset loaded and kept alive by WiseCore
--   objects    { ['StaticData.InfoCard'] = '/Game/...Asset.Asset', ... }: plain object references, the asset loaded and kept alive too
--   tags       { ['StaticData.ItemTags'] = { 'Items.A.B', ... }, ... }: tags added to a tag container (1 to 8), with their parents
--   ids        { ['m_Struct.m_Map'] = { list = 'm_List', add = 'NewId', with = 'OtherId' }, ... }: an id added to the id lists that have another
--              one already, in a map of structs (DT_VehicleSchematics: each slot of a vehicle lists the modules that go there); or
--              { id = 'Field', add = 'NewId', instead = 'OldId' }: an id put in the place of another, in a list of structs that have it in
--              that field (a vehicle module's m_StaticData.AbilityItems: the abilities it gives)
-- An edit with none of from, values, text, soft, objects, tags or ids does nothing and is skipped. Which tables to list is the mod's decision: the
-- composite table alone to add a row to it (the game reads its rows from there), a plain table together with its composite to
-- edit a row that exists in both (the game keeps a copy of it in each).
-- An edit of one object instead of a row. WiseCore loads the object and keeps it alive:
--   class      '/Game/...BP_X.BP_X_C': the default values of that game class, so everything made from it later starts with them
--   asset      '/Game/...DA_X.DA_X': a data asset
-- with at least one of these (a field may be a dotted path here too):
--   values, soft, objects   as in a row
--   lists      { Field = { add = '/Game/...Asset.Asset', after = '/Game/...Asset.Asset' }, ... }: an entry put in a list of assets, right
--              after another one
local P = {}

local function vector(v, n)
    if type(v) ~= 'table' or #v ~= n then return false end
    for i = 1, n do if type(v[i]) ~= 'number' then return false end end
    return true
end

-- Problems with one piece (a list of strings, empty when it is fine).
function P.check(p)
    local bad = {}
    local function need(ok, what) if not ok then bad[#bad + 1] = what end end
    if type(p) ~= 'table' then return { 'not a table' } end
    need(type(p.row) == 'string' and p.row:match('^WC_%a[%w_]*$') ~= nil and not p.row:match('_%d+$'),
        'row: WC_ then a letter, then letters, digits or _, not ending in _<digits>')
    need(type(p.base) == 'string' and p.base:match('^[%w_]+$') ~= nil, 'base: a game row name')
    need(type(p.name) == 'string' and #p.name > 0 and #p.name <= 80, 'name: 1 to 80 characters')
    need(type(p.section) == 'string' and p.section:match('^[%w_]+$') ~= nil, 'section: a section row name')
    need(p.unlock == nil or (type(p.unlock) == 'string' and p.unlock:match('^[%w_]+$') ~= nil), 'unlock: an unlock set name')
    if p.cost ~= nil then
        local ok = type(p.cost) == 'table' and next(p.cost) ~= nil
        for k, v in pairs(type(p.cost) == 'table' and p.cost or {}) do
            if type(k) ~= 'string' or not k:match('^[%w_]+$') or math.type(v) ~= 'integer' or v < 1 then ok = false end
        end
        need(ok, 'cost: { ItemId = whole number of at least 1, ... }')
    end
    need(p.icon == nil or (type(p.icon) == 'string' and p.icon:match('%.png$') ~= nil and not p.icon:find('..', 1, true)
        and not p.icon:match('^[/\\]') and not p.icon:find(':', 1, true)), 'icon: a .png inside the mod folder')
    need(p.iconFrom == nil or (type(p.iconFrom) == 'string' and p.iconFrom:match('^[%w_]+$') ~= nil and p.icon == nil),
        'iconFrom: a game row name (and no icon)')
    if p.model ~= nil then
        local m = p.model
        need(type(m) == 'table' and type(m.mesh) == 'string' and m.mesh:match('^/Game/[%w_/]+%.[%w_]+$') ~= nil,
            'model.mesh: /Game/...Mesh.Mesh')
        if type(m) == 'table' then
            need(m.part == nil or (type(m.part) == 'string' and m.part:match('^[%w_]+$') ~= nil), 'model.part: a component name')
            need(m.location == nil or vector(m.location, 3), 'model.location: {x, y, z}')
            need(m.rotation == nil or vector(m.rotation, 3), 'model.rotation: {pitch, yaw, roll}')
            need(m.scale == nil or vector(m.scale, 3), 'model.scale: {x, y, z}')
        end
    end
    if p.previewMeshes ~= nil then
        local ok = type(p.previewMeshes) == 'table' and #p.previewMeshes >= 1 and #p.previewMeshes <= 16
        for _, m in ipairs(ok and p.previewMeshes or {}) do
            if type(m) ~= 'string' or m:match('^/Game/[%w_/]+%.[%w_]+$') == nil then ok = false end
        end
        need(ok, 'previewMeshes: a list of 1 to 16 /Game/...Mesh.Mesh paths')
    end
    if p.hide ~= nil then
        local ok = type(p.hide) == 'table'
        for _, h in ipairs(ok and p.hide or {}) do if type(h) ~= 'string' or not h:match('^[%w_]+$') then ok = false end end
        need(ok, 'hide: a list of component names')
    end
    if p.placement ~= nil then
        local pl = p.placement
        local ok = type(pl) == 'table'
        if ok and pl.box ~= nil then
            ok = type(pl.box) == 'table' and vector(pl.box.offset, 3) and vector(pl.box.extent, 3)
        end
        if ok and pl.corners ~= nil then
            ok = type(pl.corners) == 'table' and #pl.corners >= 1 and #pl.corners <= 8
            for _, c in ipairs(ok and pl.corners or {}) do if not vector(c, 2) then ok = false end end
        end
        need(ok, 'placement: { box = { offset = {x,y,z}, extent = {x,y,z} }, corners = { {x,y}, ... } }')
    end
    if p.values ~= nil then
        local ok = type(p.values) == 'table'
        for k, v in pairs(ok and p.values or {}) do
            if type(k) ~= 'string' or not k:match('^m_[%w_]+$') or (type(v) ~= 'number' and type(v) ~= 'boolean') then ok = false end
        end
        need(ok, 'values: { m_Field = number or boolean, ... }')
    end
    need(p.placementGate == nil or type(p.placementGate) == 'boolean', 'placementGate: true or false')
    if p.tables ~= nil then
        local ok = type(p.tables) == 'table' and #p.tables >= 1
        for _, t in ipairs(ok and p.tables or {}) do
            if type(t) ~= 'table' or type(t.path) ~= 'string' or not t.path:match('^/Game/[%w_/]+%.[%w_]+$')
                or type(t.from) ~= 'string' or not t.from:match('^[%w_]+$') then
                ok = false
            else
                for k, v in pairs(type(t.values) == 'table' and t.values or {}) do
                    if type(k) ~= 'string' or not k:match('^m_[%w_]+$') or (type(v) ~= 'number' and type(v) ~= 'boolean') then ok = false end
                end
                if t.values ~= nil and type(t.values) ~= 'table' then ok = false end
            end
        end
        need(ok, "tables: { { path = '/Game/...DT.DT', from = 'Row', values = { m_Field = number or boolean } }, ... }")
    end
    return bad
end

local GAME_PATH = '^/Game/[%w_/]+%.[%w_]+$'

-- Problems with one row edit of a row file (a list of strings, empty when it is fine).
function P.checkRow(r)
    local bad = {}
    local function need(ok, what) if not ok then bad[#bad + 1] = what end end
    if type(r) ~= 'table' then return { 'not a table' } end
    local function map(m, keyOk, valueOk, what)
        if m == nil then return end
        local good = type(m) == 'table'
        for k, v in pairs(good and m or {}) do
            if type(k) ~= 'string' or not keyOk(k) or not valueOk(v) then good = false end
        end
        need(good, what)
    end
    local function word(v) return type(v) == 'string' and v:match('^[%w_]+$') ~= nil end
    local function dotted(k) -- 'Struct.Field': every step a name
        for step in (k .. '.'):gmatch('([^.]*)%.') do if not word(step) then return false end end
        return true
    end
    local function field(k) -- the last step a plain field: m_Name or bName
        local last = k:match('[^.]*$')
        return dotted(k) and (last:match('^m_[%w_]+$') ~= nil or last:match('^b%u[%w_]*$') ~= nil)
    end
    local function gamePath(v) return type(v) == 'string' and v:match(GAME_PATH) ~= nil end
    map(r.values, field, function(v) return type(v) == 'number' or type(v) == 'boolean' end, "values: { ['Struct.m_Field'] = number or boolean, ... }")
    map(r.objects, dotted, gamePath, "objects: { ['Struct.Field'] = '/Game/...Asset.Asset', ... }")
    map(r.soft, dotted, gamePath, "soft: { ['Struct.Field'] = '/Game/...Asset.Asset', ... }")
    if r.class ~= nil or r.asset ~= nil then
        need(r.class == nil or (gamePath(r.class) and r.class:match('_C$') ~= nil), "class: a '/Game/...BP.BP_C' path")
        need(r.asset == nil or gamePath(r.asset), "asset: a '/Game/...DA.DA' path")
        need(r.class == nil or r.asset == nil, 'a class or an asset, not both')
        map(r.lists, dotted, function(v) return type(v) == 'table' and gamePath(v.add) and gamePath(v.after) end,
            "lists: { Field = { add = '/Game/...Asset.Asset', after = '/Game/...Asset.Asset' }, ... }")
        need(r.values ~= nil or r.soft ~= nil or r.objects ~= nil or r.lists ~= nil, 'nothing to do: give values, soft, objects or lists')
        for _, other in ipairs({ 'tables', 'row', 'from', 'text', 'tags', 'ids' }) do need(r[other] == nil, 'a class or asset edit takes no ' .. other) end
        return bad
    end
    local ok = type(r.tables) == 'table' and #r.tables >= 1 and #r.tables <= 4
    for _, path in ipairs(ok and r.tables or {}) do if type(path) ~= 'string' or not path:match(GAME_PATH) then ok = false end end
    need(ok, "tables: a list of 1 to 4 '/Game/...DT.DT' paths")
    need(type(r.row) == 'string' and r.row:match('^[%a_][%w_]*$') ~= nil, 'row: a row name (letters, digits, _)')
    need(r.from == nil or (type(r.from) == 'string' and r.from:match('^[%a_][%w_]*$') ~= nil and r.from ~= r.row), 'from: another row name')
    map(r.text, dotted, function(v) return type(v) == 'string' and #v >= 1 and #v <= 400 end, "text: { ['Struct.Field'] = 1 to 400 characters, ... }")
    map(r.tags, dotted, function(v)
        local good = type(v) == 'table' and #v >= 1 and #v <= 8
        for _, tag in ipairs(good and v or {}) do if type(tag) ~= 'string' or not dotted(tag) then good = false end end
        return good
    end, "tags: { ['Struct.Field'] = { 1 to 8 tags like 'Items.A.B' }, ... }")
    map(r.ids, dotted, function(v)
        if type(v) ~= 'table' or not word(v.add) then return false end
        if v.instead ~= nil then return word(v.id) and word(v.instead) and v.add ~= v.instead and v.list == nil and v.with == nil end
        return word(v.list) and word(v.with) and v.add ~= v.with and v.id == nil
    end, "ids: { ['Struct.Map'] = { list = 'Field', add = 'NewId', with = 'OtherId' }, ['Struct.List'] = { id = 'Field', add = 'NewId', instead = 'OldId' }, ... }")
    need(r.from ~= nil or r.values ~= nil or r.text ~= nil or r.soft ~= nil or r.objects ~= nil or r.tags ~= nil or r.ids ~= nil,
        'nothing to do: give from, values, text, soft, objects, tags or ids')
    return bad
end

-- The enabled mods, in load order: the launcher's State/active-mods.txt (or UE4SS's Mods/mods.txt), "<id> : 1".
function P.enabledMods(modsDir, read)
    local launcher = modsDir:match('^(.*)/[^/]+$') or modsDir
    local text = read(launcher .. '/State/active-mods.txt') or read(modsDir .. '/mods.txt')
    local list = {}
    for line in (text or ''):gmatch('[^\r\n]+') do
        local id, on = line:match('^%s*([%w_%-]+)%s*:%s*(%d)')
        if id and on == '1' then list[#list + 1] = id end
    end
    return list, text ~= nil
end

-- The `setting` function of a piece file: reads [section] of the mod.ini text (nil text: no file, so every default).
function P.settings(iniText, section)
    local values, at = {}, nil
    for line in (iniText or ''):gmatch('[^\r\n]+') do
        line = line:match('^%s*(.-)%s*$')
        local name = line:match('^%[(.-)%]$')
        if name then
            at = name
        elseif at == section and not line:match('^[;#]') then
            local k, v = line:match('^(.-)%s*=%s*(.-)$')
            if k then values[k] = v end
        end
    end
    return function(name, default, lo, hi)
        if type(name) ~= 'string' or math.type(default) ~= 'integer' or math.type(lo) ~= 'integer' or math.type(hi) ~= 'integer' or lo > hi then
            error("setting('Name', default, min, max): a name and three whole numbers, min not over max", 2)
        end
        local v = tonumber(values[name])
        if not v or v ~= v or v == math.huge or v == -math.huge then return default end
        return math.floor(math.max(lo, math.min(hi, v)))
    end
end

-- Loads <mod>/WiseCore/pieces.lua (or rows.lua) with no globals but `setting` (the mod's id is its section of <mod>/mod.ini; without one every
-- setting gives its default). Returns the list, or nil and why.
function P.loadFile(path, read, mod)
    local text = read(path)
    if not text then return nil end
    local ini = mod and read((path:gsub('/WiseCore/%w+%.lua$', '/mod.ini')))
    local chunk, err = load(text, '@' .. path, 't', { setting = P.settings(ini, mod) })
    if not chunk then return nil, 'syntax: ' .. tostring(err) end
    local ok, list = pcall(chunk)
    if not ok then return nil, 'error: ' .. tostring(list) end
    if type(list) ~= 'table' then return nil, 'it must return a list of pieces (of row edits in rows.lua)' end
    return list
end

-- Every valid piece of every enabled mod: { { mod, dir, piece }... }, and the log lines about what was skipped.
function P.collect(modsDir, read)
    local found, notes, seen = {}, {}, {}
    local mods, listed = P.enabledMods(modsDir, read)
    if not listed then notes[#notes + 1] = 'no list of enabled mods found (State/active-mods.txt or Mods/mods.txt)' end
    for _, mod in ipairs(mods) do
        local dir = modsDir .. '/' .. mod
        local list, err = P.loadFile(dir .. '/WiseCore/pieces.lua', read, mod)
        if err then notes[#notes + 1] = mod .. '/WiseCore/pieces.lua: ' .. err end
        for i, piece in ipairs(list or {}) do
            local bad = P.check(piece)
            local label = mod .. ' piece ' .. i .. (type(piece) == 'table' and type(piece.row) == 'string' and (' (' .. piece.row .. ')') or '')
            if #bad > 0 then
                notes[#notes + 1] = label .. ' skipped: ' .. table.concat(bad, '; ')
            elseif seen[piece.row] then
                notes[#notes + 1] = label .. ' skipped: ' .. piece.row .. ' is already defined by ' .. seen[piece.row]
            else
                seen[piece.row] = mod
                found[#found + 1] = { mod = mod, dir = dir, piece = piece }
            end
        end
    end
    return found, notes
end

-- Every valid row edit of every enabled mod's row file: { { mod, edit }... }, and the log lines about what was skipped.
function P.collectRows(modsDir, read)
    local found, notes = {}, {}
    for _, mod in ipairs((P.enabledMods(modsDir, read))) do
        local list, err = P.loadFile(modsDir .. '/' .. mod .. '/WiseCore/rows.lua', read, mod)
        if err then notes[#notes + 1] = mod .. '/WiseCore/rows.lua: ' .. err end
        for i, edit in ipairs(list or {}) do
            local bad = P.checkRow(edit)
            local what = type(edit) == 'table' and (edit.row or edit.class or edit.asset)
            local label = mod .. ' row edit ' .. i .. (type(what) == 'string' and (' (' .. what .. ')') or '')
            if #bad > 0 then
                notes[#notes + 1] = label .. ' skipped: ' .. table.concat(bad, '; ')
            else
                found[#found + 1] = { mod = mod, edit = edit }
            end
        end
    end
    return found, notes
end

return P
