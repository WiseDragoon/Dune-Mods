-- WiseCore: puts pieces into the game's build tables (research: CORE-PLAN.md, MODDING-NOTES "The build tables").
--   * the piece: a copy of its base's row in CDT_PlaceableData, made by the engine (WC_AddRow), then edited here
--   * its cost: a copy of the base's build group (CDT_BuildableGroupData) as <row>_Group, its tier's cost replaced
--   * the menu: the group listed in its section (DT_DuneBuildableUiSubcategory), the piece in the WiseCore tab
--     (a DT_BuildableUiCategory row copied from Placeables), its row named in its unlock set
--   * icons: PNGs imported as textures, kept alive (WC_Root) and written into the rows (WC_SetSoftObject: never
--     assign objects to soft fields from Lua, that crashed the game)
--   * other tables the game reads by a piece's row name (a piece's `tables`): a copy of a game row there, the table
--     kept alive (WC_Root), else a world load drops the row (0.2.3, below)
--   * the five tables kept alive (T.keep) and checked against the live ones (T.present), else a world load can free a
--     table with our rows in it and the game reads a fresh copy without them (1.0.2, below)
-- Rows are only ever added (existing rows stay where they are) and an existing row is edited again, not copied twice.
local T = {}

T.PATHS = {
    placeables = '/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData',
    groups = '/Game/Dune/Systems/Building/Data/CDT_BuildableGroupData.CDT_BuildableGroupData',
    tabs = '/Game/Dune/Systems/Building/Data/DT_BuildableUiCategory.DT_BuildableUiCategory',
    sections = '/Game/Dune/Systems/Building/Data/DT_DuneBuildableUiSubcategory.DT_DuneBuildableUiSubcategory',
    unlocks = '/Game/Dune/Systems/Building/Data/DT_BuildableUnlockableSetsData.DT_BuildableUnlockableSetsData',
}
T.TAB_SOURCE = 'Placeables' -- the tab row our tab is copied from

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function call(f) local ok, v = pcall(f) if ok then return v end end
-- A name's index never changes once the name exists, so each is asked of the game once (the presence check below asked for
-- every piece's two names each time: four calls into the game apiece).
local keys = {}
local function key(text)
    local k = keys[text]
    if not k then
        k = FName(text, EFindName.FNAME_Add):GetComparisonIndex()
        keys[text] = k
    end
    return k
end
local function vec(v) return { X = v[1], Y = v[2], Z = v[3] } end

-- A row name as the engine keeps it: FName splits a name that ends in _<digits> (no leading zero, nine digits at most) into the
-- name before it and a number, the digits plus one ('OrnithopterTransportEngine_7' is 'OrnithopterTransportEngine' number 8). The
-- natives look a row up by that pair, so a row named like that is found by its split name and its number, never by the whole text.
function T.splitName(text)
    local base, digits = text:match('^(.+)_(%d+)$')
    if base and #digits < 10 and (digits:sub(1, 1) ~= '0' or #digits == 1) then return base, tonumber(digits) + 1 end
    return text, 0
end
-- The pair the natives take: the name's index (asked of the game once) and its number.
function T.rowKey(name)
    local base, number = T.splitName(name)
    return key(base), number
end

