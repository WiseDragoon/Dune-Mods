-- Offline test of the DEBUG build's debug/debug.lua (WiseCore/debug, added by build.sh debug) against a fake UE4SS and a fake game (a player, two consoles, a preview, the game's
-- placement verdict, a game log). It checks that the diagnostic logs what it should (the verdict, the connected console
-- against the game's own claim test, the mismatch flag, the F8 marker, the game log lines), that its hooks only store
-- values, that it survives a game that throws, and that it never writes to the game. Run from the repository root:
-- lua5.4 WiseCore/tests/debug_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

-- ---- files: diag.log and the game log go to temporary places ------------------------------------------------------
local realOpen = io.open
local tmp = os.tmpname()
os.remove(tmp)
os.execute('mkdir -p ' .. tmp .. '/Logs')
local function readFile(path) local f = realOpen(path, 'rb') local s = f:read('a') f:close() return s end
local function writeFile(path, s, mode) local f = realOpen(path, mode or 'wb') f:write(s) f:close() end
writeFile(tmp .. '/Logs/DuneSandbox.log', 'LogInit: starting\nLogDunePlaceableTotem: Log: BP_Totem_C_1 water circuit had 5 ml\nLogShader: nothing\n')

-- ---- fake clock, logs, loops, hooks, keys ------------------------------------------------------------------------
local now = 0
os.clock = function() return now end
local prints = {}
print = function(s) prints[#prints + 1] = s end
local function printed(pattern) for _, l in ipairs(prints) do if l:find(pattern) then return true end end return false end
local loop
function LoopInGameThreadWithDelay(ms, fn) loop = { ms = ms, fn = fn } end
local hooks, widgetLoaded = {}, false
local hookCalls = {}
function RegisterHook(path, fn)
    hookCalls[#hookCalls + 1] = path
    if path:find('W_CanBuildIndicator', 1, true) and not widgetLoaded then error('function not found') end
    hooks[path] = fn
end
local keys = {}
Key = { F8 = 'F8' }
function RegisterKeyBind(k, fn) keys[k] = fn end
local shared = {}
ModRef = { GetSharedVariable = function(_, k) return shared[k] end }

-- ---- the fake game -----------------------------------------------------------------------------------------------
local function fname(s) return { ToString = function() return s end } end
local function obj(class, addr, extra)
    local o = { IsValid = function() return true end, GetFName = function() return fname(class) end,
        GetClass = function() return { GetFName = function() return fname(class) end } end, GetAddress = function() return addr end }
    for k, v in pairs(extra or {}) do o[k] = v end
    return o
end
local world = { previewRow = nil, claim = function() return nil end, throwOnPawnLocation = false }
local console1 = obj('BP_Totem_C', 0x1000, { K2_GetActorLocation = function() return { X = 0, Y = 0, Z = 0 } end,
    EntityId = { m_Id = 11 },
    m_LandclaimSegmentsInfo = { m_LandclaimSegmentsData = { { m_GridLocation = { X = 0, Y = 0 } }, { m_GridLocation = { X = 1, Y = 0 } } } } })
local console2 = obj('BP_TotemSmall_C', 0x2000, { K2_GetActorLocation = function() return { X = 90000, Y = 0, Z = 0 } end,
    EntityId = { m_Id = 12 }, m_LandclaimSegmentsInfo = { m_LandclaimSegmentsData = {} } })
local pawnAt = { X = 100, Y = 0, Z = 90 }
local previewAt = { X = 300, Y = 0, Z = 0 }
local brushObj
local function makeBrush()
    return obj('PlaceableBrush', 0x3000, {
        K2_GetActorLocation = function() return previewAt end,
        K2_GetActorRotation = function() return { Pitch = 0, Yaw = 10, Roll = 0 } end,
        IsA = function() return true end,
        m_PlaceableBlueprint = obj('BP_SpiceSiloContainer_C', 0x3100, { m_BuildingType = { Name = fname(world.previewRow) } }),
    })
end
local connected = nil -- the console the component says it is connected to
local comp = obj('BuildingPlayerCharacterComponent', 0x4000, {})
setmetatable(comp, { __index = function(_, k)
    if k == 'm_ConnectedTotem' then return connected end
    if k == 'm_BrushHandler' then
        return obj('BuildHandler', 0x4100, { m_FreeTranslate = { X = 0, Y = 0, Z = 0 }, m_FreeRotation = { Yaw = 10 },
            m_BuildableBrush = world.previewRow and brushObj or nil })
    end
    if k == 'm_AvailableResourcesHandler' then
        return obj('Resources', 0x4200, { m_SubscribedResourcesTotem = connected, m_SubscribedResourcesReferencePlaceable = connected })
    end
end })
local pawn = obj('BP_PlayerCharacter_C', 0x5000, { m_DuneBuildSystemComponent = comp })
pawn.K2_GetActorLocation = function()
    if world.throwOnPawnLocation then error('boom') end
    return pawnAt
end
local pc = obj('DunePlayerController', 0x6000, { Pawn = pawn,
    PlayerCameraManager = obj('Cam', 0x6100, { GetCameraLocation = function() return { X = 0, Y = 0, Z = 170 } end,
        GetCameraRotation = function() return { Pitch = -30, Yaw = 0, Roll = 0 } end }) })

local rows = {
    SpiceSilo_Placeable = { m_bRequiresTotem = true, m_bMustBeAttachedToSocket = false, m_bForceAutoAlign = false,
        m_AllowRotationByPlayer = true, m_BuildableFaction = { Name = fname('Placeables') },
        m_BuildableGroupType = { Name = fname('SpiceSilo') }, m_BuildableTier = { Name = fname('Tier0') },
        m_CanBePlacedFunctions = { GetArrayNum = function() return 1 end, obj('PlaceableCanBePlaced', 1) } },
}
rows.WC_StorageSorter = {}
for k, v in pairs(rows.SpiceSilo_Placeable) do rows.WC_StorageSorter[k] = v end
rows.WC_StorageSorter.m_BuildableFaction = { Name = fname('WiseCore') }
local subsystem = obj('BuildingSubsystem', 0x7000, { m_PlaceableDataTable = obj('DataTable', 0x7100, { FindRow = function(_, n) return rows[n] end }) })

local savedDir = tmp .. '/'
local traced = 0
local statics = {
    ['/Script/DuneSandbox.Default__TotemUtils'] = obj('TotemUtils', 1, { GetLocationLandclaimTotemImmediate = function(_, _, loc) return world.claim(loc) end }),
    ['/Script/DuneSandbox.Default__BaseManagementPermissionUtils'] = obj('Perm', 2, { IsActorAllowedToAccessLandclaimImmediate = function() return true end }),
    ['/Script/Engine.Default__KismetSystemLibrary'] = obj('Kismet', 3, {
        GetProjectSavedDirectory = function() return savedDir end,
        LineTraceSingle = function(_, _, _, _, _, _, _, _, hit)
            traced = traced + 1
            hit.ImpactPoint, hit.ImpactNormal = { X = 300, Y = 0, Z = 0 }, { X = 0, Y = 0, Z = 1 }
            hit.HitObjectHandle = { Actor = { Get = function() return obj('BP_DuneBuildingBase_C', 9) end } }
            hit.Component = { Get = function() return obj('DuneInstancedBuildingComponent', 10) end }
            return true
        end }),
    ['/Script/DuneSandbox.PlaceableBrush'] = obj('PlaceableBrush', 4),
    ['/Script/DuneSandbox.EBuildingSystemActionResult'] = obj('Enum', 5, { ForEachName = function(_, fn) fn(fname('EBuildingSystemActionResult::Fail_NoTotem'), 113) end }),
    ['/Script/DuneSandbox.Default__BuildingSettings'] = obj('Settings', 6, { m_MaxNumLandclaimSegments = 6 }),
    ['/Script/Engine.Default__KismetInternationalizationLibrary'] = obj('Intl', 7, { GetCurrentLanguage = function() return 'de' end }),
}
function StaticFindObject(path) return statics[path] end
function FindFirstOf(cls) if cls == 'DunePlayerController' then return pc end end
function FindAllOf(cls)
    if cls == 'BuildingSubsystem' then return { subsystem } end
    if cls == 'DunePlaceableTotem' then return { console1, console2 } end
end

local wiseCoreState = {
    found = { { mod = 'StorageSorter', piece = { row = 'WC_StorageSorter', base = 'SpiceSilo_Placeable' } },
        { mod = 'Elevator', piece = { row = 'WC_Elevator_CallConsole', base = 'SpiceSilo_Placeable' } } },
    applied = { WC_StorageSorter = { class = 'BP_SpiceSiloContainer_C' } }, rows = { 'WC_StorageSorter', 'WC_Elevator_CallConsole' },
    present = false, tablesFound = true, groups = { live = 0x7001, stored = 0x7001, missing = {} } }
dofile('WiseCore/debug/debug.lua')({ root = tmp, version = '1.0.1', state = function() return wiseCoreState end })
check(loop and loop.ms == 250, 'one loop, every 250 ms')
check(keys.F8 ~= nil, 'F8 is bound')
local function tick(dt) now = now + (dt or 0.25) loop.fn() end
local function log() return readFile(tmp .. '/debug.log') end

-- 1. the first tick: a world dump (consoles, rows, language, game log), nothing out, no preview
tick()
local l = log()
check(printed('DEBUG build of WiseCore 1.0.1 ready: read%-only diagnostics'), 'announces itself in UE4SS.log')
check(l:find('WORLD DUMP', 1, true) and l:find('WiseCore DEBUG build 1.0.1', 1, true), 'the first tick dumps the world')
check(l:find('WiseCore: 2 piece(s) found, 1 applied to the tables, build tables found: true, every piece row present: false', 1, true), 'WiseCore\'s own state is dumped')
check(l:find('build groups: the game reads table 0x7001, WiseCore edited 0x7001 (the same table), 0 group(s) missing', 1, true)
    and printed('build groups: the game reads table 0x7001'), 'the build groups are in the dump and in UE4SS.log')
check(l:find('WC_StorageSorter (mod StorageSorter): from SpiceSilo_Placeable, applied=true, class BP_SpiceSiloContainer_C', 1, true)
    and l:find('WC_Elevator_CallConsole (mod Elevator): from SpiceSilo_Placeable, applied=false', 1, true), 'each piece: applied or not')
check(l:find('WC_StorageSorter against its base SpiceSilo_Placeable: m_BuildableFaction: Placeables -> WiseCore', 1, true), 'a WiseCore row is compared with its base row')
check(l:find('WC_Elevator_CallConsole: no row', 1, true), 'a piece whose row is not in the table is said so')
check(l:find('console T1: BP_Totem_C 0x1000 at 0,0,0, 2 plot%(s%) %(0,0%) %(1,0%)'), 'the first console is described with its plots')
check(l:find('console T2: BP_TotemSmall_C', 1, true), 'the second console too')
check(l:find('row SpiceSilo_Placeable: requiresTotem=true', 1, true) and l:find('checks=[PlaceableCanBePlaced]', 1, true), 'a vanilla row is described, flag and checks')
check(l:find('row WC_StorageSorter: requiresTotem=true', 1, true) and l:find('faction=WiseCore', 1, true), 'a WiseCore row is described')
check(l:find('row NBS_AutoMiner: no such row', 1, true), 'a missing row is said to be missing')
check(l:find('game language: de', 1, true), 'the game language is logged')
check(l:find('GAMELOG world: LogDunePlaceableTotem', 1, true) and not l:find('LogShader', 1, true), 'the game log: totem lines copied, the rest left')
check(l:find('NO PREVIEW: connected console none, claim test at the player none', 1, true), 'no preview: the state is logged')

-- 2. a preview of a WiseCore piece outside every claim: the game refuses it
world.previewRow = 'WC_StorageSorter'
brushObj = makeBrush()
local before = #hookCalls
tick()
check(#hookCalls > before and not hooks['/Game/Dune/Systems/Building/Widgets/W_CanBuildIndicator.W_CanBuildIndicator_C:ShowCanPlaceIndicator'],
    'the indicator hook is tried while its Blueprint is not loaded, and retried later')
widgetLoaded = true
tick(6)
local show = hooks['/Game/Dune/Systems/Building/Widgets/W_CanBuildIndicator.W_CanBuildIndicator_C:ShowCanPlaceIndicator']
local reason = hooks['/Game/Dune/Systems/Building/Widgets/W_CanBuildIndicator.W_CanBuildIndicator_C:SetBlockedReason']
check(show and reason, 'the indicator hooks are registered once the Blueprint is loaded')
check(printed('hooked the build indicator'), 'and it says so')
show(nil, { get = function() return false end })
reason(nil, { get = function() return fname('Platziere zun\195\164chst eine Sublehen-Konsole') end })
check(type(hooks['/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnPlaceableSpawned']) == 'function', 'the built-event hook is registered')
tick()
l = log()
check(l:find('FIRST PREVIEW of WC_StorageSorter (placeable): WC_StorageSorter: requiresTotem=true', 1, true), 'the first preview of a row dumps the row')
check(l:find('a WiseCore piece: WC_StorageSorter against its base SpiceSilo_Placeable', 1, true) and l:find('  row now: WC_StorageSorter: requiresTotem=true', 1, true), 'a WiseCore preview shows its row now and its difference from the base')
check(l:find('SNAPSHOT [change] placeable: row=WC_StorageSorter preview=BP_SpiceSiloContainer_C', 1, true), 'a snapshot names the row and the preview')
check(l:find('verdict: can=false', 1, true) and l:find('reason="Platziere zun\195\164chst eine Sublehen-Konsole"', 1, true), 'the verdict and the reason text are logged')
check(l:find('connected console (m_ConnectedTotem): none', 1, true), 'the connected console is logged (none)')
check(l:find('claim test at: pawn=none, preview=none, crosshair=none', 1, true), 'the game claim test finds nothing at the player, preview and crosshair')
check(l:find('crosshair: 300,0,0, surface normal z 1.00, actor BP_DuneBuildingBase_C, part DuneInstancedBuildingComponent', 1, true), 'the crosshair hit is logged')
check(l:find('claim test at the preview, heights (cm): -300=none', 1, true), 'the claim test is repeated at several heights')
check(printed('WC_StorageSorter can=false reason="Platziere'), 'the summary goes to UE4SS.log')
check(not l:find('MISMATCH', 1, true), 'no mismatch when both say none')

-- 3. the same preview but the game's claim test finds a console where the component says none: flagged
world.claim = function() return console1 end
tick()
l = log()
check(l:find('MISMATCH(connected vs claim test at preview)', 1, true), 'a connected console of none against a claim test that finds one is flagged')
check(l:find('claim@preview=T1(ok)', 1, true), 'the console found is named, with the permission')

-- 4. connected and found: the verdict turns true
connected = console1
show(nil, { get = function() return true end })
reason(nil, { get = function() return fname('') end })
tick()
l = log()
check(l:find('connected=T1 ', 1, true) and l:find('can=true', 1, true), 'connected and allowed')

-- 5. a heartbeat while nothing changes, no snapshot flood
local sizeBefore = #log()
tick() tick()
check(#log() == sizeBefore, 'nothing changed: nothing written inside the beat interval')
tick(2.1)
check(log():find('HEARTBEAT WC_StorageSorter can=true', 1, true), 'a heartbeat after 2 s')
check(not log():find('SNAPSHOT [beat]', 1, true), 'no full snapshot within 10 s')
tick(8)
check(log():find('SNAPSHOT [beat]', 1, true), 'a full snapshot every 10 s while a preview is out')

-- 6. the player marks a moment
keys.F8()
tick()
l = log()
check(l:find('SNAPSHOT [MARK F8]', 1, true) and printed('USER MARK %(F8%)'), 'F8 writes a marker and a snapshot')
-- F8 with no preview out: nothing to compare the connected console with, so no MISMATCH
world.previewRow = nil
local marks = select(2, log():gsub('MISMATCH', ''))
keys.F8()
tick()
check(printed('USER MARK %(F8%): no preview') and select(2, log():gsub('MISMATCH', '')) == marks, 'F8 without a preview does not claim a mismatch')
world.previewRow = 'WC_StorageSorter'
tick()
check(select(2, l:gsub('WORLD DUMP', '')) >= 2, 'F8 dumps the world again')

-- 7. the game logs a line about building, then the log is read again
writeFile(tmp .. '/Logs/DuneSandbox.log', 'LogBuilding: Warning: placement refused for WC_StorageSorter\nLogNoise: x\nLogBlueprintUserMessages: Warning: Failed to find console variable BattlEye.Enabled\n', 'ab')
world.previewRow = nil
tick(2)
tick(2)
l = log()
check(l:find('preview put away', 1, true), 'a put-away preview is logged')
check(l:find('GAMELOG after a change: LogBuilding: Warning: placement refused for WC_StorageSorter', 1, true) or l:find('GAMELOG periodic: LogBuilding', 1, true),
    'a new game log line about building is copied')
check(not l:find('LogNoise', 1, true) and not l:find('BattlEye', 1, true), 'noise is left out')

-- 8. results and events from the game
hooks['/Script/DuneSandbox.PlayerActionSystemHandler:ClientListenActionResponse'](nil, { get = function() return obj('Payload', 1) end }, { get = function() return 113 end })
check(printed('ACTION RESPONSE .-result 113 = Fail_NoTotem'), 'an action response is logged with the enum name')
hooks['/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnPlaceableSpawned'](nil, { get = function() return obj('BP_SpiceSiloContainer_C', 77, { m_BuildingType = { Name = fname('WC_StorageSorter') }, K2_GetActorLocation = function() return { X = 5, Y = 6, Z = 7 } end }) end })
check(printed('BUILT %(OnPlaceableSpawned%): BP_SpiceSiloContainer_C %(WC_StorageSorter%) at 5,6,7'), 'a built piece is logged')
hooks['/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnReceivedDeployableRestrictionsResponse'](nil, {},
    { get = function() return { RestrictionStatusesInServer = { ForEach = function(_, f) f({ get = function() return 3 end }, { get = function() return 1 end }) end },
        RestrictionStatusesInCurrentMap = { ForEach = function() end } } end })
check(printed('RESTRICTIONS received: RestrictionStatusesInServer {3=1} RestrictionStatusesInCurrentMap {}'), 'the category restrictions are logged')

-- 9. a game that throws does not stop the loop; the error is logged once
world.throwOnPawnLocation = true
tick() tick()
check(printed('error %(1%)') or printed('NO PREVIEW'), 'a throwing read does not stop the loop')
world.throwOnPawnLocation = false
tick()

-- 10. a new world: another controller is dumped again
local worlds = select(2, log():gsub('WORLD DUMP', ''))
local realPawn = pc.Pawn
pc.Pawn = nil -- the main menu: a controller, no character yet
pc.GetAddress = function() return 0x6001 end
tick()
check(select(2, log():gsub('WORLD DUMP', '')) == worlds, 'a new controller without a character is not dumped yet')
pc.Pawn = realPawn
tick()
check(select(2, log():gsub('WORLD DUMP', '')) == worlds + 1, 'a new player controller is dumped once its character is there')
tick()
check(select(2, log():gsub('WORLD DUMP', '')) == worlds + 1, 'and only once')
pawn.GetAddress = function() return 0x5001 end -- a new character (respawn)
tick()
check(select(2, log():gsub('WORLD DUMP', '')) == worlds + 2 and log():find('character 0x5001', 1, true), 'a new character is dumped again')

-- 10b. the game starts reading another groups table, one without our groups: said at once, in UE4SS.log too
local linesBefore = #prints
wiseCoreState.groups = { live = 0x7002, stored = 0x7001, missing = { 'WC_StorageSorter_Group', 'WC_ATM_Group' } }
tick(2.5)
check(log():find('build groups: the game reads table 0x7002, WiseCore edited 0x7001 (NOT the same table), 2 group(s) missing: WC_StorageSorter_Group, WC_ATM_Group', 1, true)
    and printed('NOT the same table'), 'a groups table without our groups is logged, with which')
tick(2.5)
local said = select(2, log():gsub('NOT the same table', ''))
tick(2.5)
check(select(2, log():gsub('NOT the same table', '')) == said, 'and not said again while it stays so')
wiseCoreState.groups = nil -- WiseCore has no tables yet
tick(2.5)
check(log():find('build groups: not checked', 1, true), 'no tables yet: said so')

-- 11. read-only: nothing in the fake game was written (rows unchanged)
check(rows.WC_StorageSorter.m_BuildableFaction.Name:ToString() == 'WiseCore' and rows.SpiceSilo_Placeable.m_bRequiresTotem == true, 'the game rows are untouched')

os.execute('rm -rf ' .. tmp)
print = function() end
io.stdout:write(string.format('WiseCore debug: %d checks passed\n', passed))
