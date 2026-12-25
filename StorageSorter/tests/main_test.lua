-- Offline test of main.lua's start: when the game's item functions are checked, and what the sorter does before the check has passed.
-- A reporter's log (2026-12-22) had the check fail while the mods loaded, before the game had made those functions' library objects, and
-- pass at the next start of the same game file; it was made once, so the sorter and the Storage Terminal were off until the game closed.
-- The real main.lua and game.lua run here against a fake UE4SS whose library objects appear when the test says so (W.made).
--   lua5.4 StorageSorter/tests/main_test.lua      (from the repo root)
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; io.write('FAIL ' .. name .. '\n') end
end

-- ---- a scratch copy of the mod (it writes files in its folder), and WiseCore's shared files with a stand-in for the native helper ------
local dir = os.tmpname()
os.remove(dir)
assert(os.execute(string.format('mkdir -p "%s/StorageSorter" "%s/shared" && cp -r StorageSorter/Scripts StorageSorter/mod.json StorageSorter/mod.ini "%s/StorageSorter/" && cp shared/*.lua "%s/shared/"',
    dir, dir, dir, dir)))
local f = assert(io.open(dir .. '/shared/native.lua', 'w'))
f:write([[return { VERSION = 1, available = function() return true end, read = function() return nil end,
    params = function(fn) return fn.params end, size = function(o) return o.size end, kind = function(p) return p.kindName, p.struct end }]])
f:close()
NativeSharedFolder = function() return dir .. '/shared' end

-- ---- a fake game ----------------------------------------------------------------------------------------------------------------------
local W = { made = false, rows = {}, objects = {}, actors = {}, logs = {}, hooks = {}, loops = {}, keys = 0, lookups = 0 }
local address = 0x10000
local function text(s) return { ToString = function() return s end } end
local function object(name, t)
    t = t or {}
    address = address + 0x100
    local at = address
    t.IsValid = function() return true end
    t.GetAddress = function() return at end
    t.GetFName = function() return text(name) end
    t.GetFullName = function() return 'Object ' .. name end
    t.ForEachProperty = function(self, fn) for _, p in ipairs(self.props or {}) do fn(p) end end
    return t
end
local function property(name, offset, struct)
    return { GetFName = function() return text(name) end, GetOffset_Internal = function() return offset end, kindName = 'StructProperty', struct = struct }
end
local D = '/Script/DuneSandbox.'
W.objects[D .. 'ItemInventory'] = object('ItemInventory', { props = { property('m_VolumeTracker', 400), property('EntityId', 300) } })
local wrapper = object('Wrapper', { props = { property('Data', 0, object('GameItemStaticData', { size = 504 })) } })
W.objects[D .. 'GameItemStaticDataComponent_BlueprintAcessLibrary:FglGetGameItemStaticDataComponent'] = object('Static', {
    props = { property('OutGameItemStaticDataComponent', 16, wrapper) },
    params = { OutGameItemStaticDataComponent = { offset = 16, size = 512 }, ReturnValue = { offset = 528, size = 1 } } })
W.objects[D .. 'ItemStackAndDurabilityComponent_BlueprintAcessLibrary:FglGetItemStackAndDurabilityComponent'] = object('Stack', {
    params = { OutItemStackAndDurabilityComponent = { offset = 16, size = 80 }, ReturnValue = { offset = 96, size = 1 } } })
for _, name in ipairs({ 'PlayShigawireReelInteraction', 'StoragePlaceableQuickDepositInteraction', 'EnterTurretSeatInteraction' }) do
    W.objects[D .. name] = object(name)
end
local MANAGE = '/Game/Dune/Characters/Player/Interactions/Objects/BP_OpenPlaceableGUISecondaryInteraction.BP_OpenPlaceableGUISecondaryInteraction_C'
W.objects[MANAGE] = object('Manage')
-- the library objects: the last things the game makes of its own classes
local late = { [D .. 'Default__GameItemStaticDataComponent_BlueprintAcessLibrary'] = object('StaticLibrary'),
    [D .. 'Default__ItemStackAndDurabilityComponent_BlueprintAcessLibrary'] = object('StackLibrary') }