-- The five tables, found by listing data tables (no lookup that can miss: a miss costs 35 ms). Returns them once
-- they are all loaded and the placeables table has its rows, else nil and what is missing.
function T.find()
    local byPath, found = {}, {}
    for name, path in pairs(T.PATHS) do byPath[path] = name end
    for _, t in ipairs(FindAllOf('DataTable') or {}) do
        if valid(t) then
            local full = t:GetFullName() or ''
            local name = byPath[full:match('^%S+ (.+)$') or '']
            if name then found[name] = t end
        end
    end
    local missing = {}
    for name in pairs(T.PATHS) do if not found[name] then missing[#missing + 1] = name end end
    if #missing > 0 then table.sort(missing) return nil, 'waiting for ' .. table.concat(missing, ', ') end
    if (WC_RowCount(found.placeables:GetAddress()) or 0) < 100 then return nil, 'waiting for the placeable rows' end
    return found
end

-- A build table as the game has it now: found by path, else by listing the data tables (a path lookup that misses is slow,
-- so it is only the fallback). nil while none is loaded. The tables WiseCore edited may have been freed and loaded again.
function T.live(name)
    local path = T.PATHS[name]
    local t = call(function() return StaticFindObject(path) end)
    if valid(t) then return t end
    for _, other in ipairs(FindAllOf('DataTable') or {}) do
        if valid(other) and (other:GetFullName() or ''):match('^%S+ (.+)$') == path then return other end
    end
end

-- The five build tables kept alive (rooted), once each. Nothing may hold some of them at the main menu, so a world load's
-- garbage collection can free one that carries our rows, and the game loads it again from its package without them
-- (the 0.2.3 case). 1.0.2: the reporter's game lost every <row>_Group row of CDT_BuildableGroupData between the main menu
-- and the world: the game could not read a piece's build group, and refused the piece with "Place a Sub-fief Console
-- first" at every spot, inside a claim too, while the game's own pieces (their group rows are in the package) built there.
-- Whether the table was freed or rebuilt in place is not known: this keeps it from the first, T.present catches both.
-- Returns the tables it could not keep.
local kept = {}
function T.keep(tbls)
    local failed = {}
    for name, t in pairs(tbls) do
        if valid(t) and not kept[t:GetAddress()] then
            local ok, why = WC_Root(t:GetAddress())
            if ok then kept[t:GetAddress()] = true else failed[#failed + 1] = name .. ' (' .. tostring(why) .. ')' end
        end
    end
    table.sort(failed)
    return failed
end

-- A piece's `placementGate` (1.1): its row's check list holds the game's strict check, PlaceableCanBePlaced, until the piece's
-- mod asks for the gate to be open (main.lua polls the mod's shared variable). Open is the No Placement Block technique (measured
-- live 2026-12-11: with it the test pieces stacked, without it the game said "not enough support" and "Invalid position"; and
-- flipping the entries on a running game turned a held preview red and green within a frame, with nothing moved): the list is
-- overwritten in place, never resized: each PlaceableCanBePlaced entry becomes another check the row already has, else
-- InsideLandclaimCanBePlaced ("inside your base"), because the game refuses an empty list. Closed puts the strict check back in
-- the same entries. It is the list the game reads for the preview and again when the player builds. The row is our own copy
-- (WC_AddRow), so the game's rows keep their check.
T.OVERLAP_CHECK = '/Script/DuneSandbox.PlaceableCanBePlaced'
T.CLAIM_CHECK = '/Script/DuneSandbox.InsideLandclaimCanBePlaced'
local gates = {} -- row name -> { slots = { list positions the strict check was in }, standIn = the check put there }

-- Opens or closes one row's gate. `row` is the row's struct, `name` its row name. Returns true when the list changed, false
-- when it was already so (or a closed gate has no entries to restore: someone else opened that row). Raises on a list that
-- will not take the write.
function T.setGate(row, name, open)
    local strict = call(function() return StaticFindObject(T.OVERLAP_CHECK) end)
    local claim = call(function() return StaticFindObject(T.CLAIM_CHECK) end)
    if not (valid(strict) and valid(claim)) then error('placementGate: the placement check classes were not found', 0) end
    local list = row.m_CanBePlacedFunctions
    local strictAt = strict:GetAddress()
    local slots, other = {}, nil
    for i = 1, list:GetArrayNum() do
        local check = list[i]
        if valid(check) then
            if check:GetAddress() == strictAt then slots[#slots + 1] = i elseif not other then other = check end
        end
    end
    if open then
        if #slots == 0 then return false end
        local standIn = other or claim
        for _, i in ipairs(slots) do list[i] = standIn end
        for _, i in ipairs(slots) do
            if not valid(list[i]) or list[i]:GetAddress() ~= standIn:GetAddress() then
                error('placementGate: the check list could not be changed', 0)
            end
        end
        gates[name] = { slots = slots }
        return true
    end
    local g = gates[name]
    if #slots > 0 or not g then return false end
    for _, i in ipairs(g.slots) do
        if i <= list:GetArrayNum() then list[i] = strict end
    end
    for _, i in ipairs(g.slots) do
        if i <= list:GetArrayNum() and (not valid(list[i]) or list[i]:GetAddress() ~= strictAt) then
            error('placementGate: the check list could not be restored', 0)
        end
    end
    return true
end

-- A field's offset in a struct or class (walking its parents), from reflection, the field's own struct when it is one, and its kind.
local offsets = {}
function T.offset(struct, field)
    local cacheKey = tostring(struct:GetAddress()) .. field
    if offsets[cacheKey] then return offsets[cacheKey].at, offsets[cacheKey].inner, offsets[cacheKey].kind end
    local s = struct
    while valid(s) do
        local hit
        s:ForEachProperty(function(p)
            if p:GetFName():ToString() ~= field then return end
            -- (GetStruct on any other kind of property reads a wrong pointer and crashes the game)
            local kind = p:GetClass():GetFName():ToString()
            hit = { at = p:GetOffset_Internal(), inner = kind == 'StructProperty' and p:GetStruct() or nil, kind = kind }
        end)
        if hit then offsets[cacheKey] = hit return hit.at, hit.inner, hit.kind end
        local ok, super = pcall(function() return s:GetSuperStruct() end)
        s = ok and super or nil
    end
    error('no field ' .. field, 0)
end

-- A data table by path: found, else loaded.
local function loadTable(path)
    local tbl = StaticFindObject(path)
    if not valid(tbl) then tbl = call(function() local a = LoadAsset(path) return a end) end
    if not valid(tbl) then error('table not found: ' .. path, 0) end
    return tbl
end

-- The row `source` of `tbl` (its address) for a copy to start from, or an error.
local function sourceRow(tbl, source)
    local src = WC_FindRow(tbl:GetAddress(), T.rowKey(source))
    if not src then error('no row ' .. source .. ' to copy', 0) end
    return src
end

-- Errors as T.clone would, and writes nothing: `name` is not in `tbl` and `source` is not either.
function T.checkClone(tbl, source, name)
    if WC_FindRow(tbl:GetAddress(), T.rowKey(name)) then return end
    sourceRow(tbl, source)
end

-- Copies row `source` of `tbl` as `name` (the engine's AddRow); nothing if `name` is there already.
function T.clone(tbls, tbl, source, name)
    local at = tbl:GetAddress()
    local index, number = T.rowKey(name)
    if WC_FindRow(at, index, number) then return 'there' end
    local src = sourceRow(tbl, source)
    local ok, why = WC_AddRow(at, index, number, src, tbls.tabs:GetAddress()) -- tabs: a plain table (AddRow's donor)
    if not ok then error('copying ' .. source .. ' as ' .. name .. ': ' .. tostring(why), 0) end
    return 'added'
end

-- Textures from PNG files, imported once, kept alive, by path.
local textures = {}
function T.texture(tbls, path)
    if textures[path] then return textures[path] end
    local f = io.open(path, 'rb')
    if not f then error('icon not found: ' .. path, 0) end
    f:close()
    local krl = StaticFindObject('/Script/Engine.Default__KismetRenderingLibrary')
    local tex = krl:ImportFileAsTexture2D(tbls.placeables, path)
    if not valid(tex) then error('icon not readable as a PNG: ' .. path, 0) end
    local rooted, why = WC_Root(tex:GetAddress())
    if not rooted then error('icon could not be kept: ' .. tostring(why), 0) end
    textures[path] = tex
    return tex
end

-- A piece's model mesh, loaded so that build previews can draw it, and kept alive. Returns the mesh and whether it
-- has its non-Nanite geometry (then it may go on previews).
-- Why: the game strips a Nanite mesh's non-Nanite ("fallback") geometry when it loads it, unless the asset was
-- cooked with Funcom's bLoadNaniteFallbackMeshGeometry (all the game's placeable models are) or the console variable
-- below is 1 while it loads (the exe's LOD loading tests both; WiseCore/research/re). Build previews draw without
-- Nanite (a translucent material), so a prop model loaded normally shows only its decals and lights there. The
-- variable is set for this one load only, then put back: every mesh loaded meanwhile would keep its geometry too.
-- A mesh something else loaded first can't be reloaded: it comes back without the geometry (logged by main.lua).
-- `pc`: a player controller (the console command goes through it; the main menu has one).
T.FALLBACK_CVAR = 'r.Nanite.LoadFallbackMeshGeometryInCookedBuilds'
local models = {}
function T.modelMesh(path, pc)
    if models[path] then return models[path].mesh, models[path].geometry end
    local existing = StaticFindObject(path)
    if valid(existing) then
        WC_Root(existing:GetAddress())
        models[path] = { mesh = existing, geometry = false }
        return existing, false
    end
    local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
    if not valid(ksl) or not valid(pc) then error('no console to load ' .. path .. ' with', 0) end
    local function cvar() return tonumber(call(function() return ksl:GetConsoleVariableIntValue(T.FALLBACK_CVAR) end)) end
    local before = cvar() or 0
    pcall(function() ksl:ExecuteConsoleCommand(pc, T.FALLBACK_CVAR .. ' 1', pc) end)
    local geometry = cvar() == 1
    local ok, mesh = pcall(function() local a = LoadAsset(path) return a end) -- LoadAsset gives two values
    pcall(function() ksl:ExecuteConsoleCommand(pc, T.FALLBACK_CVAR .. ' ' .. before, pc) end)
    if cvar() ~= before then error(T.FALLBACK_CVAR .. ' could not be put back to ' .. before, 0) end
    if not ok or not valid(mesh) then error('model not found: ' .. path, 0) end
    WC_Root(mesh:GetAddress())
    models[path] = { mesh = mesh, geometry = geometry }
    return mesh, geometry
end

local function writeSoft(at, struct, dotted, object) -- at = the address of a struct or object of type `struct`
    local kind
    for step in dotted:gmatch('[^.]+') do
        if not struct then error('no field ' .. dotted, 0) end
        local offset, inner, is = T.offset(struct, step)
        at, struct, kind = at + offset, inner, is
    end
    if not kind:find('^Soft') then error(dotted .. ' is not a soft reference (' .. kind .. ')', 0) end -- (writing one there would break the game's memory)
    local ok, why = WC_SetSoftObject(at, object:GetAddress())
    if not ok then error(dotted .. ': ' .. tostring(why), 0) end
end
local function setSoft(tbl, rowName, field, object)
    local index, number = T.rowKey(rowName)
    local row = WC_FindRow(tbl:GetAddress(), index, number)
    if not row then error('no row ' .. rowName .. ' to set ' .. field .. ' in', 0) end
    writeSoft(row, tbl.RowStruct, field, object)
end

-- The rows made or edited in tables other than the five (a piece's `tables`, a mod's row file), for T.present: path|row ->
-- { at = the table's address (it is kept alive, so the address stays good), row }. Updated when they are applied again.
local extraRows = {}

-- A game asset by path, loaded when it is not yet and kept alive; the object. (A soft reference needs the object once, to take its path.)
local assets = {}
function T.asset(path)
    if valid(assets[path]) then return assets[path] end
    local asset = StaticFindObject(path)
    if not valid(asset) then asset = call(function() local a = LoadAsset(path) return a end) end
    if not valid(asset) then error('asset not found: ' .. path, 0) end
    local kept, why = WC_Root(asset:GetAddress())
    if not kept then error(path .. ' could not be kept: ' .. tostring(why), 0) end
    assets[path] = asset
    return asset
end

-- A field in a row by its dotted path ('StaticData.Name'): the struct that holds it, and its name there.
local function holder(row, dotted)
    local at, last = row, nil
    for step in dotted:gmatch('[^.]+') do
        if last then at = at[last] end
        if at == nil then error('no field ' .. dotted, 0) end
        last = step
    end
    return at, last
end

-- A number or a boolean, and a plain object reference: written, then read back.
local function setValue(target, dotted, value)
    local at, last = holder(target, dotted)
    at[last] = value
    local got = at[last]
    if type(got) ~= type(value) or (type(value) == 'boolean' and got ~= value) then error(dotted .. ' did not take its value', 0) end
end
local function setObject(target, dotted, object)
    local at, last = holder(target, dotted)
    at[last] = object
    if not valid(at[last]) or at[last]:GetAddress() ~= object:GetAddress() then error(dotted .. ' did not take its object', 0) end
end

-- Adds tags to a tag container, each with its parents ('A.B.C' has 'A.B' and 'A'), which is how the game matches a tag's group.
local function addTags(row, dotted, tags)
    local at, last = holder(row, dotted)
    local container = at[last]
    local function add(list, tag)
        for i = 1, #list do if list[i].TagName:ToString() == tag then return end end
        list[#list + 1] = { TagName = FName(tag) }
        if list[#list].TagName:ToString() ~= tag then error(dotted .. ': the tag ' .. tag .. ' did not go in', 0) end
    end
    for _, tag in ipairs(tags) do
        add(container.GameplayTags, tag)
        local parent = tag:match('^(.+)%.[^.]+$')
        while parent do
            add(container.ParentTags, parent)
            parent = parent:match('^(.+)%.[^.]+$')
        end
    end
end

-- Adds an id to the id list of a map's structs that has `what.with` in it already (a vehicle's part lists, a map of slots).
local function addId(row, dotted, what)
    local at, last = holder(row, dotted)
    local lists, found = {}, false
    at[last]:ForEach(function(_, v) lists[#lists + 1] = v:get()[what.list] end)
    for _, list in ipairs(lists) do
        local home, there, free
        for i = 1, #list do
            local id = list[i].Name:ToString()
            if id == what.add then there = true elseif id == what.with then home = true elseif id == 'None' then free = i end
        end
        if home and not there then
            free = free or #list + 1 -- (an empty entry is one that did not take its id: used again, so that trying again adds no more)
            list[free] = { Name = FName(what.add) }
            if list[free].Name:ToString() ~= what.add then error(dotted .. ': the id ' .. what.add .. ' did not go in', 0) end
        end
        found = found or home
    end
    if not found then error(dotted .. ' has no list with ' .. what.with, 0) end
end

-- Puts one id in the place of another in a list of structs (what a vehicle's part gives its driver), in the field `what.id` of each.
local function swapId(row, dotted, what)
    local at, last = holder(row, dotted)
    local found = false
    at[last]:ForEach(function(_, v)
        local entry = v:get()
        local id = entry[what.id].Name:ToString()
        if id == what.instead then
            entry[what.id].Name = FName(what.add)
            id = entry[what.id].Name:ToString()
            if id ~= what.add then error(dotted .. ': the id ' .. what.add .. ' did not go in', 0) end
        end
        found = found or id == what.add -- (there already: the edit is applied again)
    end)
    if not found then error(dotted .. ' has no ' .. what.instead, 0) end
end

-- One row edit (pieces.lua: the row file) in one table: the row copied from `edit.from` when the table has none, then its values,
-- texts and references; the table kept alive and the row noted for T.present. Returns what happened to the row ('added', 'there'
-- when it was in the table already, 'edited' when there is nothing to copy).
-- Why kept: nothing holds such a table at the main menu, so a world load's garbage collection freed it and the game loaded it again
-- from its package, without our row. Before 0.2.3 the Blood Tank's DT_PlaceableBlood_Settings row was gone at every world load (21
-- "requested row 'WC_BloodTank' not in DataTable" warnings each time, on builds 26983797 and 27097626).
function T.editRow(tbls, path, edit)
    local tbl = loadTable(path)
    local state = edit.from and T.clone(tbls, tbl, edit.from, edit.row) or 'edited'
    local row = tbl:FindRow(edit.row)
    if not row then error('no ' .. edit.row .. ' row in ' .. path .. (edit.from and ' after copying' or ''), 0) end
    for dotted, value in pairs(edit.values or {}) do setValue(row, dotted, value) end
    for dotted, text in pairs(edit.text or {}) do
        local at, last = holder(row, dotted)
        at[last] = FText(text)
    end
    for dotted, assetPath in pairs(edit.objects or {}) do setObject(row, dotted, T.asset(assetPath)) end
    for dotted, tags in pairs(edit.tags or {}) do addTags(row, dotted, tags) end
    for dotted, what in pairs(edit.ids or {}) do (what.instead and swapId or addId)(row, dotted, what) end
    for field, assetPath in pairs(edit.soft or {}) do setSoft(tbl, edit.row, field, T.asset(assetPath)) end
    local kept, why = WC_Root(tbl:GetAddress())
    if not kept then error(path .. ' could not be kept: ' .. tostring(why), 0) end
    extraRows[path .. '|' .. edit.row] = { at = tbl:GetAddress(), row = edit.row }
    return state
end

-- Puts an asset in a list of assets, right after another one, unless it is there already.
local function insert(target, dotted, what)
    local at, last = holder(target, dotted)
    local list, new, after = at[last], T.asset(what.add), T.asset(what.after):GetAddress()
    local items, place = {}, nil
    for i = 1, #list do
        items[i] = list[i]
        local address = valid(items[i]) and items[i]:GetAddress()
        if address == new:GetAddress() then return end
        if address == after then place = i + 1 end
    end
    if not place then error(dotted .. ' has no ' .. what.after:match('[^.]+$'), 0) end
    for i = #items, place, -1 do list[i + 1] = items[i] end
    list[place] = new
    if #list ~= #items + 1 or list[place]:GetAddress() ~= new:GetAddress() then error(dotted .. ' did not take its new entry', 0) end
end

-- One object of the game changed in place (a row file's `class` edit: the class's default values; its `asset` edit: a data asset).
-- Returns 'edited', or 'loading' when it has to be asked again: a class is never touched in the pass that loads it (its defaults may
-- still be loading; reading them then crashed the game, 2026-12-16).
local function loading(o)
    return o:HasAnyFlags(EObjectFlags.RF_NeedLoad) or o:HasAnyFlags(EObjectFlags.RF_NeedPostLoad)
        or o:HasAnyInternalFlags(EInternalObjectFlags.AsyncLoading)
end
function T.editObject(path, edit)
    if not valid(assets[path]) then
        T.asset(path)
        return 'loading'
    end
    local target = edit.class and StaticFindObject((path:gsub('%.([^.]+)$', '.Default__%1'))) or assets[path]
    if not valid(target) or loading(assets[path]) or loading(target) then return 'loading' end
    for dotted, value in pairs(edit.values or {}) do setValue(target, dotted, value) end
    for dotted, assetPath in pairs(edit.soft or {}) do
        writeSoft(target:GetAddress(), edit.class and assets[path] or target:GetClass(), dotted, T.asset(assetPath))
        local at, last = holder(target, dotted)
        local got = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary'):Conv_SoftObjectReferenceToString(at[last]):ToString()
        if got ~= assetPath then error(dotted .. ' names ' .. got, 0) end
    end
    for dotted, assetPath in pairs(edit.objects or {}) do setObject(target, dotted, T.asset(assetPath)) end
    for dotted, what in pairs(edit.lists or {}) do insert(target, dotted, what) end
    return 'edited'
end

-- Puts one piece in the tables. Returns its base class's short name (for looks.lua) and a summary.
function T.apply(tbls, entry, tab)
    local p = entry.piece
    local placeables, groups = tbls.placeables, tbls.groups
    local base = placeables:FindRow(p.base)
    if not base then error('base ' .. p.base .. ' is not a game placeable', 0) end
    local baseGroup = base.m_BuildableGroupType.Name:ToString()
    local group = p.row .. '_Group'

    -- A piece goes in whole or not at all. The rows written below stay in the tables when a later step fails, and a half-added piece
    -- is in the build menu with its base's model and none of its own rows (1.1.6: a game build with no Sand Silo row for the Portal
    -- Console to copy in DT_ItemTableContainerItems left a Spice Silo named "Portal Console" in the WiseCore tab). So what the game's
    -- data has to give the piece is looked up first: the rows it is copied from, its section, its unlock set and its icon.
    local function copyable(path, tbl, source, name)
        local ok, why = pcall(T.checkClone, tbl, source, name)
        if not ok then error(path:match('%.([%w_]+)$') .. ': ' .. tostring(why), 0) end
    end
    copyable(T.PATHS.groups, groups, baseGroup, group)
    for _, t in ipairs(p.tables or {}) do
        if t.from then copyable(t.path, loadTable(t.path), t.from, p.row) end
    end
    local section = tbls.sections:FindRow(p.section)
    if not section then error('no build-menu section ' .. p.section, 0) end
    local set = p.unlock and tbls.unlocks:FindRow(p.unlock)
    if p.unlock and not set then error('no unlock set ' .. p.unlock, 0) end
    local icon = p.icon and T.texture(tbls, entry.dir .. '/' .. p.icon)
    if p.iconFrom then
        local other = placeables:FindRow(p.iconFrom)
        if not other then error('iconFrom: no placeable row ' .. p.iconFrom, 0) end
        local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
        local path = ksl:Conv_SoftObjectReferenceToString(other.m_BuildableIcon):ToString()
        if path == '' then error('iconFrom: ' .. p.iconFrom .. ' has no icon', 0) end
        icon = call(function() local a = LoadAsset(path) return a end) -- a game texture: a top-level asset
        if not valid(icon) then error('iconFrom: icon not found: ' .. path, 0) end
        WC_Root(icon:GetAddress())
    end

    local state = T.clone(tbls, placeables, p.base, p.row)
    local row = placeables:FindRow(p.row)
    row.m_DisplayName = FText(p.name)
    row.m_BuildableFaction.Name = FName(tab)

    -- its own build group: its own cost, its own place in the section
    T.clone(tbls, groups, baseGroup, group)
    row.m_BuildableGroupType.Name = FName(group)
    local costText = 'cost of ' .. p.base
    if p.cost then
        local tier, done = row.m_BuildableTier.Name:ToString(), false
        groups:FindRow(group).m_BuildableTierData:ForEach(function(k, v)
            if k:get().Name:ToString() == tier then
                local costs = v:get().m_PlacementCosts
                costs:Empty()
                local items = {}
                for item in pairs(p.cost) do items[#items + 1] = item end
                table.sort(items)
                for _, item in ipairs(items) do costs:Add({ Name = FName(item) }, p.cost[item]) end
                done = true
            end
        end)
        if not done then error('the base\'s build group has no ' .. tier .. ' cost', 0) end
        local parts = {}
        for item, n in pairs(p.cost) do parts[#parts + 1] = n .. ' ' .. item end
        table.sort(parts)
        costText = table.concat(parts, ', ')
    end
    local listed = false
    section.m_Buildables:ForEach(function(_, e) if e:get().Name:ToString() == group then listed = true end end)
    if not listed then section.m_Buildables[#section.m_Buildables + 1] = { Name = FName(group) } end

    if set then
        local there = false
        set.m_Buildables:ForEach(function(e) if e:get().Name:ToString() == p.row then there = true end end)
        if not there then set.m_Buildables:Add({ Name = FName(p.row) }) end
    end

    for field, value in pairs(p.values or {}) do row[field] = value end
    if p.placement then
        local boxes = row.m_PlaceableBoxesData
        if p.placement.box then
            boxes.m_PlacementCheckBox.m_LocalOffset = vec(p.placement.box.offset)
            boxes.m_PlacementCheckBox.m_Extent = vec(p.placement.box.extent)
        end
        if p.placement.corners then
            -- the probes' size from the base's first corner (reading past an array's end would grow it: check first)
            local extent = { X = 5, Y = 5, Z = 15 }
            if #boxes.m_Corners > 0 then
                local e = boxes.m_Corners[1].m_Extent
                extent = { X = e.X, Y = e.Y, Z = e.Z }
            end
            boxes.m_Corners:Empty()
            for i, c in ipairs(p.placement.corners) do
                boxes.m_Corners[i] = { m_LocalOffset = { X = c[1], Y = c[2], Z = 0 }, m_Extent = extent,
                    m_LocalRotation = { X = 0, Y = 0, Z = 0, W = 1 } }
            end
        end
    end
    if icon then setSoft(placeables, p.row, 'm_BuildableIcon', icon) end
    for _, t in ipairs(p.tables or {}) do
        local state2 = T.editRow(tbls, t.path, { from = t.from, row = p.row, values = t.values })
        costText = costText .. '; ' .. t.path:match('%.([%w_]+)$') .. ' row ' .. state2
    end
    -- The row's own model (m_StaticMesh) is left as the base's: the piece's model is changed on each placed piece
    -- (looks.lua), and the engine's decal layer follows the mesh actually shown, not the row.

    local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
    local classPath = ksl:Conv_SoftClassReferenceToString(row.m_Placeable):ToString()
    return classPath:match('%.([^.]+)$'), string.format('%s "%s" (%s, from %s): %s, %s, %s', p.row, p.name, state,
        p.base, p.section, p.unlock and ('unlocked with ' .. p.unlock) or 'no unlock', costText)
        .. (p.placementGate and ', with a placement gate' or ''), classPath
end

-- The WiseCore tab: a copy of the Placeables tab, with our title, icon and the sections our pieces use.
function T.applyTab(tbls, tab, title, sections, iconPath)
    local state = T.clone(tbls, tbls.tabs, T.TAB_SOURCE, tab)
    local row = tbls.tabs:FindRow(tab)
    row.m_DisplayName = FText(title)
    row.m_Subcategories:Empty()
    for i, s in ipairs(sections) do row.m_Subcategories[i] = { Name = FName(s) } end
    if iconPath then setSoft(tbls.tabs, tab, 'm_FactionIcon', T.texture(tbls, iconPath)) end
    return string.format('tab %s "%s" (%s): %s', tab, title, state, table.concat(sections, ', '))
end

-- Where the build groups stand: the groups table the game reads now (by path), the one WiseCore edited, and the
-- pieces whose <row>_Group is not in the live one. Plain data, for T.present and the debug build.
function T.groupStatus(tbls, rows)
    local live = T.live('groups')
    local status = { live = live and live:GetAddress(), missing = {} }
    if valid(tbls and tbls.groups) then status.stored = tbls.groups:GetAddress() end
    if live then
        for _, r in ipairs(rows) do
            if not WC_FindRow(status.live, key(r .. '_Group'), 0) then status.missing[#status.missing + 1] = r .. '_Group' end
        end
    end
    return status
end

-- A check that every piece's row is still in the placeables table, its group in the groups table the game reads now,
-- and its row in the other tables it was added to (a rebuilt or reloaded table would have lost them), made in steps:
-- presence.step(n) looks at the next n rows and returns present (false: one is missing), why (what is missing) and
-- done (the last row was looked at). All of it at once took 60 ms (2026-12-14, 21 pieces), a hitch every 5 s; main.lua
-- takes a few rows a tick and starts again when a pass is done. The stored tables can be freed ones: never touched
-- before they are checked, and again at every step.
function T.presence(tbls, rows)
    local extras = {}
    for _, e in pairs(extraRows) do extras[#extras + 1] = e end
    local self = { total = 2 * #rows + #extras }
    local cursor, live, placeAt, liveAt = 1, nil, nil, nil
    function self.step(n)
        if not valid(tbls.placeables) then return false, 'the placeables table was freed', true end
        if not valid(live) then
            live = T.live('groups')
            if not live then return false, 'the build groups table is not loaded', true end
            liveAt = live:GetAddress()
        end
        if not placeAt then placeAt = tbls.placeables:GetAddress() end
        while n > 0 and cursor <= self.total do
            local at, row, what
            if cursor <= #rows then
                at, row, what = placeAt, rows[cursor], ' is not in the placeables table'
            elseif cursor <= 2 * #rows then
                at, row, what = liveAt, rows[cursor - #rows] .. '_Group', ' is not in the build groups table the game reads'
            else
                local e = extras[cursor - 2 * #rows]
                at, row, what = e.at, e.row, ' is not in one of the other tables'
            end
            local index, number = T.rowKey(row)
            if not WC_FindRow(at, index, number) then
                local more = ''
                if cursor > #rows and cursor <= 2 * #rows then -- (the groups the game lacks, counted once, when one is missing)
                    local missing = T.groupStatus(tbls, rows).missing
                    if #missing > 1 then more = ' (nor ' .. (#missing - 1) .. ' more)' end
                    row = missing[1] or row
                end
                return false, row .. what .. more, true
            end
            cursor, n = cursor + 1, n - 1
        end
        return true, nil, cursor > self.total
    end
    return self
end

-- The whole check at once (the debug state, the tests).
function T.present(tbls, rows)
    local present, why = T.presence(tbls, rows).step(math.huge)
    return present, why
end

return T
