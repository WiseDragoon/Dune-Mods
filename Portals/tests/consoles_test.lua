-- Offline test for Portals/Scripts/consoles.lua + prompt.lua against a fake game: lua5.4 Portals/tests/consoles_test.lua (from the repository root).
-- Three consoles stand about; the prompt hooks are called as the game calls them. The keys: E the list of portals (its window is
-- tools/window_test.lua's; here a stand-in keeps what it was asked to show), hold E open the storage, hold F Manage (no Quick Deposit line).
local passed, failed = 0, 0
local function check(cond, what) if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end end

local logs = {}
local function log(text) logs[#logs + 1] = text end

local nextAddress = 0x1000
local function addr() nextAddress = nextAddress + 0x100 return nextAddress end
local function object(t)
    t.IsValid = t.IsValid or function(self) return not self.gone end
    t.address = t.address or addr()
    t.GetAddress = t.GetAddress or function(self) return self.address end
    return t
end
local function text(s) return { text = s, ToString = function(self) return self.text end } end
function FText(s) return text(s) end

-- the three interaction classes the console's lines use
local CLASS_PATHS = {
    choose = '/Script/DuneSandbox.PetAnimalInteraction',
    open = '/Script/DuneSandbox.EnterTurretSeatInteraction',
    manage = '/Game/Dune/Characters/Player/Interactions/Objects/BP_OpenPlaceableGUISecondaryInteraction.BP_OpenPlaceableGUISecondaryInteraction_C',
}
local classes = {}
for name, path in pairs(CLASS_PATHS) do classes[path] = object({ name = name }) end
function StaticFindObject(path)
    if path == '/Script/DuneSandbox.CustomLootContainerWindowData' then return object({}) end
    return classes[path] or object({ gone = true })
end
function LoadAsset() end

local hooks = {}
function RegisterHook(path, pre, post) hooks[path] = { pre = pre, post = post } return 1, 2 end
local loops = {}
function LoopInGameThreadWithDelay(ms, fn) loops[#loops + 1] = { ms = ms, fn = fn } return loops[#loops] end
function ExecuteInGameThread(fn) fn() end

-- the player: a HUD that remembers what window it was asked for
local shown
local hud = object({ ShowUIWindow = function(_, kind, data) shown = { kind = kind, data = data } end })
local pawn = object({})
local pc = object({ MyHUD = hud, K2_GetPawn = function() return pawn end })
function FindFirstOf(name) if name == 'PlayerController' then return pc end return object({ gone = true }) end
function StaticConstructObject(cls) return object({}) end
function FName(s) return { text = s } end
local said = {}
local comm = object({ ClientCommuninetMessage = function(_, row, channel, _, _, _, args) said[#said + 1] = { row = row.Name.text, channel = channel.Name.text, text = args[1] } end })
local findFirst = FindFirstOf
function FindFirstOf(name) if name == 'CommuninetComponent' then return comm end return findFirst(name) end

-- a console: a Small Storage Container actor of our row at (x, y, z) cm
local consolesInWorld = {}
local entityOf = 0x500
local function console(x, y, z, row, name, entity)
    local list = { n = 0 }
    function list:Empty() for i = 1, self.n do self[i] = nil end self.n = 0 end
    function list:GetArrayNum() return self.n end
    setmetatable(list, { __newindex = function(t, k, v) rawset(t, k, v) if type(k) == 'number' and k > t.n then t.n = k end end })
    local a = object({
        pos = { X = x, Y = y, Z = z },
        m_BuildingType = { Name = { ToString = function() return row or 'WC_PortalConsole' end } },
        m_PlaceableDisplayCustomName = text(name or '##WC_PortalConsole'),
        m_InteractionsComponent = object({ m_InteractionList = list, m_InteractableDisplayName = text(''), m_MaxNumInteractionsWithoutWheel = 1 }),
        m_ContainerInventoryComponent = object({ m_Inventory = object({}) }),
        m_bIsHologram = false, bHidden = false, bActorIsBeingDestroyed = false,
        EntityId = { m_Id = entity or (function() entityOf = entityOf + 1 return entityOf end)() }, m_TotemOwnerEntityId = { m_Id = 77 },
    })
    a.K2_GetActorLocation = function(self) return self.pos end
    a.K2_GetActorRotation = function() return { Yaw = 0, Pitch = 0, Roll = 0 } end
    consolesInWorld[#consolesInWorld + 1] = a
    return a
end
-- the prompt's title: the game's views, the hidden template (no text block) and the live one
local template = object({ IsVisible = function() return false end })
local blockText = text('')
local block = object({ GetText = function() return blockText end, SetText = function(_, t) blockText = t end })
local live = object({ IsVisible = function() return true end, m_TargetName = block })
local stranger = object({ IsVisible = function() return true end, m_TargetName = object({ GetText = function() return text('XX_Interactable') end, SetText = function() error('another piece\'s title was written') end }) })
function FindAllOf(cls)
    if cls == 'BP_SpiceSiloContainer_C' then return consolesInWorld end
    if cls == 'W_InteractionFeedbackView_C' then return { template, stranger, live } end
end

local function lastPass() for i = #loops, 1, -1 do if loops[i].ms == 1000 then loops[i].fn() return end end end
NativeSharedFolder = function() return 'shared' end -- WiseCore's shared Lua files are the repository's shared/ folder here
local file = os.tmpname()
os.remove(file)
local C = dofile('Portals/Scripts/consoles.lua')
-- the frames, the opening, the power and the shield are Scripts/world.lua (tests/world_test.lua): here every console stands
local stub = { update = function(list) for _, p in ipairs(list) do p.built = true end end, forget = function() end }
local list, refused -- what the window was asked to show last; why it does not open
local window = { start = function() return true end, open = function(o) if refused then return nil, refused end list = o return true end }
local mapsFile = os.tmpname()
os.remove(mapsFile)
check(C.start({ log = log, file = file, mapsFile = mapsFile, world = stub, window = window }) == true, 'the prompts install when the three classes exist')
check(loops[1].ms == 1000 and loops[2] and loops[2].ms == 50, 'one pass a second, and the teleport watcher polling 20 times a second')

-- a map without a base: no console, so the prompt classes are not looked up (they miss there, 28 ms twice every second)
do
    local lookups, find = 0, StaticFindObject
    StaticFindObject = function(path) if classes[path] then lookups = lookups + 1 end return find(path) end
    loops[1].fn()
    StaticFindObject = find
    check(lookups == 0, 'no console in the map: no lookups of the prompt classes (' .. lookups .. ' made)')
end

local a = console(1200, -3400, 500)             -- "12 -34 5"
local b = console(2000, 1100, 500, nil, 'Alpha') -- named
local c = console(3000, 3000, 0, nil, 'Zulu')
local chest = console(100, 100, 100, 'SpiceSilo_Placeable') -- the game's own container: not ours
local menuCopy = console(0, 0, 0, nil, nil, 0)   -- the hidden build-menu copy at the world origin: no entity, no base
menuCopy.m_TotemOwnerEntityId = { m_Id = 0 }
loops[1].fn()

local function lines(actor)
    local out = {}
    local list = actor.m_InteractionsComponent.m_InteractionList
    for i = 1, list.n do out[i] = list[i].name end
    return table.concat(out, ',')
end
check(lines(a) == 'choose,open,manage' and lines(b) == lines(a), 'each console shows E choose, hold E open, hold F manage (no quick deposit)')
check(lines(chest) == '', 'the game\'s own container is left alone')
check(lines(menuCopy) == '' and #C.find() == 3, 'a hidden build-menu copy (no entity, no base) is not a portal')
check(a.m_InteractionsComponent.m_MaxNumInteractionsWithoutWheel == 3, 'room for the three lines before the wheel')
check(a.m_InteractionsComponent.m_InteractableDisplayName.text:find('^12 %-34 5\nTo: Alpha$') ~= nil, 'an unnamed console is titled by its place, and shows where it goes: ' .. a.m_InteractionsComponent.m_InteractableDisplayName.text)
check(b.m_InteractionsComponent.m_InteractableDisplayName.text == 'Alpha\nTo: 12 -34 5', 'a named console is titled by its name; the first destination is the first by title')
check(chest.m_InteractionsComponent.m_InteractableDisplayName.text == '', 'no title on the game\'s own container')

-- the hooks, as the game calls them: self:get() is the interaction
local function interaction(kind, target)
    local i = object({ m_DisplayName = text('x'), GetTargetActor = function() return target end,
        GetClass = function() return classes[CLASS_PATHS[kind]] end })
    return { get = function() return i end }, i
end
local can = hooks['/Script/DuneSandbox.Interaction:CanActivateInteraction'].post
local done = hooks['/Script/DuneSandbox.Interaction:OnCompleteInteraction'].post
local self1, i1 = interaction('choose', a)
check(can(self1) == true and i1.m_DisplayName.text == 'Choose portal', 'E reads "Choose portal" and is forced on')
local self3, i3 = interaction('open', a)
check(can(self3) == true and i3.m_DisplayName.text == 'Open', 'hold E reads "Open"')
local selfC = interaction('choose', chest)
check(can(selfC) == nil, 'the game\'s own container keeps its own prompt')
local selfM = interaction('manage', a)
check(can(selfM) == nil, 'Manage is the game\'s own, left alone')

-- the list
local function head(actor) return actor.m_InteractionsComponent.m_InteractableDisplayName.text end
local function shows() -- "Heading: button, button | Heading: ..."
    local out = {}
    for _, g in ipairs(list.groups) do
        local texts = {}
        for _, button in ipairs(g.buttons) do texts[#texts + 1] = button.text end
        out[#out + 1] = g.heading .. ': ' .. table.concat(texts, ', ')
    end
    return table.concat(out, ' | ')
end
local function pick(text)
    for _, g in ipairs(list.groups) do
        for _, button in ipairs(g.buttons) do if button.text == text then return list.onPick(button.id) end end
    end
    error('not in the list: ' .. text)
end
blockText = text(head(a)) -- the player is looking at console a: its title is on screen
done(self1)
check(list.title == '12 -34 5' and list.hint ~= '' and shows():find(': Alpha %(current%), Zulu$'), 'E shows the other portals by name, the one it goes to marked: ' .. shows())
check(head(a) == '12 -34 5\nTo: Alpha' and #said == 0 and not io.open(file), 'nothing changes until one is picked')
pick('Zulu')
check(head(a) == '12 -34 5\nTo: Zulu', 'the one picked is where it goes: ' .. head(a))
check(blockText.text == '12 -34 5\nTo: Zulu', 'the title on screen is redrawn at once, without looking away: ' .. blockText.text)
local f = io.open(file) local saved = f:read('a') f:close()
check(saved:find('12 -34 5 | 30 30 0', 1, true) ~= nil, 'the pick is saved to the file: ' .. saved)
check(#said == 1 and said[1].text == '12 -34 5 goes to Zulu' and said[1].row == 'DACNotification' and said[1].channel == 'WeatherChannel', 'and said on screen as a Communinet message')
blockText = text('something else the player looks at now')
done(self1)
check(shows():find(': Alpha, Zulu %(current%)$'), 'the mark follows the pick: ' .. shows())
pick('Alpha')
check(head(a) == '12 -34 5\nTo: Alpha' and blockText.text == 'something else the player looks at now', 'a title on screen that is not this console\'s is left alone')
done(self1) pick('Zulu')

-- portals of another map have their own heading, without the map in every name; one with no power says so
do
    local maps = dofile('Portals/Scripts/maps.lua')
    local gate = { x = 0, y = 0, z = 0, fx = 1, fy = 0, half = 384, height = 800, yaw = 0 }
    f = io.open(mapsFile, 'w')
    f:write(maps.publish('', 'PolarCap_1', { { id = '7 7 7', name = 'Ice base', x = 700, y = 700, z = 700, gate = gate, built = true, powered = false },
        { id = '8 8 8', name = '', x = 800, y = 800, z = 800, gate = gate, built = true, powered = true } }, nil))
    f:close()
    local world = object({ GetFullName = function() return 'World /Game/Dune/Maps/HaggaBasin/Survival_1.Survival_1' end })
    pc.GetWorld = function() return world end
    done(self1)
    check(shows() == 'Hagga Basin: Alpha, Zulu (current) | ' .. maps.label('PolarCap_1') .. ': 8 8 8, Ice base (no power)', 'a heading per map, this one first: ' .. shows())
    pick('Ice base (no power)')
    check(head(a):find('To: ' .. maps.label('PolarCap_1') .. ': Ice base', 1, true), 'a portal of another map can be picked: ' .. head(a))
    done(self1) pick('Zulu')
    pc.GetWorld = nil
    os.remove(mapsFile)
end

-- a list that does not open, or fails once it is up, says why
refused = 'another window is open'
done(self1)
check(said[#said].text == 'The list of portals could not be opened: another window is open' and logs[#logs] == said[#said].text, 'a list that does not open: said and logged')
refused = nil
done(self1) list.onFail('no button')
check(said[#said].text == 'The list of portals could not be shown: no button' and head(a) == '12 -34 5\nTo: Zulu', 'nor when it fails: the portal goes where it went')

-- opening the storage
done(self3)
check(shown and shown.kind == 41 and shown.data.m_Inventory == a.m_ContainerInventoryComponent.m_Inventory and shown.data.m_LootableActor == a
    and shown.data.m_TetherSource == pawn and shown.data.m_InventoryNameOverride.text == '12 -34 5', 'hold E opens the game\'s storage window on the console')

-- a console that is moved keeps its pick, and the picks that pointed at it follow
a.pos = { X = 1300, Y = -3400, Z = 500 }
loops[1].fn()
check(head(a) == '13 -34 5\nTo: Zulu', 'a moved console keeps its pick: ' .. head(a))
f = io.open(file) saved = f:read('a') f:close()
check(saved:find('13 -34 5 | 30 30 0', 1, true) ~= nil and not saved:find('12 -34 5', 1, true), 'and the file follows it')

-- a restart: the picks are read from the file
consolesInWorld = {}
local a2 = console(1300, -3400, 500)
console(2000, 1100, 500, nil, 'Alpha')
local z2 = console(3000, 3000, 0, nil, 'Zulu')
C.start({ log = log, file = file, mapsFile = mapsFile, world = stub, window = window })
lastPass()
check(head(a2) == '13 -34 5\nTo: Zulu', 'the pick is still there after a restart')

-- a lone console has nowhere to go
consolesInWorld = {}
local lone = console(0, 0, 0)
lastPass()
check(head(lone) == '0 0 0\nNo other portal yet', 'a lone console says so: ' .. head(lone))
local selfL = interaction('choose', lone)
done(selfL)
check(logs[#logs]:find('no other portal') ~= nil, 'and E on it says so in the log')

os.remove(file)
print(string.format('Portals consoles tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
if failed > 0 then for _, l in ipairs(logs) do print('  log: ' .. l) end end
os.exit(failed == 0 and 0 or 1)