FText, FName, NAME_None = text, text, text('None')
function StaticFindObject(path)
    if late[path] then
        W.lookups = W.lookups + 1
        return W.made and late[path] or nil
    end
    return W.objects[path]
end
function FindAllOf(class) return class == 'BP_SpiceSiloContainer_C' and W.actors or nil end
function FindFirstOf() return nil end
function LoadAsset() return nil end
function RegisterHook(path, pre, post)
    W.hooks[path] = W.hooks[path] or {}
    table.insert(W.hooks[path], { pre = pre, post = post or function() end })
    return 1, 2
end
function RegisterKeyBind() W.keys = W.keys + 1 end
Key = setmetatable({}, { __index = function(_, k) return k end })
function LoopInGameThreadWithDelay(_, fn) W.loops[#W.loops + 1] = fn return #W.loops end
function ExecuteInGameThread(fn) fn() end
function RegisterLoadMapPreHook(fn) W.loadPre = fn end
function RegisterLoadMapPostHook(fn) W.loadPost = fn end
local shared = {}
ModRef = { GetSharedVariable = function(_, k) return shared[k] end, SetSharedVariable = function(_, k, v) shared[k] = v end }
local realPrint = print
print = function(s) W.logs[#W.logs + 1] = s end

-- main.lua's own modules, watched: what the report and the crafting window ask for
local modules, asked = {}, {}
local realDofile = dofile
dofile = function(path)
    local m = realDofile(path)
    local name = path:match('([^/]+)%.lua$')
    modules[name] = m
    if name == 'plan' then W.plan = W.plan or m end -- main.lua's own: the first one loaded (deposit.lua loads another)
    return m
end

local function logged(what)
    local n = 0
    for _, l in ipairs(W.logs) do if l:find(what, 1, true) then n = n + 1 end end
    return n
end
local function loadMap() W.loadPre() W.loadPost() end
local function second() for i = 1, #W.loops do W.loops[i]() end end

-- a sorter standing in a base, with its prompt
local list = setmetatable({}, { __index = { GetArrayNum = function(t) return #t end, Empty = function(t) for i = #t, 1, -1 do t[i] = nil end end } })
local prompts = object('Interactions', { m_InteractionList = list, m_MaxNumInteractionsWithoutWheel = 1, m_InteractableDisplayName = text('') })
local sorter = object('Sorter', { m_BuildingType = { Name = text('WC_StorageSorter') }, m_TotemOwnerEntityId = { m_Id = 7 }, EntityId = { m_Id = 8 },
    m_InteractionsComponent = prompts, GetClass = function() return object('BP_SpiceSiloContainer_C') end,
    K2_GetActorLocation = function() return { X = 1, Y = 2, Z = 3 } end })
local function title() return prompts.m_InteractableDisplayName:ToString() end

local function start()
    W.plan = nil
    dofile(dir .. '/StorageSorter/Scripts/main.lua')
    local game, supply = modules.game, modules.supply
    game.hookPanel = function() return true end -- a fabricator's crafting window is open
    game.storages = function() asked.storages = (asked.storages or 0) + 1 return {}, 0 end
    game.showMessage = function(text) asked.message = text return true end
    modules.window.open = function(o) if W.refused then return nil, W.refused end asked.window = o return true end -- (tools/window_test.lua tests it)
    W.plan.report = function() return W.rows end
    for _, name in ipairs({ 'order', 'craftBefore', 'craftNow', 'recipeSelected' }) do
        supply[name] = function() asked[name] = (asked[name] or 0) + 1 end
    end
end

-- what the player does at the sorter and at a fabricator: the storage report (hold E), a recipe selected, Craft pressed
local function play()
    asked = {}
    local player = modules.game.player
    modules.game.player = function() return object('Controller'), object('Pawn') end
    local line = object('Report', { GetClass = function() return W.objects[D .. 'EnterTurretSeatInteraction'] end, GetTargetActor = function() return sorter end })
    local function fire(path, ...)
        for _, h in ipairs(W.hooks[D .. path]) do h.pre(...) h.post(...) end
    end
    fire('Interaction:OnCompleteInteraction', { get = function() return line end })
    local recipe = { get = function() return { RecipeId = { Name = text('Recipe') }, QualityLevel = 1 } end }
    fire('CraftingPanel:OnRecipeSelected', { get = function() return object('Panel') end }, recipe)
    fire('CraftingPanel:OnCraftButtonUsed', { get = function() return object('Panel') end })
    modules.game.player = player
end

-- ---- the game starts, and has not made the libraries yet (the reporter's first start) ------------------------------------------------------
start()
check('the game is not checked while it starts', W.lookups == 0 and logged('ready (') == 0 and logged('NOT SORTING') == 0)
check('the log says the mod is there', logged('[StorageSorter] started (') == 1)
check('the hooks, the key and the loops are registered at the start',
    W.hooks[D .. 'DunePlayerCharacter:ClientOnPartialVehicleRefuelFinished'] and W.hooks[D .. 'InfoCardWidget:UpdateActionWidgets'] and W.keys >= 1 and #W.loops >= 9)
local hooks, loops, keys = 0, #W.loops, W.keys
for _, h in pairs(W.hooks) do hooks = hooks + #h end
second()
check('the loops wait without an error', logged('error') == 0 and logged('failed') == 0)

-- ---- a map loads and the libraries are still missing: really another game version --------------------------------------------------------------
W.actors = { sorter }
loadMap()
check('the check that fails at a map load says so', logged('NOT SORTING: an item accessor has changed') == 1)
second()
check('the sorter\'s title says so too', title():find('Not sorting: an item accessor has changed', 1, true) ~= nil)
play()
check('the storage report and the crafting window are left alone', next(asked) == nil and logged('error') == 0)

-- ---- the next map load: the libraries are there ---------------------------------------------------------------------------------------------------
W.made = true
second()
check('nothing is checked again between two map loads', title():find('Not sorting', 1, true) ~= nil)
loadMap()
check('the check passes at the map load', logged('ready (') == 2 and logged('NOT SORTING') == 1)
second()
check('the sorter sorts: its title', title():find('Sorting this base', 1, true) ~= nil)
check('the loops run without an error', logged('error') == 0 and logged('failed') == 0)
play()
check('a base with no storages: said on screen, no window', asked.storages == 1 and asked.message == 'Storage report: no storages in this base' and not asked.window)
check('the crafting window is served', asked.recipeSelected == 1 and asked.craftBefore == 1 and asked.craftNow == 1 and asked.order == 1)

W.rows = { { 'Iron', '1875/4000 (47%)' }, { 'Uncategorized', '0/32000 (0%)' } }
play()
check('the storage report opens in a window, every row in it', asked.window and asked.window.title == 'Storage report' and asked.window.hint ~= ''
    and #asked.window.groups == 1 and asked.window.groups[1].rows == W.rows and not asked.message)
asked.window.onFail('no box')
check('a window that fails: said on screen', asked.message == 'Storage report: no box')
W.refused = 'another window is open'
play()
check('a window that does not open: said on screen', asked.message == 'Storage report: another window is open' and not asked.window)
W.refused, W.rows = nil, {}

-- ---- E on the sorter: the window of the looks ---------------------------------------------------------------------------------------------------
do
    local written, open = nil, io.open
    io.open = function(path, mode) -- looks.txt stays in the test
        if not path:find('looks.txt', 1, true) then return open(path, mode) end
        return mode == 'w' and { write = function(_, s) written = s end, close = function() end } or nil
    end
    local function pressE()
        asked = {}
        local line = object('Look', { GetClass = function() return W.objects[D .. 'PlayShigawireReelInteraction'] end, GetTargetActor = function() return sorter end })
        for _, h in ipairs(W.hooks[D .. 'Interaction:OnCompleteInteraction']) do h.pre({ get = function() return line end }) h.post({ get = function() return line end }) end
    end
    pressE()
    local w, all = asked.window, 0
    for _, g in ipairs(w.groups) do all = all + #g.items assert(g.columns and g.icon and g.fullColor and g.items[1].file:find('/Icons/Looks/', 1, true)) end
    check('E opens the looks, all of them, and says which it shows', w.title == 'Storage Sorter' and all == 130 and w.hint == 'It shows Container. Choose another look.')
    check('the title counts them', title():find('Look 1/130: Container', 1, true) ~= nil)
    local spawned, spawn, remove, exists = {}, modules.game.spawnLook, modules.game.removeLook, modules.game.exists
    modules.game.spawnLook = function(_, path) spawned[#spawned + 1] = path return '/Actor' .. #spawned end
    modules.game.removeLook = function(path) spawned.gone = path end
    modules.game.exists = function() return true end
    local pick = w.groups[2].items[2].id
    w.onPick(pick)
    check('a click shows that look at once and keeps it', spawned[1] == pick and written:find('1,2,3 = ' .. pick, 1, true) ~= nil)
    pressE()
    check('the window names it the next time', asked.window.hint == 'It shows Arena Watcher 01. Choose another look.')
    asked.window.onPick('')
    check('the container again: the character goes, nothing is kept', spawned.gone == '/Actor1' and #spawned == 1 and not written:find('1,2,3', 1, true))
    W.refused = 'another window is open'
    pressE()
    check('a window that does not open: said on screen', asked.message == 'Looks: another window is open')
    W.refused = nil
    modules.game.spawnLook, modules.game.removeLook, modules.game.exists, io.open = spawn, remove, exists, open
    asked = {}
end

-- ---- travelling after that ------------------------------------------------------------------------------------------------------------------------
local before = W.lookups
loadMap()
local now = 0
for _, h in pairs(W.hooks) do now = now + #h end
check('once passed, the check is not made again', W.lookups == before and logged('ready (') == 2)
check('nothing is registered twice', now == hooks and #W.loops == loops and W.keys == keys)

-- ---- a normal start: the first map load passes -----------------------------------------------------------------------------------------------------
W.logs, W.hooks, W.loops = {}, {}, {}
start()
loadMap()
second()
check('a normal start: one ready line, no complaint, sorting', logged('ready (') == 1 and logged('NOT SORTING') == 0 and title():find('Sorting this base', 1, true) ~= nil)

-- ---- the vehicle service loads each parked vehicle's gun: its own ammunition, up to the setting that counts it -----------------------------------------
-- Every vehicle comes back from a trip into a base with a crane and a storage of each ammunition. Returns what was put into each: "count template".
local VEHICLES = { -- the gun's part and what is in it (nil: the vehicle has no gun)
    flamer = { class = 'BP_Tank_CHOAM_C', gun = 'TankFire_6' },
    dart = { class = 'BP_Tank_CHOAM_C', gun = 'TankDart_6', holds = 'HeavyAmmo', count = 340 },
    unique = { class = 'BP_Tank_CHOAM_C', gun = 'TankDart_Unique_DmgIncrease_06', holds = 'HeavyAmmo', count = 5000 },
    buggy = { class = 'BP_Buggy_CHOAM_C', gun = 'BuggyLauncher_6', holds = 'RocketAmmo', count = 100 },
    scout = { class = 'BP_LightOrnithopter_Choam_C', gun = 'OrnithopterLightLauncher_6' },
    assault = { class = 'BP_MediumOrnithopter_CHOAM_C', gun = 'OrnithopterMediumLauncher_Unique_LargeExplosion_06' },
    unread = { class = 'BP_Tank_CHOAM_C', gun = false },
    bike = { class = 'BP_Sandbike_CHOAM_C' },
}
local function service(rockets, gel, darts)
    W.logs, W.hooks, W.loops = {}, {}, {}
    local ini = assert(io.open('StorageSorter/mod.ini')):read('a')
    for name, value in pairs({ Enabled = 'false', UnloadVehicles = 'false', RefillGenerators = 'false', RefillCoolers = 'false', RefillDeathstills = 'false',
        RecycleScrap = 'false', ChestLists = 'false', RocketsPerVehicle = rockets, GelPerTank = gel, DartsPerTank = darts }) do
        local n
        ini, n = ini:gsub('\n' .. name .. '=[^\n]*', '\n' .. name .. '=' .. value)
        assert(n == 1, name)
    end
    local file = assert(io.open(dir .. '/StorageSorter/mod.ini', 'w'))
    file:write(ini)
    file:close()
    start()
    loadMap()
    local game, seated, loaded, guns = modules.game, true, {}, {}
    local chest = { items = {} }
    for i, template in ipairs({ 'Ammo', 'InfantryRocketAmmo', 'RocketAmmo', 'Napalm', 'HeavyAmmo' }) do
        chest.items[i] = { slot = i, id = i, template = template, count = 9000 }
    end
    for key, v in pairs(VEHICLES) do
        guns[key] = v.gun ~= nil and { gun = v.gun or nil, inv = { key = key, items = { v.holds and { slot = 0, id = 100, template = v.holds, count = v.count } } } } or nil
    end
    game.player = function() return object('Controller'), object('Pawn') end
    game.onFoot = function() return false end -- no refuel here
    game.sorters = function() return { { actor = sorter, totem = 7 } } end
    game.cranes = function() return { { actor = sorter, totem = 7 } } end
    game.fitCrane = function() end
    game.baseArea = function() return { { x = 0, y = 0, z = 0, yaw = 0, ex = 9000, ey = 9000, ez = 9000 } } end
    game.seatedFuel = function() end
    game.vehicleModules = function() return {} end
    game.context = function() return {} end
    game.leftovers = function() end
    game.storages = function() return { { id = 'chest', kind = 'storage', name = '', slots = 9, volume = 0, inv = chest } }, 0 end
    game.catalogEntry = function() end
    game.items = function(_, inv) return inv.items end
    game.vehicleAmmo = function(path) return guns[path] end
    game.moveStack = function(_, id, template, count, to, from)
        local stack = chest.items[id]
        assert(from == chest and stack.template == template and stack.count > count)
        stack.count = stack.count - count
        to.items[#to.items + 1] = { slot = 0, id = 200, template = template, count = count }
        loaded[to.key] = (loaded[to.key] and loaded[to.key] .. ' + ' or '') .. count .. ' ' .. template
        return true, 'split and moved'
    end
    game.vehicles = function()
        local list = {}
        for key, v in pairs(VEHICLES) do list[#list + 1] = { key = key, path = key, class = v.class, x = 1, y = 1, z = 1, seated = seated, attached = false } end
        return list
    end
    second()
    seated = false
    for _ = 1, 6 do second() end
    return loaded
end
local function same(got, want)
    for key in pairs(VEHICLES) do if got[key] ~= want[key] then return false end end
    return true
end
check('every gun gets its own ammunition, up to its own setting', same(service(500, 1000, 800), { flamer = '1000 Napalm', dart = '460 HeavyAmmo',
    buggy = '400 RocketAmmo', scout = '500 RocketAmmo', assault = '500 RocketAmmo' }))
check('the log names what was loaded', logged('Regis Tank: 1000 Incendiary Gel loaded') == 1 and logged('Regis Tank: 460 Heavy Darts loaded') == 1
    and logged('Buggy: 400 rockets loaded') == 1)
check('a gun that cannot be read is left alone, and the log says so', logged('Regis Tank: its gun could not be read (tried again in a minute)') == 1)
check('the ready line has the three settings', logged("vehicle service on (rockets up to 500, a tank's gel up to 1000, its darts up to 800)") == 1)
check('0 gel: the flamethrower is left alone, the other guns are not', same(service(500, 0, 1000), { dart = '660 HeavyAmmo',
    buggy = '400 RocketAmmo', scout = '500 RocketAmmo', assault = '500 RocketAmmo' }))
check('0 darts: the dart guns are left alone, the other guns are not', same(service(500, 1000, 0), { flamer = '1000 Napalm',
    buggy = '400 RocketAmmo', scout = '500 RocketAmmo', assault = '500 RocketAmmo' }))
check('0 rockets: only the tanks', same(service(0, 1000, 1000), { flamer = '1000 Napalm', dart = '660 HeavyAmmo' }))
check('the service runs without an error', logged('error') == 0 and logged('failed') == 0)

-- ---- a UE4SS without the map load hooks: checked at the start, as before -------------------------------------------------------------------------------
W.logs, W.hooks, W.loops = {}, {}, {}
RegisterLoadMapPreHook, RegisterLoadMapPostHook = nil, nil
start()
check('no map load hooks: checked at the start', logged('no map load hooks') == 1 and logged('ready (') == 1 and logged('NOT SORTING') == 0)

os.execute('rm -rf "' .. dir .. '"')
print = realPrint
print(string.format('main_test: %d passed, %d failed', passed, failed))
if failed > 0 then os.exit(1) end
