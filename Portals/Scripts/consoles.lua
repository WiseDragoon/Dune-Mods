-- Portals: the Portal Consoles in the world. Every second each placed console gets its prompt lines (E next portal, F previous portal,
-- hold E open its storage, hold F Manage: Scripts/prompt.lua) and its title (its name, or its place in metres while it has none, and the
-- portal it goes to). Next and previous pick the destination among the other consoles (Scripts/network.lua) and keep it in
-- destinations.txt, so it survives a restart; a console that is moved keeps its pick. Opening the storage is the game's own loot-container
-- window (DuneHUDBase:ShowUIWindow(41, ...), MODDING-NOTES "Any storage's window, from anywhere").
-- What stands round a console (its frame, the opening, the power, the shield) is Scripts/world.lua; the on-foot teleport is Scripts/teleport.lua. Every console
-- counts as being on this map.
--
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes UE4SS; pcall cannot catch it).
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local N = dofile(ROOT .. '/Scripts/network.lua')
local prompt = dofile(ROOT .. '/Scripts/prompt.lua')
local world = dofile(ROOT .. '/Scripts/world.lua')
local teleport = dofile(ROOT .. '/Scripts/teleport.lua')
local stock = dofile(ROOT .. '/Scripts/stock.lua')

local C = {}
local ROW = 'WC_PortalConsole'
local CLASS = 'BP_SpiceSiloContainer_C'   -- the Small Storage Container's class (the console's base)
local PASS_MS = 1000
local file = ROOT .. '/destinations.txt'  -- the launcher keeps it on updates
local LOOT_WINDOW = 41                    -- EWindowWidgets::LootContainer

local function call(f)
    local ok, v = pcall(f)
    if ok then return v end
    return nil
end

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local log = function(text) print('[Portals] ' .. text .. '\n') end

local function readFile(path)
    local f = io.open(path, 'r')
    if not f then return nil end
    local text = f:read('a')
    f:close()
    return text
end

local chosen = {}                     -- console place -> destination place (read from the file at start)
local toldState = {}                    -- console key -> the state of its portal that was logged last
local lastWorldError
local seenAt = {}                        -- console key (entity, else address) -> the place it was last seen at (a moved console keeps its pick)

local function save()
    local f, err = io.open(file, 'w')
    if not f then return log('could not write destinations.txt: ' .. tostring(err)) end
    f:write(N.serialize(chosen))
    f:close()
end

-- The name given in Manage, or '' when never renamed (the game keeps "##<row>" until then).
local function customName(actor)
    local s = call(function() return actor.m_PlaceableDisplayCustomName:ToString() end) or ''
    if s:sub(1, 2) == '##' then return '' end
    return s
end

local function isOurs(actor)
    return valid(actor) and call(function() return actor.m_BuildingType.Name:ToString() end) == ROW
end

