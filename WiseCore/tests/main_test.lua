-- Offline test for WiseCore 0.1 (Scripts/main.lua, tables.lua, looks.lua) against a fake UE4SS and game: run from the
-- repository root with lua5.4 WiseCore/tests/main_test.lua
-- The fake game has the five build tables (rows shaped as measured live, MODDING-NOTES "The build tables"), the
-- native core's WC_* functions (rows copied deeply, as the engine's AddRow does), textures, assets, and actors of the
-- Small Storage Container's class: ATMs (row WC_ATM), a build preview, and one of the game's own containers.
-- WiseCore runs from a temporary launcher folder with the real ATM piece file.
local passed, failed = 0, 0
local function check(cond, what)
    if cond then passed = passed + 1 else failed = failed + 1 io.stderr:write('FAIL: ' .. what .. '\n') end
end

-- ---- fake values ----------------------------------------------------------------------------------------------------
local nameIds, nextNameId = {}, 100
local function nameId(t) if not nameIds[t] then nextNameId = nextNameId + 1 nameIds[t] = nextNameId end return nameIds[t] end
-- like the engine: a name ending in _<digits> (no leading zero, nine digits at most) is the name before it with that number plus one
local function splitUE(t)
    local i = #t
    while i > 0 and t:sub(i, i):match('%d') do i = i - 1 end
    local digits = t:sub(i + 1)
    if i >= 2 and t:sub(i, i) == '_' and #digits >= 1 and #digits <= 9 and (digits:sub(1, 1) ~= '0' or #digits == 1) then
        return t:sub(1, i - 1), tonumber(digits) + 1
    end
    return t, 0
end
function FName(t)
    local base, number = splitUE(t)
    return { text = t, ToString = function() return t end, GetComparisonIndex = function() return nameId(base) end, GetNumber = function() return number end }
end
function FText(t) return { ToString = function() return t end } end
EFindName = { FNAME_Add = 1, FNAME_Find = 0 }
local function name(t) return FName(t) end

-- containers, shaped like UE4SS's: arrays (ForEach(i, elem), #, index read past the end grows), sets (ForEach(elem),
-- Add), maps (ForEach(k, v), Add, Empty). Methods live in metatables so a deep copy keeps them.
local Array, Set, Map = {}, {}, {}
Array.__len = function(a) return #a.items end
Array.__index = function(a, k)
    if type(k) == 'number' then
        if a.items[k] == nil then a.items[k] = {} end -- UE4SS grows an array read past its end
        return a.items[k]
    end
    return Array[k]
end
Array.__newindex = function(a, k, v) if type(k) == 'number' then a.items[k] = v else rawset(a, k, v) end end
function Array.ForEach(a, fn) for i, v in ipairs(a.items) do fn(i, { get = function() return v end }) end end
function Array.Empty(a) a.items = {} end
function Array.GetArrayNum(a) return #a.items end
local function array(items) return setmetatable({ items = items or {} }, Array) end
Set.__index = Set
function Set.ForEach(s, fn) for _, v in ipairs(s.items) do fn({ get = function() return v end }) end end
function Set.Add(s, v) s.items[#s.items + 1] = v end
local function set(items) return setmetatable({ items = items or {} }, Set) end
Map.__index = Map
function Map.ForEach(m, fn) for _, e in ipairs(m.items) do fn({ get = function() return e[1] end }, { get = function() return e[2] end }) end end
function Map.Add(m, k, v) m.items[#m.items + 1] = { k, v } end
function Map.Empty(m) m.items = {} end
local function map(items) return setmetatable({ items = items or {} }, Map) end

local function deepcopy(v, seen)
    if type(v) ~= 'table' then return v end
    seen = seen or {}
    if seen[v] then return seen[v] end
    local c = {}
    seen[v] = c
    for k, x in pairs(v) do c[deepcopy(k, seen)] = deepcopy(x, seen) end
    return setmetatable(c, getmetatable(v))
end
local function costs(group)
    local out = {}
    group.m_BuildableTierData:ForEach(function(k, v)
        v:get().m_PlacementCosts:ForEach(function(ik, iv) out[#out + 1] = k:get().Name:ToString() .. ':' .. ik:get().Name:ToString() .. '=' .. iv:get() end)
    end)
    table.sort(out)
    return table.concat(out, ',')
end

-- ---- objects ----------------------------------------------------------------------------------------------------
local nextAddress, byAddress = 0x1000, {}
local function object(t)
    nextAddress = nextAddress + 0x100
    t.address = nextAddress
    byAddress[t.address] = t
    t.IsValid = t.IsValid or function(self) return not self.gone end
    t.GetAddress = function(self) if self.freed then error('touched a freed object') end return self.address end
    t.GetFullName = t.GetFullName or function(self) return (self.cls or 'Object') .. ' ' .. (self.path or self.name or '?') end
    t.GetFName = t.GetFName or function(self) return name(self.name or (self.path or ''):match('%.([^.]+)$') or '?') end
    return t
end
local rooted = {}

-- row structs: the fields WiseCore asks offsets for (their live offsets)
local function rowStruct(fields)
    return object({ cls = 'ScriptStruct', name = 'Struct', ForEachProperty = function(_, fn)
        for f, at in pairs(fields) do -- (a struct field: { at, its struct })
            local inner = type(at) == 'table' and at[2]
            fn({ GetFName = function() return name(f) end, GetOffset_Internal = function() return inner and at[1] or at end,
                GetClass = function() return { GetFName = function() return name(inner and 'StructProperty' or 'SoftObjectProperty') end } end,
                GetStruct = function() return assert(inner, 'GetStruct on another kind of property crashes the game') end })
        end
    end, GetSuperStruct = function() return nil end })
end
local PLACEABLE_STRUCT = rowStruct({ m_BuildableIcon = 240, m_StaticMesh = 760 })
local TAB_STRUCT = rowStruct({ m_FactionIcon = 56 })
local OTHER_STRUCT = rowStruct({})

local rowAddress, rowAt = {}, {} -- row table <-> fake address
local function addressOfRow(row)
    if not rowAddress[row] then nextAddress = nextAddress + 0x2000 rowAddress[row] = nextAddress rowAt[nextAddress] = row end
    return rowAddress[row]
end
local tables = {}
local function dataTable(path, struct, rows)
    local t = object({ cls = path:find('CDT_', 1, true) and 'CompositeDataTable' or 'DataTable', path = path, rows = rows,
        RowStruct = struct, vanilla = deepcopy(rows) })
    t.FindRow = function(self, n) return self.rows[n] end
    tables[#tables + 1] = t
    return t
end
local SILO_CLASS = '/Game/Dune/Environment/Props/Interactables/BP_SpiceSiloContainer.BP_SpiceSiloContainer_C'
local CRATE = '/Game/Dune/Environment/Props/Neut/Crates/Meshes/SM_Env_Prop_Neut_Crate_Spice_01_A.SM_Env_Prop_Neut_Crate_Spice_01_A'
local TERMINAL = '/Game/Dune/Environment/Props/Hark/Terminals/Meshes/SM_Env_Prop_Hark_Terminal_Comms02.SM_Env_Prop_Hark_Terminal_Comms02'
-- the game's placement checks (classes) and ModRef's shared variables, for the placement gate
local STRICT = object({ cls = 'Class', name = 'PlaceableCanBePlaced', path = '/Script/DuneSandbox.PlaceableCanBePlaced' })
local CLAIM = object({ cls = 'Class', name = 'InsideLandclaimCanBePlaced', path = '/Script/DuneSandbox.InsideLandclaimCanBePlaced' })
local SHARED = {}
ModRef = { GetSharedVariable = function(_, k) return SHARED[k] end }
local placeableRows = {
    SpiceSilo_Placeable = {
        m_CanBePlacedFunctions = array({ STRICT }),
        m_DisplayName = FText('Small Storage Container'), m_BuildableFaction = { Name = name('Placeables') },
        m_BuildableGroupType = { Name = name('SpiceSilo') }, m_BuildableTier = { Name = name('Tier0') },
        m_Placeable = { path = SILO_CLASS }, m_InventoryMaxItemCount = 10, m_InventoryMaxItemVolume = 250,
        m_bCanConnectToInventoryCircuit = true, m_BuildableIcon = { path = '/Game/UI/T_Crate' }, m_StaticMesh = { path = CRATE },
        m_PlaceableBoxesData = { m_PlacementCheckBox = { m_LocalOffset = { X = 0, Y = 0, Z = 55 }, m_Extent = { X = 50, Y = 65, Z = 45 } },
            m_Corners = array({ { m_LocalOffset = { X = 40, Y = 55, Z = 0 }, m_Extent = { X = 5, Y = 5, Z = 15 } },
                { m_LocalOffset = { X = -40, Y = 55, Z = 0 }, m_Extent = { X = 5, Y = 5, Z = 15 } },
                { m_LocalOffset = { X = 40, Y = -55, Z = 0 }, m_Extent = { X = 5, Y = 5, Z = 15 } },
                { m_LocalOffset = { X = -40, Y = -55, Z = 0 }, m_Extent = { X = 5, Y = 5, Z = 15 } } }) },
    },
}
for i = 1, 120 do placeableRows['Filler' .. string.char(64 + i % 26) .. i // 26] = { m_DisplayName = FText('x') } end
placeableRows.MTX_Icon_Placeable = { m_DisplayName = FText('Sardaukar Dummy'), m_BuildableIcon = { path = '/Game/UI/T_Sardaukar.T_Sardaukar' } }
local loaded = false -- the tables appear on the second poll
local placeables = dataTable('/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData', PLACEABLE_STRUCT, placeableRows)
local groups = dataTable('/Game/Dune/Systems/Building/Data/CDT_BuildableGroupData.CDT_BuildableGroupData', OTHER_STRUCT, {
    SpiceSilo = { m_BuildableTierData = map({ { { Name = name('Tier0') }, { m_PlacementCosts = map({ { { Name = name('ScrapMetal') }, 35 } }) } } }) },
})
local tabs = dataTable('/Game/Dune/Systems/Building/Data/DT_BuildableUiCategory.DT_BuildableUiCategory', TAB_STRUCT, {
    Placeables = { m_DisplayName = FText('Placeables'), m_FactionIcon = { path = '/Game/UI/T_Machinery' },
        m_Subcategories = array({ { Name = name('Utilities') }, { Name = name('Fabricators') }, { Name = name('Refineries') }, { Name = name('Storage') } }) },
})
local sections = dataTable('/Game/Dune/Systems/Building/Data/DT_DuneBuildableUiSubcategory.DT_DuneBuildableUiSubcategory', OTHER_STRUCT, {
    Storage = { m_DisplayName = FText('Storage'), m_Buildables = array({ { Name = name('SpiceSilo') }, { Name = name('StorageContainer') } }) },
})
-- a plain table the game reads by placeable row name (like DT_PlaceableBlood_Settings)
local EXTRA_TABLE = '/Game/Data/DT_Extra.DT_Extra'
local extraTable = dataTable(EXTRA_TABLE, OTHER_STRUCT, { SpiceSilo_Placeable = { m_Rate = 5, m_Other = 1 } })
local unlocks = dataTable('/Game/Dune/Systems/Building/Data/DT_BuildableUnlockableSetsData.DT_BuildableUnlockableSetsData', OTHER_STRUCT, {
    BasicContainer_Patent = { m_Buildables = set({ { Name = name('GenericContainer_Placeable') } }) },
})

-- the game's item and vehicle-module tables (a mod's row file edits them): rows named like the game's, with a _<digits> tail
local ITEMS_PATH = '/Game/Dune/Systems/Items/CDT_BaseItems.CDT_BaseItems'
local MODULES_PATH, COMPOSITE_MODULES_PATH = '/Game/Dune/Systems/Vehicles/Modules/DT_Modules.DT_Modules', '/Game/Dune/Systems/Vehicles/CDT_Modules.CDT_Modules'
local DRIVE_MESH, OLD_MESH = '/Game/Props/SM_Drive.SM_Drive', '/Game/Props/SM_Old.SM_Old'
local MODULE_STRUCT = rowStruct({ m_StaticMesh = 72, m_StaticWeaponCollisionOverride = 168 })
local function moduleRow() return { m_StaticMesh = { path = OLD_MESH }, m_StaticWeaponCollisionOverride = { path = OLD_MESH }, m_Other = 9 } end
local itemsTable = dataTable(ITEMS_PATH, OTHER_STRUCT, { Drive_6 = { StaticData = { Name = FText('Drive') }, m_Weight = 4 } })
local modulesTable = dataTable(MODULES_PATH, MODULE_STRUCT, { Drive_7 = moduleRow() })
local compositeModules = dataTable(COMPOSITE_MODULES_PATH, MODULE_STRUCT, { Drive_7 = moduleRow() })

-- ---- the native core --------------------------------------------------------------------------------------------
local calls = { addRow = 0, findRow = 0 }
local function tableAt(a) for _, t in ipairs(tables) do if t.address == a then return t end end end
local function rowNamed(t, idx, number)
    for n, r in pairs(t.rows) do
        local base, num = splitUE(n)
        if nameId(base) == idx and num == (number or 0) then return n, r end
    end
end
function WC_Version() return 2 end
function WC_RowCount(a) local n = 0 for _ in pairs(tableAt(a).rows) do n = n + 1 end return n end
function WC_FindRow(a, idx, number)
    calls.findRow = calls.findRow + 1
    local t = tableAt(a)
    if not t then return nil end -- not a table (any more): the native core's guarded reads give nil
    local _, r = rowNamed(t, idx, number)
    return r and addressOfRow(r) or nil
end
function WC_AddRow(a, idx, number, src, donor)
    calls.addRow = calls.addRow + 1
    local t, d = tableAt(a), tableAt(donor)
    assert(t and d and d.cls == 'DataTable', 'AddRow: the donor must be a plain table')
    if rowNamed(t, idx, number) then return false, 'a row with that name exists' end
    local text
    for n, i in pairs(nameIds) do if i == idx then text = n end end
    if number > 0 then text = text .. '_' .. (number - 1) end
    t.rows[text] = deepcopy((assert(rowAt[src], 'source row')))
    return true
end
local fieldAt = { [56] = 'm_FactionIcon', [240] = 'm_BuildableIcon', [760] = 'm_StaticMesh', [72] = 'm_StaticMesh', [168] = 'm_StaticWeaponCollisionOverride' }
local softAt = {} -- address -> what to do with the path, for soft fields outside the tables
function WC_SetSoftObject(fieldAddress, obj)
    if softAt[fieldAddress] then softAt[fieldAddress](byAddress[obj].path) return true end
    for rowAddr, row in pairs(rowAt) do
        local f = fieldAt[fieldAddress - rowAddr]
        if f then row[f] = { path = byAddress[obj].path } return true end
    end
    return false, 'not a known field'
end
local passes, rootedIn = 0, {} -- the callbacks run so far, and in which one each object was kept (loaded)
function WC_Root(a) rooted[a] = true rootedIn[a] = rootedIn[a] or passes return true end

-- ---- engine libraries, assets, actors -----------------------------------------------------------------------------
local imported, textureN = {}, 0
local FALLBACK = 'r.Nanite.LoadFallbackMeshGeometryInCookedBuilds'
cvars = { [FALLBACK] = 0 } -- global: the console variables
local libs = {
    ['/Script/Engine.Default__KismetRenderingLibrary'] = object({ name = 'KRL', ImportFileAsTexture2D = function(_, ctx, path)
        textureN = textureN + 1
        imported[#imported + 1] = path
        return object({ cls = 'Texture2D', path = '/Engine/Transient.Texture2D_' .. textureN, file = path })
    end }),
    ['/Script/Engine.Default__KismetSystemLibrary'] = object({ name = 'KSL', Conv_SoftClassReferenceToString = function(_, s)
        return FText(s.path) end,
        Conv_SoftObjectReferenceToString = function(_, s) return FText(s.path) end,
        ExecuteConsoleCommand = function(_, ctx, cmd, pc)
            assert(ctx and ctx.isPC and pc == ctx, 'console commands go through a player controller')
            local n, v = cmd:match('^(%S+)%s+(%S+)$')
            cvars[n] = tonumber(v)
        end,
        GetConsoleVariableIntValue = function(_, n) return cvars[n] or 0 end }),
    ['/Script/Engine.PrimitiveComponent'] = object({ cls = 'Class', name = 'PrimitiveComponent' }),
}
libs[EXTRA_TABLE] = extraTable
for _, t in ipairs({ itemsTable, modulesTable, compositeModules }) do libs[t.path] = t end
libs[STRICT.path] = STRICT
libs[CLAIM.path] = CLAIM
-- the five build tables are found by path too (StaticFindObject), as in the game
for _, t in ipairs({ placeables, groups, tabs, sections, unlocks }) do libs[t.path] = t end
local NULL = { IsValid = function() return false end }
local assets = {}
function StaticFindObject(path) return libs[path] or assets[path] or NULL end
-- a mesh's own material of a slot (the same object every time, as UStaticMesh::GetMaterial gives it)
local owns = {}
local function own(path, i)
    owns[path .. '#' .. i] = owns[path .. '#' .. i]
        or object({ cls = 'MaterialInstanceDynamic', name = 'MID_own_' .. i, Parent = object({ name = 'MI_Own' }) })
    return owns[path .. '#' .. i]
end
-- a mesh keeps its non-Nanite geometry only if the console variable is 1 while it loads (the exe's rule)
function LoadAsset(path)
    if not assets[path] then
        assets[path] = object({ cls = 'StaticMesh', path = path, geometry = cvars[FALLBACK] == 1,
            GetMaterial = function(self, i) return own(self.path, i) end })
    end
    return assets[path]
end
local menuReady = false
local pc = object({ cls = 'MainMenuPlayerController', name = 'pc', isPC = true })

local actors = {}
local function component(n, mesh)
    return object({ name = n, StaticMesh = mesh, visible = true, collision = 1, bHiddenInGame = false, materials = {},
        GetMaterial = function(self, i)
            local mesh = self.StaticMesh
            return self.materials[i] or (mesh and mesh.GetMaterial and mesh:GetMaterial(i)) or NULL
        end,
        SetMaterial = function(self, i, m) self.materials[i] = m end,
        GetNumMaterials = function(self) return self.slots or 1 end,
        SetHiddenInGame = function(self, v) self.bHiddenInGame = v end,
        IsVisible = function(self) return self.visible end,
        SetVisibility = function(self, v) self.visible = v end,
        SetCollisionEnabled = function(self, c) self.collision = c end,
        SetStaticMesh = function(self, m) self.StaticMesh = m return true end })
end
-- the engine's decal overlay of a mesh ("<mesh>_MD"); only some models have one (the terminal does, the canister not)
local function md(path) return (path:gsub('/(SM_[%w_]+)%.(SM_[%w_]+)$', '/%1_MD.%2_MD')) end
local hasMD = {}
local SLOTS = {} -- material slots per mesh path (1 if not listed)
local BUILD_MATERIAL = object({ cls = 'MaterialInstanceConstant', name = 'MI_Building_Materialization_Brush' })
local function container(row, hologram)
    local a = object({ cls = 'BP_SpiceSiloContainer_C', name = 'BP_SpiceSiloContainer_C_' .. (#actors + 1),
        m_BuildingType = { Name = name(row) }, m_bIsHologram = hologram or false })
    local base = component('SM_Base', LoadAsset(CRATE))
    local decals = component('SM_Base_MeshDecals_' .. (#actors + 1), LoadAsset(md(CRATE)))
    -- like the engine: a new model with its own overlay gets it on the decal part; one without leaves the crate's
    base.SetStaticMesh = function(self, m)
        self.StaticMesh = m
        if hasMD[m.path] then decals.StaticMesh = LoadAsset(md(m.path)) end
        self.slots = SLOTS[m.path] or 1
        for i = 1, self.slots - 1 do self.materials[i] = own(m.path, i) end -- as the game: its own materials, opaque
        return true
    end
    if hologram then base.materials[0] = object({ cls = 'MaterialInstanceDynamic', name = 'MID_build', Parent = BUILD_MATERIAL }) end
    a.parts = { base, decals, component('SkeletalMeshComponent'), component('InteractionsComponentAutoBoxCollision') }
    a.K2_GetComponentsByClass = function(self)
        local l = {}
        for _, c in ipairs(self.parts) do l[#l + 1] = { get = function() return c end } end
        return l
    end
    actors[#actors + 1] = a
    return a
end
local function part(a, n) for _, c in ipairs(a.parts) do if c.name == n or c.name:match('^' .. n .. '_%d+$') then return c end end end

function FindAllOf(className)
    if className == 'DataTable' then return loaded and tables or nil end
    if className == 'PlayerController' then return menuReady and { pc } or nil end
    if className == 'BP_SpiceSiloContainer_C' then
        local l = {}
        for _, a in ipairs(actors) do if not a.gone then l[#l + 1] = a end end
        return #l > 0 and l or nil
    end
end

function FindFirstOf(className) local l = FindAllOf(className) return l and l[1] or NULL end
local queue, now = {}, 0
function ExecuteInGameThreadWithDelay(ms, fn) queue[#queue + 1] = { at = now + ms, fn = fn } end
local function run(ms)
    local stop = now + ms
    while true do
        table.sort(queue, function(a, b) return a.at < b.at end)
        local job = queue[1]
        if not job or job.at > stop then break end
        table.remove(queue, 1)
        now = math.max(now, job.at)
        passes = passes + 1
        job.fn()
    end
    now = stop
end
local logs = {}
local realPrint = print
function print(s) logs[#logs + 1] = tostring(s):gsub('\n$', '') end
local function logged(pattern) for _, l in ipairs(logs) do if l:find(pattern, 1, true) then return l end end return nil end

-- ---- the launcher folder: WiseCore, the ATM's piece file, a mod with a broken piece -------------------------------
local tmp = os.tmpname()
os.remove(tmp)
local mods = tmp .. '/L/Mods'
local function sh(cmd) assert(os.execute(cmd), cmd) end
sh(string.format('mkdir -p "%s/WiseCore" "%s/ATM/WiseCore" "%s/ATM/Icons" "%s/Ghost/WiseCore" "%s/Early/WiseCore" "%s/Rows/WiseCore" "%s/L/State"',
    mods, mods, mods, mods, mods, mods, tmp))
sh(string.format('cp -r WiseCore/Scripts WiseCore/Icons "%s/WiseCore/" && cp ATM/WiseCore/pieces.lua "%s/ATM/WiseCore/" && cp ATM/Icons/ATM.png "%s/ATM/Icons/"', mods, mods, mods))
local function write(path, text) local f = assert(io.open(path, 'w')) f:write(text) f:close() end
write(tmp .. '/L/State/active-mods.txt', 'WiseCore : 1\nATM : 1\nGhost : 1\nEarly : 1\nExtra : 1\nRows : 1\n')
sh(string.format('mkdir -p "%s/Extra/WiseCore"', mods))
write(mods .. '/Extra/WiseCore/pieces.lua', "return { { row = 'WC_Extra', base = 'SpiceSilo_Placeable', name = 'Extra', "
    .. "section = 'Storage', iconFrom = 'MTX_Icon_Placeable', tables = { { path = '" .. EXTRA_TABLE .. "', "
    .. "from = 'SpiceSilo_Placeable', values = { m_Rate = 0 } } }, model = { mesh = '/Game/Props/SM_Canister.SM_Canister' }, "
    .. "previewMeshes = { '/Game/Props/SM_Arm.SM_Arm', '/Game/Props/SM_Claws.SM_Claws', '/Game/Props/SM_Third.SM_Third' }, "
    .. "hide = { 'SkeletalMeshComponent' }, placementGate = true } }")
LoadAsset('/Game/Props/SM_Claws.SM_Claws') -- loaded by something else before WiseCore: without its non-Nanite geometry
local EARLY = '/Game/Props/SM_Early.SM_Early'
write(mods .. '/Early/WiseCore/pieces.lua', "return { { row = 'WC_Early', base = 'SpiceSilo_Placeable', name = 'Early', "
    .. "section = 'Storage', model = { mesh = '" .. EARLY .. "' } } }")
LoadAsset(EARLY) -- loaded by something else before WiseCore: without its non-Nanite geometry
write(mods .. '/Ghost/WiseCore/pieces.lua', "return { { row = 'WC_Ghost', base = 'NoSuchRow', name = 'Ghost', section = 'Storage' } }")

-- a game class and its defaults, still loading when it is first asked for
EObjectFlags = { RF_NeedLoad = 1, RF_NeedPostLoad = 2 }
EInternalObjectFlags = { AsyncLoading = 4 }
local HULK = '/Game/Vehicles/BP_Hulk.BP_Hulk_C'
local function loadable(t)
    t.HasAnyFlags = function(self)
        if rootedIn[self.address] == passes then touchedEarly = self.path end -- touched in the pass that loaded it: a crash in the game
        return self.busy == true
    end
    t.HasAnyInternalFlags = function() return false end
    return object(t)
end
libs[HULK] = loadable({ cls = 'BlueprintGeneratedClass', path = HULK })
local hulkDefaults = loadable({ cls = 'BP_Hulk_C', path = '/Game/Vehicles/BP_Hulk.Default__BP_Hulk_C', m_bIsDeprecated = true, busy = true,
    m_AudioEvents = { m_Start = { path = '/Game/A/AD_Old.AD_Old' }, m_Hit = NULL } })
libs[hulkDefaults.path] = hulkDefaults
local parentClass = rowStruct({ m_AudioEvents = { 640, rowStruct({ m_Start = 48 }) } })
libs[HULK].ForEachProperty = function() end
libs[HULK].GetSuperStruct = function() return parentClass end
softAt[hulkDefaults.address + 688] = function(path) hulkDefaults.m_AudioEvents.m_Start = { path = path } end
-- a list of assets, one of them to be put after the second
local function category(n) local c = loadable({ cls = 'Category', path = '/Game/Cat/DA_' .. n .. '.DA_' .. n }) libs[c.path] = c return c end
local bike, crawler, hulkCategory, gem = category('Bike'), category('Crawler'), category('Hulk'), category('Gem')
local categories = loadable({ cls = 'CategoryTree', path = '/Game/Cat/DA_Tree.DA_Tree', SubCategories = array({ bike, crawler, gem }) })
libs[categories.path] = categories

-- the ambient sound settings: the parts beside which the game plays no hum, without the one the mods draw with; the second (the Polar Cap's) never finishes loading in this test
local silentPart = object({ cls = 'Class', name = 'ControlPointMeshComponent', path = '/Script/Landscape.ControlPointMeshComponent' })
local listedPart = object({ cls = 'Class', name = 'BuildableStaticSocketComponent', path = '/Script/DuneSandbox.BuildableStaticSocketComponent' })
libs[silentPart.path], libs[listedPart.path] = silentPart, listedPart
local SOUND = '/Game/Dune/Audio/Settings/BP_ProceduralEnvironmentSettings.'
local soundClass = loadable({ cls = 'Class', path = SOUND .. 'BP_ProceduralEnvironmentSettings_C' })
local soundDefaults = loadable({ cls = 'Settings', path = SOUND .. 'Default__BP_ProceduralEnvironmentSettings_C',
    m_IgnoredStaticMeshClasses = array({ object({ name = 'BuildingSocketComponent' }), listedPart }) })
libs[soundClass.path], libs[soundDefaults.path] = soundClass, soundDefaults

-- a mod with only a row file (no piece): a part item copied into the composite items table alone, a module row edited in the plain table
-- and its composite, and an edit whose source row is not there yet (it fails, and is tried again)
write(mods .. '/Rows/WiseCore/rows.lua', "return { "
    .. "{ tables = { '" .. ITEMS_PATH .. "' }, row = 'Drive_7', from = 'Drive_6', text = { ['StaticData.Name'] = 'Dropship Drive' } }, "
    .. "{ tables = { '" .. MODULES_PATH .. "', '" .. COMPOSITE_MODULES_PATH .. "' }, row = 'Drive_7', "
    .. "soft = { m_StaticMesh = '" .. DRIVE_MESH .. "', m_StaticWeaponCollisionOverride = '" .. DRIVE_MESH .. "' } }, "
    .. "{ tables = { '" .. ITEMS_PATH .. "' }, row = 'Late_7', from = 'Late_6' }, "
    .. "{ class = '" .. HULK .. "', values = { m_bIsDeprecated = false }, soft = { ['m_AudioEvents.m_Start'] = '/Game/A/AD_Start.AD_Start' }, "
    .. "objects = { ['m_AudioEvents.m_Hit'] = '/Game/A/AD_Hit.AD_Hit' } }, "
    .. "{ asset = '/Game/Cat/DA_Tree.DA_Tree', lists = { SubCategories = { add = '/Game/Cat/DA_Hulk.DA_Hulk', after = '/Game/Cat/DA_Crawler.DA_Crawler' } } } }")

-- a placed ATM, the build preview, and a game container, before WiseCore starts (a world loaded later has them too)
local atm = container('WC_ATM')
hasMD[TERMINAL] = true
SLOTS[TERMINAL] = 4 -- body, lights, screen, red light
SLOTS['/Game/Props/SM_Canister.SM_Canister'] = 2
local CANISTER = '/Game/Props/SM_Canister.SM_Canister'
local preview = container('WC_ATM', true)
local chest = container('SpiceSilo_Placeable')
libs[SILO_CLASS .. ':SM_Base_GEN_VARIABLE'] = object({ name = 'SM_Base_GEN_VARIABLE', StaticMesh = LoadAsset(CRATE) })

-- ---- start ------------------------------------------------------------------------------------------------------
-- A DEBUG build has Scripts/debug.lua (build.sh debug); here a stub records what main.lua hands it. The release has none
-- (the run above this change passed without it: nothing is loaded and nothing is logged).
write(mods .. '/WiseCore/Scripts/debug.lua', 'return function(ctx) DEBUG_CTX = ctx end')
local manifest = assert(io.open('WiseCore/mod.json'))
local version = manifest:read('a'):match('"version"%s*:%s*"([^"]*)"')
manifest:close()
dofile(mods .. '/WiseCore/Scripts/main.lua')
check(DEBUG_CTX and DEBUG_CTX.root == mods .. '/WiseCore' and DEBUG_CTX.version == version and type(DEBUG_CTX.state) == 'function',
    'a DEBUG build: Scripts/debug.lua is called with the folder, the version and a state function')
check(logged('[WiseCore] DEBUG build: placement diagnostics go to ' .. mods .. '/WiseCore/debug.log'), 'and WiseCore says so')
check(#DEBUG_CTX.state().found == 4 and DEBUG_CTX.state().tablesFound == false, 'its state: four pieces found, the build tables not found yet')
check(logged('[WiseCore] 4 piece(s) found and 5 row edit(s); waiting for the build tables'), 'four pieces and five row edits found at start (ATM, ghost, early, extra; Rows)')
run(600)
check(logged('waiting for groups, placeables, sections, tabs, unlocks') and calls.addRow == 0, 'it waits for the tables')
loaded = true
run(500)
check(logged('[WiseCore] ready (' .. version .. '): 3 of 4 piece(s) in the WiseCore tab, 2 of 5 row edit(s) done'), 'ready: three pieces added, one refused, two row edits done, three not')
check(logged('Rows class: BP_Hulk_C loading') and hulkDefaults.m_bIsDeprecated == true, 'a class is not touched in the pass that loads it')
check(logged('Rows asset: DA_Tree loading') and #categories.SubCategories == 3, 'an asset edit waits, too')
run(500)
local silentList = soundDefaults.m_IgnoredStaticMeshClasses
check(#silentList == 3 and silentList[3] == silentPart and silentList[2] == listedPart and logged('BP_ProceduralEnvironmentSettings: the silent part is on its list'),
    'the part the mods draw humming models with goes on the game\'s silent list')
check(logged('Rows asset: DA_Tree edited') and #categories.SubCategories == 4 and categories.SubCategories[2] == crawler
    and categories.SubCategories[3] == hulkCategory and categories.SubCategories[4] == gem, 'an asset edit is done half a second later: the new entry after the one named')
check(DEBUG_CTX.state().tablesFound == true and DEBUG_CTX.state().applied.WC_ATM ~= nil and DEBUG_CTX.state().applied.WC_Ghost == nil and type(DEBUG_CTX.state().present) == 'boolean', 'the debug state follows: tables found, ATM applied, the ghost piece not, rows checked')
-- iconFrom and tables (the Training Dummy's icon, the Blood Tank's blood settings row)
local extra = placeables.rows.WC_Extra
check(extra and extra.m_BuildableIcon.path == '/Game/UI/T_Sardaukar.T_Sardaukar' and rooted[assets['/Game/UI/T_Sardaukar.T_Sardaukar'].address],
    'iconFrom: the other row\'s icon, loaded and kept alive')
check(extraTable.rows.WC_Extra and extraTable.rows.WC_Extra.m_Rate == 0 and extraTable.rows.WC_Extra.m_Other == 1,
    'tables: a copy of the game row in the other table, named like the piece, with its values')
check(extraTable.rows.SpiceSilo_Placeable.m_Rate == 5, 'tables: the game\'s own row is untouched')
check(rooted[extraTable.address], 'tables: the other table is kept alive (rooted)')
check(logged('waiting for the main menu to load the models') and assets[TERMINAL] == nil,
    'the models wait for the main menu (a player controller for the console command)')
menuReady = true
run(500)
check(assets[TERMINAL] and assets[TERMINAL].geometry == true, 'the ATM\'s model is loaded while the console variable is 1')
check(cvars[FALLBACK] == 0, 'the console variable is put back to 0 at once')
check(assets[CRATE].geometry == false, 'nothing else was loaded with it')
check(logged('WC_Early: its model was loaded before WiseCore (or without its non-Nanite geometry): its build preview shows SpiceSilo_Placeable instead'),
    'a model loaded by something else first is reported')
check(logged('models loaded: 2 piece(s) show their model on build previews'), 'two pieces show their model on previews')
-- previewMeshes: loaded like a model (while the console variable is 1, then put back), kept alive, and not shown by WiseCore
check(assets['/Game/Props/SM_Arm.SM_Arm'] and assets['/Game/Props/SM_Arm.SM_Arm'].geometry == true and rooted[assets['/Game/Props/SM_Arm.SM_Arm'].address],
    'a preview mesh is loaded with its non-Nanite geometry and kept alive')
check(logged('WC_Extra: preview mesh SM_Claws was loaded before WiseCore (or without its non-Nanite geometry): its ghost would not be drawn'),
    'a preview mesh something else loaded first is reported')
check(logged('WC_Extra: 2 of 3 preview mesh(es) ready for ghosts'), 'and the log counts the ones ready for ghosts')
check(cvars[FALLBACK] == 0, 'the console variable is back at 0 after the preview meshes too')

-- the placement gate (a piece's `placementGate`): the row's check follows the mod's shared variable, frame by frame
local GATE = 'WiseCore.PlacementGate.WC_Extra'
check(logged('placement gates: following the shared variables WiseCore.PlacementGate.<row>'), 'a gated piece starts the gate loop')
local function checkOf(row) return row.m_CanBePlacedFunctions[1] end
local gated, plain, game = placeables.rows.WC_Extra, placeables.rows.WC_ATM, placeables.rows.SpiceSilo_Placeable
run(100)
check(checkOf(gated).address == STRICT.address, 'a gated piece starts with the game\'s strict check')
SHARED[GATE] = 1
run(40)
check(checkOf(gated).address == CLAIM.address, 'the mod sets the variable to 1: the row\'s check becomes "inside your base"')
check(checkOf(plain).address == STRICT.address and checkOf(game).address == STRICT.address,
    'a piece without a gate and the game\'s own row keep the strict check')
SHARED[GATE] = 0
run(40)
check(checkOf(gated).address == STRICT.address, 'the mod sets it to 0: the strict check is back')
SHARED[GATE] = true
run(40)
check(checkOf(gated).address == CLAIM.address, 'true opens it too')
SHARED[GATE] = nil
run(40)
check(checkOf(gated).address == STRICT.address, 'no variable at all means closed')
check(not logged('placement gate: '), 'no gate error was logged')

-- Continue: a world load. Its garbage collection frees a loaded table that nothing keeps (DT_PlaceableBlood_Settings:
-- the game's pieces look it up by path as they start), and the game loads it again from its package, without our row.
-- Before 0.2.3 the Blood Tank's row was lost so at every world load (21 "requested row 'WC_BloodTank' not in
-- DataTable" warnings each time).
local function worldLoad()
    for path, t in pairs(libs) do
        if t.rows and not rooted[t.address] then
            t.gone = true
            for i, x in ipairs(tables) do if x == t then table.remove(tables, i) break end end
            libs[path] = dataTable(path, t.RowStruct, deepcopy(t.vanilla))
        end
    end
end
worldLoad()
check(libs[EXTRA_TABLE] == extraTable and extraTable.rows.WC_Extra and extraTable.rows.WC_Extra.m_Rate == 0,
    'a world load keeps the other table, and our row in it')
check(rooted[groups.address] and rooted[placeables.address] and rooted[tabs.address] and rooted[sections.address] and rooted[unlocks.address],
    'the five build tables are kept alive (rooted)')
check(libs[groups.path] == groups and groups.rows.WC_ATM_Group and groups.rows.WC_Early_Group and groups.rows.SpiceSilo,
    'a world load keeps the build groups table, and our groups in it (the game reads a piece\'s group there)')
check(not logged('NOT kept alive'), 'no table failed to be kept')
check(logged('Ghost piece WC_Ghost NOT added: base NoSuchRow is not a game placeable'), 'the bad piece is named, with why')
check(logged('WC_ATM "ATM" (added, from SpiceSilo_Placeable): Storage, unlocked with BasicContainer_Patent, 10 IronBar, 20 AluminiumBar')
    or logged('WC_ATM "ATM" (added, from SpiceSilo_Placeable): Storage, unlocked with BasicContainer_Patent, 20 AluminiumBar, 10 IronBar'),
    'the ATM\'s line: ' .. tostring(logged('WC_ATM "ATM"')))

-- the row
local row, base = placeables.rows.WC_ATM, placeables.rows.SpiceSilo_Placeable
check(row and row ~= base, 'WC_ATM is a row of its own')
check(row.m_DisplayName:ToString() == 'ATM' and row.m_BuildableFaction.Name:ToString() == 'WiseCore'
    and row.m_BuildableGroupType.Name:ToString() == 'WC_ATM_Group', 'its name, the WiseCore tab, its own group')
check(row.m_Placeable.path == SILO_CLASS, 'the base\'s game class (what the save names)')
check(row.m_InventoryMaxItemCount == 0 and row.m_InventoryMaxItemVolume == 0 and row.m_bCanConnectToInventoryCircuit == false,
    'its values: no storage')
local box = row.m_PlaceableBoxesData
check(box.m_PlacementCheckBox.m_LocalOffset.Y == 7 and box.m_PlacementCheckBox.m_LocalOffset.Z == 105
    and box.m_PlacementCheckBox.m_Extent.X == 65 and box.m_PlacementCheckBox.m_Extent.Z == 95, 'its placement box')
check(#box.m_Corners == 4 and box.m_Corners.items[1].m_LocalOffset.X == -65 and box.m_Corners.items[4].m_LocalOffset.Y == 46
    and box.m_Corners.items[2].m_Extent.Z == 15, 'its four corner probes, the base\'s probe size')
check(base.m_DisplayName:ToString() == 'Small Storage Container' and base.m_BuildableGroupType.Name:ToString() == 'SpiceSilo'
    and base.m_InventoryMaxItemCount == 10 and base.m_PlaceableBoxesData.m_PlacementCheckBox.m_LocalOffset.Z == 55
    and base.m_BuildableIcon.path == '/Game/UI/T_Crate', 'the game\'s Small Storage Container is untouched')

-- cost, section, unlock
check(costs(groups.rows.WC_ATM_Group) == 'Tier0:AluminiumBar=20,Tier0:IronBar=10', 'its cost: ' .. costs(groups.rows.WC_ATM_Group))
check(costs(groups.rows.SpiceSilo) == 'Tier0:ScrapMetal=35', 'the container\'s group still costs 35 Scrap Metal')
local storage = {}
sections.rows.Storage.m_Buildables:ForEach(function(_, e) storage[#storage + 1] = e:get().Name:ToString() end)
check(table.concat(storage, ',') == 'SpiceSilo,StorageContainer,WC_ATM_Group,WC_Early_Group,WC_Extra_Group', 'its group in the Storage section, once')
local unlocked = false
unlocks.rows.BasicContainer_Patent.m_Buildables:ForEach(function(e) if e:get().Name:ToString() == 'WC_ATM' then unlocked = true end end)
check(unlocked, 'unlocked with the basic container')

-- icons and model
check(row.m_BuildableIcon.path:match('^/Engine/Transient%.Texture2D_') and #imported == 2, 'its icon: an imported texture')
local iconFile
for _, p in ipairs(imported) do if p:find('/ATM/Icons/ATM.png', 1, true) then iconFile = p end end
check(iconFile and iconFile:sub(1, #mods) == mods, 'the icon file, from the ATM\'s own folder')
check(row.m_StaticMesh.path == CRATE and rooted[assets[TERMINAL].address],
    'the row keeps its base\'s model (the decal layer follows the mesh shown); the terminal is loaded and kept alive')
local roots = 0
for _ in pairs(rooted) do roots = roots + 1 end
run(5000)
check(logged('BP_ProceduralEnvironmentSettings_PolarCap: NOT edited, models drawn by mods may hum: loading') and #silentList == 3,
    'settings that cannot be edited are said, and stop nothing')
check(roots == 27, 'the two sound settings and the two parts named in them, three textures, three models, three preview meshes, the other table, the five build tables, the three tables of the row file, its mesh, its class, its asset and the two that go with it kept alive (rooted): ' .. roots)

-- the row file of a mod without pieces (Rows): rows named _<digits> found and copied by their split name and number
local copied, edited = itemsTable.rows.Drive_7, modulesTable.rows.Drive_7
check(copied and copied.m_Weight == 4 and copied.StaticData.Name:ToString() == 'Dropship Drive' and itemsTable.rows.Drive_6.StaticData.Name:ToString() == 'Drive',
    'a row edit: the row is copied (Drive_7 from Drive_6, found by its name and number) and its text set, the source untouched')
check(modulesTable.rows.Drive_7.m_StaticMesh.path == DRIVE_MESH and compositeModules.rows.Drive_7.m_StaticMesh.path == DRIVE_MESH
    and compositeModules.rows.Drive_7.m_StaticWeaponCollisionOverride.path == DRIVE_MESH and modulesTable.rows.Drive_7.m_Other == 9,
    'a row edit: the soft references are set in both tables, the row\'s other fields untouched')
local moduleRows = 0
for _ in pairs(modulesTable.rows) do moduleRows = moduleRows + 1 end
check(modulesTable.rows.Drive_7 == edited and moduleRows == 1 and itemsTable.rows.Drive_7 ~= nil, 'an edit without a copy does not add rows')
check(rooted[assets[DRIVE_MESH].address] and rooted[itemsTable.address] and rooted[modulesTable.address] and rooted[compositeModules.address],
    'the row file\'s tables and its asset are kept alive')
check(logged('Rows row Drive_7: CDT_BaseItems added') and logged('Rows row Drive_7: DT_Modules edited, CDT_Modules edited'),
    'each edit is logged: what happened in which table')
check(logged('Rows row Late_7 NOT edited: CDT_BaseItems: no row Late_6 to copy') and itemsTable.rows.Late_7 == nil,
    'an edit that cannot be done is named with why, and the others went on')

-- the tab
local tab = tabs.rows.WiseCore
local tabSections = {}
tab.m_Subcategories:ForEach(function(_, e) tabSections[#tabSections + 1] = e:get().Name:ToString() end)
check(tab and tab.m_DisplayName:ToString() == 'WiseCore' and table.concat(tabSections, ',') == 'Storage',
    'the WiseCore tab: its title, only the sections its pieces use')
check(tab.m_FactionIcon.path:match('^/Engine/Transient') and tabs.rows.Placeables.m_FactionIcon.path == '/Game/UI/T_Machinery'
    and #tabs.rows.Placeables.m_Subcategories == 4, 'the tab\'s icon is ours; the Placeables tab is untouched')

-- ---- looks ------------------------------------------------------------------------------------------------------
run(250)
check(part(atm, 'SM_Base').StaticMesh.path == TERMINAL and not part(atm, 'SkeletalMeshComponent').visible
    and part(atm, 'SkeletalMeshComponent').collision == 0, 'the placed ATM: the terminal, its crate body hidden')
check(part(preview, 'SM_Base').StaticMesh.path == TERMINAL, 'the build preview shows the terminal')
check(part(preview, 'SkeletalMeshComponent').bHiddenInGame == true and part(preview, 'SkeletalMeshComponent').collision == 1,
    'on the preview the crate lid is hidden in game (the game resets a preview\'s visibility, not that flag)')
-- moving a placed piece: the game resets its parts' visibility (the lid we hid shows again): the lid is hidden in game too, the flag the
-- game leaves alone, from the start and on every pass (no signal of a move is needed)
do
    local moved, still = container('WC_ATM'), container('WC_ATM')
    run(250)
    local lid = part(moved, 'SkeletalMeshComponent')
    check(not lid.visible and lid.bHiddenInGame == true and part(still, 'SkeletalMeshComponent').bHiddenInGame == true,
        'a placed ATM: the lid is hidden by visibility and in game')
    check(not logged('showed again'), 'and nothing is told yet')
    lid.visible, lid.bHiddenInGame = true, false -- the game, once the Move tool has the piece
    run(250)
    check(lid.bHiddenInGame == true and part(moved, 'SM_Base').StaticMesh.path == TERMINAL,
        'the game showed the lid again: hidden in game again, the model kept (no signal of a move needed)')
    check(logged('showed again and was hidden again'), 'and the log says so, once')
    lid.bHiddenInGame = false
    run(250)
    local told = 0
    for _, l in ipairs(logs) do if l:find('showed again', 1, true) then told = told + 1 end end
    check(lid.bHiddenInGame == true and told == 1, 'and again the next time, without telling again')
end
check(part(chest, 'SM_Base').StaticMesh.path == CRATE and part(chest, 'SkeletalMeshComponent').visible
    and part(chest, 'SkeletalMeshComponent').collision == 1, 'the game\'s own container is left alone')
check(part(atm, 'InteractionsComponentAutoBoxCollision').visible, 'other parts are left alone')

-- decals: the pass after the swap, a model with its own overlay keeps it, one without hides the crate's stripes
local bin = container('WC_Extra')
local binPreview = container('WC_Extra', true)
run(250)
check(part(bin, 'SM_Base').StaticMesh.path == CANISTER and part(bin, 'SM_Base_MeshDecals').visible
    and part(binPreview, 'SM_Base').StaticMesh.path == CANISTER, 'the canister is on (decals not judged yet: the engine\'s turn)')
run(250)
local stripes = part(bin, 'SM_Base_MeshDecals')
check(stripes.bHiddenInGame == true, 'a placed piece whose model has no overlay: the crate\'s stripes are hidden')
stripes.bHiddenInGame = false -- the engine makes them anew, or a model hidden and shown again brings them along
run(250)
check(stripes.bHiddenInGame == true, 'and stay hidden when the model was hidden and shown again')
check(part(binPreview, 'SM_Base_MeshDecals').bHiddenInGame == true, 'the same on its preview (hidden in game)')
check(part(atm, 'SM_Base_MeshDecals').StaticMesh.path == md(TERMINAL) and not part(atm, 'SM_Base_MeshDecals').bHiddenInGame,
    'a placed ATM keeps the terminal\'s own decals')
check(part(preview, 'SM_Base_MeshDecals').StaticMesh.path == md(TERMINAL) and part(preview, 'SM_Base_MeshDecals').bHiddenInGame == false,
    'the ATM preview keeps the terminal\'s own decals')
local pb = part(preview, 'SM_Base')
check(pb.materials[1] == pb.materials[0] and pb.materials[2] == pb.materials[0] and pb.materials[3] == pb.materials[0],
    'every slot of the ATM preview has the build material (no opaque parts)')
local bb = part(binPreview, 'SM_Base')
check(bb.materials[1] == bb.materials[0] and bb.materials[0].Parent == BUILD_MATERIAL, 'the canister preview too')
-- a preview whose slot 0 isn't the build material (yet): its other slots are not given that opaque material
local early2 = container('WC_ATM', true)
part(early2, 'SM_Base').materials[0] = own('x', 0)
run(500)
local e2 = part(early2, 'SM_Base')
check(e2.StaticMesh.path == TERMINAL and e2.materials[1] ~= e2.materials[0], 'no build material on slot 0: the slots are left alone')
local ab = part(atm, 'SM_Base')
check(ab.materials[1] ~= nil and ab.materials[1].name == 'MID_own_1', 'a placed piece keeps its own materials')
binPreview.m_BuildingType = { Name = name('SpiceSilo_Placeable') } -- the pool hands it to a game container
run(250)
check(part(binPreview, 'SM_Base').StaticMesh.path == CRATE and part(binPreview, 'SM_Base_MeshDecals').bHiddenInGame == false
    and part(binPreview, 'SkeletalMeshComponent').bHiddenInGame == false, 'handed to a game container: its model, lid and stripes back')

-- the game puts the base's model back on a pooled preview: WiseCore puts the terminal on again
part(preview, 'SM_Base').StaticMesh = assets[CRATE]
run(250)
check(part(preview, 'SM_Base').StaticMesh.path == TERMINAL, 'a preview reset to the base gets the terminal again')
-- the pool hands a preview that showed the terminal to the game's own container: its crate comes back
preview.m_BuildingType = { Name = name('SpiceSilo_Placeable') }
run(250)
check(part(preview, 'SM_Base').StaticMesh.path == CRATE and part(preview, 'SkeletalMeshComponent').bHiddenInGame == false,
    'a game container\'s preview gets its own model and its lid back')
-- a preview of the piece whose model lacks the geometry stays its base
local early = container('WC_Early', true)
run(250)
check(part(early, 'SM_Base').StaticMesh.path == CRATE and part(early, 'SkeletalMeshComponent').bHiddenInGame == false,
    'a preview whose model lacks the geometry stays its base, whole')
local earlyPlaced = container('WC_Early')
run(250)
check(part(earlyPlaced, 'SM_Base').StaticMesh.path == EARLY, 'the placed piece still gets its model (Nanite draws it)')

-- the ATM mod takes its part over (an invisible box): WiseCore does not put the terminal back
local cube = LoadAsset('/Engine/BasicShapes/Cube.Cube')
part(atm, 'SM_Base').StaticMesh = cube
run(5000)
check(part(atm, 'SM_Base').StaticMesh == cube, 'once dressed, a piece is left to its mod (no fight over SM_Base)')

-- a new piece is dressed within a pass
local second = container('WC_ATM')
run(250)
check(part(second, 'SM_Base').StaticMesh.path == TERMINAL, 'a newly placed ATM is dressed within 250 ms')

-- swatches (live 2026-12-07: the game's colour swatch puts a dynamic copy of the BASE's material on slot 0, magenta on
-- our model): a swatched piece gets its model's own materials back, every time; others and taken-over parts are left alone
local function swatch(a, n) a.m_CurrentSwatchCustomization = FName(n) end
local function dynamicOfBase(n) return object({ cls = 'MaterialInstanceLayeredDynamic', name = n, Parent = object({ name = 'ML_Crate' }) }) end
local terminal = LoadAsset(TERMINAL)
local swatched, plain = container('WC_ATM'), container('WC_ATM')
swatch(plain, 'None')
run(250) -- both dressed
check(part(swatched, 'SM_Base').StaticMesh.path == TERMINAL, 'swatch: the piece is dressed')
swatch(swatched, 'Watershippers Global')
part(swatched, 'SM_Base').materials[0] = dynamicOfBase('MIL_swatch')
part(swatched, 'SM_Base').materials[2] = dynamicOfBase('MIL_swatch_2')
part(plain, 'SM_Base').materials[0] = dynamicOfBase('MIL_other')
run(250)
local sb = part(swatched, 'SM_Base')
check(sb.materials[0] == terminal:GetMaterial(0) and sb.materials[2] == terminal:GetMaterial(2)
    and sb:GetMaterial(1) == terminal:GetMaterial(1), 'a swatched piece: every slot has its model\'s own material again')
check(part(plain, 'SM_Base').materials[0].name == 'MIL_other', 'a piece with no swatch (None) is left alone')
part(swatched, 'SM_Base').materials[0] = dynamicOfBase('MIL_again') -- the player customizes it again
run(250)
check(part(swatched, 'SM_Base').materials[0] == terminal:GetMaterial(0), 'a swatch applied again is undone again')
swatch(swatched, 'None')
part(swatched, 'SM_Base').materials[0] = dynamicOfBase('MIL_mod')
run(250)
check(part(swatched, 'SM_Base').materials[0].name == 'MIL_mod', 'with the swatch gone it is left alone (its mod\'s material stays)')
swatch(atm, 'Watershippers Global') -- the ATM mod's part shows the cube: not ours to touch
part(atm, 'SM_Base').materials[0] = dynamicOfBase('MIL_atm')
run(250)
check(part(atm, 'SM_Base').materials[0].name == 'MIL_atm', 'a swatched piece whose mod took the part over is left alone')

-- a table rebuilt (rows lost): they come back within 5 s, without copies twice
placeables.rows.WC_ATM = nil
local before = calls.addRow
run(5000)
check(logged('a piece row went missing') and placeables.rows.WC_ATM and placeables.rows.WC_ATM.m_DisplayName:ToString() == 'ATM',
    'a lost row is added again')
storage = {}
sections.rows.Storage.m_Buildables:ForEach(function(_, e) storage[#storage + 1] = e:get().Name:ToString() end)
check(table.concat(storage, ',') == 'SpiceSilo,StorageContainer,WC_ATM_Group,WC_Early_Group,WC_Extra_Group' and calls.addRow > before
    and costs(groups.rows.WC_ATM_Group) == 'Tier0:AluminiumBar=20,Tier0:IronBar=10',
    'applied again: the section still lists the group once, the cost is the same')
check(#imported == 2, 'the icons are not imported twice')

-- the other table loses our row (rebuilt by the game): T.present counts it as missing, so main.lua applies the pieces
-- again and it comes back within 5 s, the game's own row untouched. (T.present is checked on its own: here the refused
-- Ghost piece's row is never there, so main.lua applies the pieces every 5 s whatever T.present says of the others.)
local T2 = dofile(mods .. '/WiseCore/Scripts/tables.lua')
local tbls2 = { placeables = placeables, groups = groups, tabs = tabs, sections = sections, unlocks = unlocks }
local extraPiece = dofile(mods .. '/Extra/WiseCore/pieces.lua')[1]
check(pcall(T2.apply, tbls2, { mod = 'Extra', dir = mods .. '/Extra', piece = extraPiece }, 'WiseCore')
    and T2.present(tbls2, { 'WC_Extra' }), 'present: the piece\'s rows are all in their tables')
-- A piece goes in whole or not at all: one whose copy source in another table, or whose base's build group, is not there is refused before
-- any row is written. (Up to 1.1.5 its placeables row, group, section entry and unlock were written first and the failure came last: the
-- reporter's older game build, 2026-12-20, had no Sand Silo row for the Portal Console to copy, and a Spice Silo named "Portal Console" was left
-- in the build menu.)
placeables.rows.OrphanBase_Placeable = deepcopy(placeables.rows.SpiceSilo_Placeable)
placeables.rows.OrphanBase_Placeable.m_BuildableGroupType.Name = name('NoSuchGroup')
local function rowsIn(t) local n = 0 for _ in pairs(t.rows) do n = n + 1 end return n end
local function unlockHas(row)
    local there = false
    unlocks.rows.BasicContainer_Patent.m_Buildables:ForEach(function(e) if e:get().Name:ToString() == row then there = true end end)
    return there
end
local halfBefore = { rowsIn(placeables), rowsIn(groups), rowsIn(extraTable), #sections.rows.Storage.m_Buildables }
local function nothingWritten()
    return rowsIn(placeables) == halfBefore[1] and rowsIn(groups) == halfBefore[2] and rowsIn(extraTable) == halfBefore[3]
        and #sections.rows.Storage.m_Buildables == halfBefore[4] and not unlockHas('WC_Half')
end
local function half(base, tables)
    return { mod = 'Half', dir = mods .. '/Extra', piece = { row = 'WC_Half', base = base, name = 'Half', section = 'Storage',
        unlock = 'BasicContainer_Patent', cost = { IronBar = 5 }, tables = tables } }
end
local okHalf, whyHalf = pcall(T2.apply, tbls2, half('SpiceSilo_Placeable', { { path = EXTRA_TABLE, from = 'NoSuchSource' } }), 'WiseCore')
check(not okHalf and whyHalf == 'DT_Extra: no row NoSuchSource to copy', 'a copy source missing from another table refuses the piece, naming the table: ' .. tostring(whyHalf))
check(nothingWritten(), 'and nothing was written: no placeables row, group, section entry, unlock or row in the other table')
okHalf, whyHalf = pcall(T2.apply, tbls2, half('OrphanBase_Placeable'), 'WiseCore')
check(not okHalf and whyHalf == 'CDT_BuildableGroupData: no row NoSuchGroup to copy', 'a base without its build group refuses the piece: ' .. tostring(whyHalf))
check(nothingWritten(), 'and nothing was written either')
placeables.rows.OrphanBase_Placeable = nil

extraTable.rows.WC_Extra = nil
check(not T2.present(tbls2, { 'WC_Extra' }), 'present: a row gone from the other table counts as missing')
-- the check in steps (a few rows a tick, so that no tick waits for all of them): a step looks at the rows it is given and
-- no more, and the row lost is reported by the step that reaches it (its placeables row, its group, then the other table's row)
local lost = T2.presence(tbls2, { 'WC_Extra' })
local findsBefore = calls.findRow
local first, _, firstDone = lost.step(2)
check(lost.total == 3 and first and not firstDone and calls.findRow - findsBefore == 2, 'presence: a step of 2 looks at 2 rows, and the pass is not done')
local second, secondWhy, secondDone = lost.step(2)
check(second == false and secondDone and secondWhy == 'WC_Extra is not in one of the other tables', 'presence: the step that reaches the lost row reports it: ' .. tostring(secondWhy))
local asked, realFName = 0, FName
function FName(t) asked = asked + 1 return realFName(t) end
T2.present(tbls2, { 'WC_Extra' })
T2.present(tbls2, { 'WC_Extra' })
FName = realFName
check(asked == 0, 'presence: a name is asked of the game once, not at every pass (asked again: ' .. asked .. ')')
run(5000)
check(extraTable.rows.WC_Extra and extraTable.rows.WC_Extra.m_Rate == 0 and extraTable.rows.WC_Extra.m_Other == 1
    and extraTable.rows.SpiceSilo_Placeable.m_Rate == 5, 'a row lost from the other table is added again')

-- The groups table the game reads is another copy (ours was freed and loaded again from its package: the reporter's
-- game, 2026-12-09, where every piece was refused with "Place a Sub-fief Console first" for want of its group row).
-- WiseCore finds the copy the game has now, adds the groups to it again, and never touches the freed one.
local oldGroups = groups
oldGroups.freed, oldGroups.gone = true, true
for i, x in ipairs(tables) do if x == oldGroups then table.remove(tables, i) break end end
local freshGroups = dataTable(oldGroups.path, oldGroups.RowStruct, deepcopy(oldGroups.vanilla))
libs[oldGroups.path] = freshGroups
check(freshGroups.rows.WC_ATM_Group == nil, 'the new groups table has only the game\'s groups')
local present, why = T2.present({ placeables = placeables, groups = oldGroups, tabs = tabs, sections = sections, unlocks = unlocks }, { 'WC_ATM' })
check(present == false and why:find('WC_ATM_Group is not in the build groups table the game reads', 1, true),
    'present: a group missing from the live groups table counts as missing (the freed stored one is not touched): ' .. tostring(why))
check(T2.present({ placeables = placeables, groups = oldGroups, tabs = tabs, sections = sections, unlocks = unlocks }, {}) == true,
    'present: nothing to check, nothing missing')
check(select(1, T2.present({ placeables = oldGroups, groups = oldGroups }, { 'WC_ATM' })) == false, 'present: a freed placeables table counts as missing, not an error')
run(5000)
-- (the refused Ghost piece's row is never there, so main.lua's why names it first: the lost groups are shown by the state below)
check(logged('a piece row went missing'), 'the lost groups are noticed')
check(freshGroups.rows.WC_ATM_Group and costs(freshGroups.rows.WC_ATM_Group) == 'Tier0:AluminiumBar=20,Tier0:IronBar=10'
    and freshGroups.rows.WC_Early_Group and freshGroups.rows.SpiceSilo, 'the groups are in the table the game reads again, with their cost')
check(rooted[freshGroups.address], 'and the new table is kept alive')
storage = {}
sections.rows.Storage.m_Buildables:ForEach(function(_, e) storage[#storage + 1] = e:get().Name:ToString() end)
check(table.concat(storage, ',') == 'SpiceSilo,StorageContainer,WC_ATM_Group,WC_Early_Group,WC_Extra_Group', 'the section still lists each group once')
local state = DEBUG_CTX.state()
check(state.groups and state.groups.live == freshGroups.address and state.groups.stored == freshGroups.address
    and #state.groups.missing == 1 and state.groups.missing[1] == 'WC_Ghost_Group',
    'the debug state: the live groups table is the one WiseCore edited, only the refused piece\'s group missing')

-- a row edit that failed is tried again once a pass (here: its source row appears), with nothing logged twice. Needs the pieces all in
-- (the refused Ghost piece's base appears, so that WiseCore's check finds nothing missing): then only the retry can add the row.
placeables.rows.NoSuchRow = deepcopy(placeables.rows.SpiceSilo_Placeable)
run(12000)
check(placeables.rows.WC_Ghost ~= nil and T2.present(tbls2, { 'WC_Ghost' }) == true, 'the Ghost piece is in once its base exists: nothing is missing now')
itemsTable.rows.Late_6 = { StaticData = { Name = FText('Late') }, m_Weight = 1 }
run(12000)
check(hulkDefaults.m_bIsDeprecated == true, 'nor while its defaults are still loading')
hulkDefaults.busy = false
run(600)
check(hulkDefaults.m_bIsDeprecated == false and logged('Rows class: BP_Hulk_C edited') and rooted[libs[HULK].address],
    'a class edit: the default is set as soon as it has loaded, and the class is kept alive')
check(not touchedEarly, 'nothing is touched in the pass that loads it: ' .. tostring(touchedEarly))
check(hulkDefaults.m_AudioEvents.m_Start.path == '/Game/A/AD_Start.AD_Start' and hulkDefaults.m_AudioEvents.m_Hit == assets['/Game/A/AD_Hit.AD_Hit'],
    'its references inside a struct: the soft one through the native part, the plain one set')
run(12000)
check(#categories.SubCategories == 4, 'the list entry goes in once, however often the edits are applied')
check(itemsTable.rows.Late_7 and itemsTable.rows.Late_7.m_Weight == 1, 'a failed row edit is tried again: the row is there once its source is')
local failedLines, addedLines = 0, 0
for _, l in ipairs(logs) do
    if l:find('Late_7 NOT edited', 1, true) then failedLines = failedLines + 1 end
    if l:find('Rows row Late_7: CDT_BaseItems added', 1, true) then addedLines = addedLines + 1 end
end
check(failedLines == 1 and addedLines == 1, 'each outcome is logged once, not at every pass (failed ' .. failedLines .. ', added ' .. addedLines .. ')')

-- tags: added with their parents, once each, however often the edit is applied
itemsTable.rows.Plate_6 = { bIsDeprecated = true, StaticData = { Name = FText('[DEPRECATED] Plate'),
    ItemTags = { GameplayTags = array({ { TagName = name('Items.Old') } }), ParentTags = array({ { TagName = name('Items') } }) } } }
local plateEdit = { tables = { ITEMS_PATH }, row = 'Plate_6', values = { bIsDeprecated = false }, text = { ['StaticData.Name'] = 'Plate' },
    tags = { ['StaticData.ItemTags'] = { 'Items.Parts.Hulk' } } }
local function tagText(list) local out = {} list:ForEach(function(_, e) out[#out + 1] = e:get().TagName:ToString() end) return table.concat(out, ',') end
for _ = 1, 2 do check(T2.editRow(tbls2, ITEMS_PATH, plateEdit) == 'edited', 'an existing row edited') end
local plate = itemsTable.rows.Plate_6
check(plate.bIsDeprecated == false and plate.StaticData.Name:ToString() == 'Plate' and tagText(plate.StaticData.ItemTags.GameplayTags) == 'Items.Old,Items.Parts.Hulk'
    and tagText(plate.StaticData.ItemTags.ParentTags) == 'Items,Items.Parts', 'its flag, its text, and its tag with the parents, once each')

-- numbers and plain object references inside a row's structs; one that does not stay is an error
itemsTable.rows.Plate_6.StaticData.Weapon = { m_Range = 2000, m_Other = 7 }
local card = '/Game/Cat/DA_Gem.DA_Gem'
local cardEdit = { tables = { ITEMS_PATH }, row = 'Plate_6', values = { ['StaticData.Weapon.m_Range'] = 5000 }, objects = { ['StaticData.InfoCard'] = card } }
check(T2.editRow(tbls2, ITEMS_PATH, cardEdit) == 'edited' and plate.StaticData.Weapon.m_Range == 5000 and plate.StaticData.Weapon.m_Other == 7
    and plate.StaticData.InfoCard == gem and rooted[gem.address], 'a number in a struct of a struct, and an object reference, its object kept alive')
plate.Stubborn = setmetatable({}, { __newindex = function() end })
for _, case in ipairs({ { values = { ['Stubborn.m_Flag'] = true } }, { objects = { ['Stubborn.Card'] = card } } }) do
    case.row = 'Plate_6'
    local ok, why = pcall(T2.editRow, tbls2, ITEMS_PATH, case)
    check(not ok and why:find('^Stubborn%.[%w_]+ did not take its ') ~= nil, 'a field that does not keep what is written is named: ' .. tostring(why))
end

T2.editObject(HULK, { class = HULK }) -- (the first call loads it)
local softOk, softWhy = pcall(T2.editObject, HULK, { class = HULK, soft = { m_AudioEvents = '/Game/A/AD_Start.AD_Start' } })
check(not softOk and softWhy == 'm_AudioEvents is not a soft reference (StructProperty)', 'a soft reference only goes into a field for one: ' .. tostring(softWhy))

-- ids: added to the list that has the other one, once, however often the edit is applied
local function ids(...) local out = {} for i, v in ipairs({ ... }) do out[i] = { Name = name(v) } end return array(out) end
local function idText(list) local out = {} for i = 1, #list do out[i] = list[i].Name:ToString() end return table.concat(out, ',') end
local rear, front = { m_List = ids('Store_6', 'Boost_6') }, { m_List = ids('Gun_6') }
itemsTable.rows.Hulk = { m_Schematic = { m_Slots = map({ { 1, front }, { 2, rear } }) } }
local function hulkEdit(with) return { tables = { ITEMS_PATH }, row = 'Hulk', ids = { ['m_Schematic.m_Slots'] = { list = 'm_List', add = 'Shield', with = with } } } end
for _ = 1, 2 do T2.editRow(tbls2, ITEMS_PATH, hulkEdit('Boost_6')) end
check(idText(rear.m_List) == 'Store_6,Boost_6,Shield' and idText(front.m_List) == 'Gun_6', 'an id goes into the list with the other one, once, and into no other')
local okId, whyId = pcall(T2.editRow, tbls2, ITEMS_PATH, hulkEdit('Lost_6'))
check(not okId and whyId == 'm_Schematic.m_Slots has no list with Lost_6' and idText(rear.m_List) == 'Store_6,Boost_6,Shield', 'no list with the other id: said, nothing added')
local realName = FName
rear.m_List = ids('Boost_6')
FName = function(t, ...) return realName(t == 'Shield' and 'None' or t, ...) end
for _ = 1, 2 do okId, whyId = pcall(T2.editRow, tbls2, ITEMS_PATH, hulkEdit('Boost_6')) end
FName = realName
check(not okId and whyId:find('did not go in', 1, true) and idText(rear.m_List) == 'Boost_6,None', 'an id that does not go in is said, and trying again adds no more entries')
T2.editRow(tbls2, ITEMS_PATH, hulkEdit('Boost_6'))
check(idText(rear.m_List) == 'Boost_6,Shield', 'and its empty entry is the one used once it does')

-- ids: put in the place of another one, in the entry that has it, however often the edit is applied
local function gives(...) local out = {} for i, v in ipairs({ ... }) do out[i] = { TemplateId = { Name = name(v) }, SeatName = 'Seat' .. i } end return array(out) end
local function givesText(list) local out = {} for i = 1, #list do out[i] = list[i].TemplateId.Name:ToString() .. '@' .. list[i].SeatName end return table.concat(out, ',') end
itemsTable.rows.Hulk.m_StaticData = { AbilityItems = gives('Horn', 'OneShot') }
local function swapEdit(old) return { tables = { ITEMS_PATH }, row = 'Hulk', ids = { ['m_StaticData.AbilityItems'] = { id = 'TemplateId', add = 'Held', instead = old } } } end
local function hulkGives() return givesText(itemsTable.rows.Hulk.m_StaticData.AbilityItems) end
FName = function(t, ...) return realName(t == 'Held' and 'None' or t, ...) end
okId, whyId = pcall(T2.editRow, tbls2, ITEMS_PATH, swapEdit('OneShot'))
FName = realName
check(not okId and whyId == 'm_StaticData.AbilityItems: the id Held did not go in', 'an id that does not go in the other\'s place is said: ' .. tostring(whyId))
itemsTable.rows.Hulk.m_StaticData.AbilityItems = gives('Horn', 'OneShot')
for _ = 1, 2 do T2.editRow(tbls2, ITEMS_PATH, swapEdit('OneShot')) end
check(hulkGives() == 'Horn@Seat1,Held@Seat2', 'an id takes the other one\'s place, the rest of the entry and the other entries stay: ' .. hulkGives())
itemsTable.rows.Hulk.m_StaticData.AbilityItems = gives('Horn')
okId, whyId = pcall(T2.editRow, tbls2, ITEMS_PATH, swapEdit('OneShot'))
check(not okId and whyId == 'm_StaticData.AbilityItems has no OneShot' and hulkGives() == 'Horn@Seat1', 'no entry with the other id: said, nothing changed')

-- the numbered row is also looked for by its name and number in the presence check: a row lost from the items table is noticed
local rowEdit = dofile(mods .. '/Rows/WiseCore/rows.lua')[1]
check(T2.editRow(tbls2, ITEMS_PATH, rowEdit) == 'there' and T2.present(tbls2, {}), 'present: a row edit\'s row is there')
itemsTable.rows.Drive_7 = nil
local presentNow, whyNot = T2.present(tbls2, {})
check(presentNow == false and whyNot == 'Drive_7 is not in one of the other tables', 'present: a lost numbered row is missing: ' .. tostring(whyNot))
run(6000)
check(itemsTable.rows.Drive_7 and itemsTable.rows.Drive_7.StaticData.Name:ToString() == 'Dropship Drive', 'and WiseCore puts it back')

print = realPrint
os.execute('rm -rf "' .. tmp .. '"')
print(string.format('main_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