-- Every placed console: { actor, addr, key (what tells it from another actor over time), id (its place in metres), name }, as portals for
-- Scripts/network.lua. The game keeps hidden build-menu copies of these classes at the world origin: a placed one has an entity or a base
-- (the ATM's G.atms does the same check).
function C.find()
    local list = {}
    for _, a in ipairs(call(function() return FindAllOf(CLASS) end) or {}) do
        if isOurs(a) and not call(function() return a.m_bIsHologram end) and not call(function() return a.bHidden end)
            and call(function() return a.bActorIsBeingDestroyed end) ~= true then
            local entity = call(function() return a.EntityId.m_Id end)
            local totem = call(function() return a.m_TotemOwnerEntityId.m_Id end)
            local l, r = call(function() return a:K2_GetActorLocation() end), call(function() return a:K2_GetActorRotation() end)
            local yaw = r and call(function() return r.Yaw end)
            local x, y, z = l and call(function() return l.X end), l and call(function() return l.Y end), l and call(function() return l.Z end)
            local addr = call(function() return a:GetAddress() end)
            local placed = (entity and entity ~= 0) or (totem and totem ~= 0)
            if x and y and z and addr and placed and type(yaw) == 'number' then
                local id = N.idAt(x, y, z)
                list[#list + 1] = { actor = a, addr = addr, key = (entity and entity ~= 0) and ('e' .. entity) or ('a' .. addr), id = id,
                    name = customName(a), x = x, y = y, z = z, yaw = yaw, map = 'here', built = false, powered = true, chosen = chosen[id] }
            end
        end
    end
    return list
end

-- The prompt's lines (interaction classes, in order), and room for all of them before the game folds them into its wheel.
local function setPrompts(actor, classes)
    local comp = call(function() return actor.m_InteractionsComponent end)
    local list = valid(comp) and call(function() return comp.m_InteractionList end)
    if not list then return false end
    for _, k in ipairs(classes) do if not valid(k) then return false end end
    local same = call(function() return list:GetArrayNum() end) == #classes
    if same then
        for i, k in ipairs(classes) do
            local cur = call(function() return list[i]:get() end) or call(function() return list[i] end)
            if not (valid(cur) and cur:GetAddress() == k:GetAddress()) then same = false break end
        end
    end
    if not same then
        list:Empty()
        for i, k in ipairs(classes) do list[i] = k end
    end
    if (call(function() return comp.m_MaxNumInteractionsWithoutWheel end) or 0) < #classes then
        call(function() comp.m_MaxNumInteractionsWithoutWheel = #classes end)
    end
    return true
end

-- The prompt's title on screen. The game writes it into the prompt's text block once, when the player starts to look at a piece
-- (W_InteractionFeedbackView_C, native FeedbackListView: m_TargetName, a CommonTextBlock), so a title changed while it is looked at
-- showed only after a look away and back (the user, 2026-12-11). Writing the text block itself works and stays (probe, 2026-12-11: set
-- on the live view, read back every half second for 2.5 s: unchanged). Done for a text block that shows `old`, the title this console
-- had: it is the one drawing this console (another piece shows another text). The hidden copy of the view has no m_TargetName.
local VIEW = 'W_InteractionFeedbackView_C'
local function redraw(old, new)
    for _, v in ipairs(call(function() return FindAllOf(VIEW) end) or {}) do
        if valid(v) and call(function() return v:IsVisible() end) then
            local t = call(function() return v.m_TargetName end)
            if valid(t) and call(function() return t:GetText():ToString() end) == old then
                call(function() t:SetText(FText(new)) end)
            end
        end
    end
end

-- The prompt's title (several lines allowed), set only when it changed, and redrawn at once if it is on screen.
local function setHeader(actor, text)
    local comp = call(function() return actor.m_InteractionsComponent end)
    if not valid(comp) then return end
    local cur = call(function() return comp.m_InteractableDisplayName:ToString() end)
    if cur ~= text then
        call(function() comp.m_InteractableDisplayName = FText(text) end)
        if cur and cur ~= '' then redraw(cur, text) end
    end
end

-- What a console's title says: its name, then where it goes and, when the shield is red, why.
function C.header(p, portals)
    if not p.built then return N.title(p) .. '\n' .. (p.why or 'No portal frame') end
    local to, state = N.destination(portals, p)
    if state == 'gone' then return N.title(p) .. '\nTo: ' .. tostring(p.chosen) .. ' (not found)' end
    if not to then return N.title(p) .. '\nNo other portal yet' end
    local note = ''
    if state ~= 'ok' then
        note = ' (not working)'
    elseif p.reason == 'nopower' then
        note = ' (no power there)'
    elseif p.reason == 'fuel' then
        local has, need = N.fuel(portals, p), N.COST.player
        note = p.fuelWhy and (' (' .. p.fuelWhy .. ')') or string.format(' (needs %d Spice Residue, %d in the network)', need, has)
    end
    return N.title(p) .. '\nTo: ' .. N.title(to) .. note
end

-- One pass: every console shows its lines and title.
function C.pass(promptOn)
    local list = C.find()
    local classes = promptOn and prompt.classes()
    local moved = false
    for _, p in ipairs(list) do
        local old = seenAt[p.key]
        seenAt[p.key] = p.id
        if old and old ~= p.id and N.follow(chosen, old, p.id) then moved = true end
    end
    if moved then
        save()
        for _, p in ipairs(list) do p.chosen = chosen[p.id] end
    end
    local okWorld, errWorld = pcall(world.update, list, toldState, log)
    if not okWorld then
        if errWorld ~= lastWorldError then log('portal frames: ' .. tostring(errWorld)) end
        lastWorldError = errWorld
    end
    for _, p in ipairs(list) do
        if classes then pcall(setPrompts, p.actor, classes) end
        pcall(setHeader, p.actor, C.header(p, list))
    end
    C.last = list -- the portals as of this pass, for the teleport watcher
    return list
end

-- The loot-container window on the console's storage, as the game's own for a chest.
function C.open(actor, title)
    local pc = call(function() return FindFirstOf('PlayerController') end)
    if not valid(pc) then return false end
    local hud, pawn = call(function() return pc.MyHUD end), call(function() return pc:K2_GetPawn() end)
    local comp = call(function() return actor.m_ContainerInventoryComponent end)
    local inv = valid(comp) and call(function() return comp.m_Inventory end)
    local cls = StaticFindObject('/Script/DuneSandbox.CustomLootContainerWindowData')
    if not (valid(hud) and valid(pawn) and valid(inv) and valid(cls)) then return false end
    local data = StaticConstructObject(cls, hud)
    if not valid(data) then return false end
    data.m_Inventory = inv
    data.m_InventoryNameOverride = FText(title)
    data.m_LootableActor = actor
    data.m_TetherSource = pawn
    return pcall(function() hud:ShowUIWindow(LOOT_WINDOW, data) end)
end

-- Shows text on screen as a Communinet message: the game's in-world message feed, the one its storm warnings use (rows of
-- DT_CommuninetMessages on the WeatherChannel; the row DACNotification's text is just its argument, so any text shows). The prompt's
-- title does not redraw while the player keeps looking at the piece (it shows the new text only after he looks away and back), so
-- the destination picked is also said here (the user, 2026-12-11). Storage Sorter's G.showMessage does the same. True if it was sent.
function C.say(text)
    local comm = call(function() return FindFirstOf('CommuninetComponent') end) -- on the player's state
    if not valid(comm) then return false end
    return call(function()
        comm:ClientCommuninetMessage({ Name = FName('DACNotification') }, { Name = FName('WeatherChannel') }, {}, os.time(), {}, { text })
        return true
    end) == true
end

local TEXT = { next = 'Next portal', previous = 'Previous portal', open = 'Open' }

-- A line was completed on a console.
local function onUse(promptOn, line, actor)
    local addr = call(function() return actor:GetAddress() end)
    ExecuteInGameThread(function() -- after the interaction is done with
        local ok, err = pcall(function()
            local list = C.pass(promptOn)
            local from
            for _, p in ipairs(list) do if p.addr == addr then from = p end end
            if not from then return end
            if line == 'open' then
                if not C.open(from.actor, N.title(from)) then log('the storage window of ' .. N.title(from) .. ' could not be opened') end
                return
            end
            local id = N.pick(list, from, line == 'next' and 1 or -1)
            if not id then
                local sentence = N.title(from) .. ': no other portal to go to'
                log(sentence)
                C.say(sentence)
                return
            end
            chosen[from.id] = id
            save()
            local list2 = C.pass(promptOn) -- the title is set at once (the screen shows it only after a look away)
            local to
            for _, p in ipairs(list2) do if p.id == id then to = p end end
            local sentence = N.title(from) .. ' goes to ' .. (to and N.title(to) or id)
            log(sentence)
            if not C.say(sentence) then log('(the message could not be shown on screen)') end
        end)
        if not ok then log('error: ' .. tostring(err)) end
    end)
end

-- Starts the prompts and the pass. o.log(text) replaces the log line writer, o.file the destinations file, o.world the world module and
-- o.take(portal, amount) the delete of the fuel (tests).
function C.start(o)
    if o and o.log then log = o.log end
    if o and o.file then file = o.file end
    if o and o.world then world = o.world end
    chosen = N.parse(readFile(file))
    local on = false
    on = prompt.install({
        isOurs = isOurs,
        textFor = function(line) return TEXT[line] end,
        onUse = function(line, actor) onUse(on, line, actor) end,
        log = log,
    })
    if not on then log('a borrowed prompt class is missing: the Portal Console keeps the game\'s prompt (no next / previous)') end
    LoopInGameThreadWithDelay(PASS_MS, function() pcall(C.pass, on) end)
    pcall(teleport.start, {
        portals = function() return C.last end, log = log, say = o and o.say or C.say,
        fuelOf = function(p) return world.fuelOf(p) end,
        take = o and o.take or function(p, amount)
            local ctx, why = stock.context()
            if not ctx then return 0, why end
            return stock.take(ctx, p.actor, world.FUEL, amount)
        end,
    })
    if type(RegisterLoadMapPreHook) == 'function' then
        pcall(RegisterLoadMapPreHook, function() world.forget() toldState = {} end) -- the shields go with the world
    end
    return on
end

return C
