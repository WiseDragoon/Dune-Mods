-- Portals: the Portal Consoles in the world. Every second each placed console gets its prompt lines (E choose portal, hold E open
-- its storage, hold F Manage: Scripts/prompt.lua) and its title (its name, or its place in metres while it has none, and the portal it goes
-- to). E shows the other portals (Scripts/network.lua) in a list (WiseCore's shared window.lua); the one picked is kept in destinations.txt, so it survives a restart; a console that is moved keeps its pick. Opening the storage is the game's own loot-container
-- window (DuneHUDBase:ShowUIWindow(41, ...), MODDING-NOTES "Any storage's window, from anywhere").
-- What stands round a console (its frame, the opening, the power, the shield) is Scripts/world.lua; the teleport is Scripts/teleport.lua. A console's map is the
-- one the player is in; the portals of the other maps are what each map last wrote to maps.txt (Scripts/maps.lua), and a console may pick them too: the trip
-- to one is the game's own map travel (Scripts/interworld.lua).
--
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes UE4SS; pcall cannot catch it).
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local N = dofile(ROOT .. '/Scripts/network.lua')
local settings = dofile(ROOT .. '/Scripts/settings.lua').new(ROOT .. '/mod.ini')
local prompt = dofile(ROOT .. '/Scripts/prompt.lua')
local world = dofile(ROOT .. '/Scripts/world.lua')
local teleport = dofile(ROOT .. '/Scripts/teleport.lua')
local maps = dofile(ROOT .. '/Scripts/maps.lua')
local interworld = dofile(ROOT .. '/Scripts/interworld.lua')
local hold = dofile(ROOT .. '/Scripts/hold.lua')

local C = {}
local window -- the list's window (C.start)
local ROW = 'WC_PortalConsole'
local CLASS = 'BP_SpiceSiloContainer_C'   -- the Small Storage Container's class (the console's base)
local PASS_MS = 1000
local file = ROOT .. '/destinations.txt'  -- the launcher keeps it on updates
local mapsFile = ROOT .. '/maps.txt'          -- what each map last published (maps.lua)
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

local chosen = {}                     -- console place -> destination id (a place on this map, or 'Map:place' of another map; read from the file at start)
local toldState = {}                    -- console key -> the state of its portal that was logged last
local lastWorldError
local seenAt = {}                        -- console key (entity, else address) -> the place it was last seen at (a moved console keeps its pick)

local function save()
    local f, err = io.open(file, 'w')
    if not f then return log('could not write destinations.txt: ' .. tostring(err)) end
    f:write(N.serialize(chosen))
    f:close()
end

-- The map the player is in ('Survival_1', 'PolarCap_1'...), or nil when the world's name cannot be read.
local function currentMap()
    local pc = call(function() return FindFirstOf('PlayerController') end)
    local world = valid(pc) and call(function() return pc:GetWorld() end)
    local name = valid(world) and call(function() return world:GetFullName() end)
    return name and maps.key(name) or nil
end

-- This map's arrival points that are loaded now (where the game's map travel puts a player: the TravelDestinationComponents), looked for again at every
-- visit to a map. The game unloads them a few seconds after a map loads when the player is far from them (a taxi into the Deep Desert, 2026-12-13: none was
-- ever loaded), so a visit may find none: that is a failure, and the list in maps.txt (or the shipped one, Scripts/arrival_points.lua) stays. A visit looks
-- until it has read every point placed or ARRIVAL_WINDOW seconds have passed, and keeps the fullest read; a point not placed yet reads 0, 0, 0 (maps.placed).
local ARRIVAL_WINDOW = 60
local shipped = dofile(ROOT .. '/Scripts/arrival_points.lua')
local visit -- { key, since, list (the fullest read), done }: the look for the arrival points in the map the player is in; a map change forgets it
local function arrivalsHere(key)
    if not visit or visit.key ~= key then visit = { key = key, since = os.time() } end
    if visit.done then return visit.list or {} end
    local list, unplaced = {}, false
    for _, comp in ipairs(call(function() return FindAllOf('TravelDestinationComponent') end) or {}) do
        if valid(comp) then
            local name = call(function() return comp.m_TravelDestinationName:ToString() end)
            local owner = call(function() return comp:GetOwner() end)
            local l = valid(owner) and call(function() return owner:K2_GetActorLocation() end)
            local x, y, z = l and call(function() return l.X end), l and call(function() return l.Y end), l and call(function() return l.Z end)
            if type(name) == 'string' and name ~= '' and name ~= 'None' and type(x) == 'number' and type(y) == 'number' and type(z) == 'number' then
                if maps.placed(x, y, z) then list[#list + 1] = { name = name, x = x, y = y, z = z } else unplaced = true end
            end
        end
    end
    if #list > #(visit.list or {}) then visit.list = list end
    if (#list > 0 and not unplaced) or os.time() - visit.since >= ARRIVAL_WINDOW then
        visit.done = true
        if visit.list then
            log(string.format('%s: %d arrival point%s loaded; they replace the saved list', maps.label(key), #visit.list, #visit.list == 1 and '' or 's'))
        elseif shipped[key] then
            log(string.format('%s: no arrival point is loaded here (the game unloads them when the player is far from them); the saved list, or the shipped one, stays', maps.label(key)))
        end
    end
    return visit.list or {}
end

-- Writes this map's section of maps.txt when it has changed and stayed the same for PUBLISH_AFTER passes (a map still loading shows only some of its
-- consoles: a half list must not replace the real one), and never in the first PUBLISH_QUIET seconds after a map change.
local PUBLISH_AFTER, PUBLISH_QUIET = 5, 10
local KEEP_RADIUS = 15000 -- cm: a console of the last list that is not seen now stays in it, unless the player is this near its place (the game has surely loaded it then)

local function playerAt()
    local pc = call(function() return FindFirstOf('PlayerController') end)
    local pawn = valid(pc) and call(function() return pc:K2_GetPawn() end)
    local l = valid(pawn) and call(function() return pawn:K2_GetActorLocation() end)
    local x, y = l and call(function() return l.X end), l and call(function() return l.Y end)
    if type(x) == 'number' and type(y) == 'number' then return x, y end
end
local candidate, stable, quietUntil = nil, 0, 0
local function publish(list, key)
    if os.time() < quietUntil then return end
    local arrivals = arrivalsHere(key) -- none loaded: nil below, so the section keeps the list it has (maps.publish)
    local portals = {}
    for _, p in ipairs(list) do
        if p.gate then
            portals[#portals + 1] = { id = p.id, name = p.name or '', x = p.x, y = p.y, z = p.z, gate = p.gate, built = p.built == true, powered = p.powered == true }
        end
    end
    local current = readFile(mapsFile) or ''
    -- a console the game has not loaded is not seen: it stays in the list unless the player is near enough that it would be (a demolished one is gone from it then)
    local old = maps.parse(current)[key]
    if #portals == 0 and not old and #arrivals == 0 then return end -- nothing to say about this map (a world still loading, a map with no portal built)
    if old then
        local seen = {}
        for _, p in ipairs(portals) do seen[p.id] = true end
        local px, py = playerAt()
        for _, p in ipairs(old.portals) do
            if not seen[p.id] and not (px and (p.x - px) ^ 2 + (p.y - py) ^ 2 <= KEEP_RADIUS ^ 2) then portals[#portals + 1] = p end
        end
    end
    local text = maps.publish(current, key, portals, #arrivals > 0 and arrivals or nil)
    if text == current then candidate, stable = nil, 0 return end
    if text ~= candidate then candidate, stable = text, 1 return end
    stable = stable + 1
    if stable < PUBLISH_AFTER then return end
    local f, err = io.open(mapsFile, 'w')
    if not f then return log('could not write maps.txt: ' .. tostring(err)) end
    f:write(text)
    f:close()
    candidate, stable = nil, 0
    local published = maps.parse(text)[key]
    local count = published and #published.portals or #portals
    log(string.format('%s: %d portal%s published for the other maps (maps.txt)', maps.label(key), count, count == 1 and '' or 's'))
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
    local key = currentMap() or 'here'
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
                    name = customName(a), x = x, y = y, z = z, yaw = yaw, map = key, built = false, powered = true, chosen = chosen[id] }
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

-- The prompt's title (several lines allowed). WiseCore's shared prompt_title.lua (Scripts/shared, found by NativeSharedFolder) sets it
-- when it changed and redraws the prompt at once when this console's title is on screen; the game writes it there once, when the player
-- starts to look at a piece (the user, 2026-12-11). With an older WiseCore the title is written as before and shows after a look away
-- and back.
local titleLoaded, promptTitle = pcall(function() return dofile(NativeSharedFolder() .. '/prompt_title.lua') end)
if not titleLoaded then
    log('a new title shows only after a look away and back: WiseCore\'s prompt_title.lua is not available (' .. tostring(promptTitle) .. '), update WiseCore')
end
local function setHeader(actor, text)
    local comp = call(function() return actor.m_InteractionsComponent end)
    if not valid(comp) then return end
    if titleLoaded then return promptTitle.set(comp, text) end
    if call(function() return comp.m_InteractableDisplayName:ToString() end) ~= text then
        call(function() comp.m_InteractableDisplayName = FText(text) end)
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
        local has, need = N.fuel(portals, p), N.cost('player', settings.fuelMultiplier())
        note = p.fuelWhy and (' (' .. p.fuelWhy .. ')') or string.format(' (needs %d Spice Residue, %d in the network)', need, has)
    end
    return N.title(p) .. '\nTo: ' .. N.title(to) .. note
end

-- One pass: every console shows its lines and title.
function C.pass(promptOn)
    local list = C.find()
    -- only where one stands: the game's Manage class is not loaded in a map without a base, and looking for it there costs two misses of
    -- 28 ms every second (the Storage Sorter's stutter after travelling to Arrakeen, 2026-12-14)
    local classes = promptOn and #list > 0 and prompt.classes()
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
    -- the portals of the other maps (as they last published themselves), which a console may go to
    local key = currentMap()
    local remote = {}
    if key then
        local okRemote, found = pcall(function() return maps.remote(maps.parse(readFile(mapsFile)), key, shipped) end)
        if okRemote then remote = found end
    end
    local okWorld, errWorld = pcall(world.update, list, toldState, log, remote)
    if not okWorld then
        if errWorld ~= lastWorldError then log('portal frames: ' .. tostring(errWorld)) end
        lastWorldError = errWorld
    end
    local all = {}
    for _, p in ipairs(list) do all[#all + 1] = p end
    for _, p in ipairs(remote) do all[#all + 1] = p end
    for _, p in ipairs(list) do
        if classes then pcall(setPrompts, p.actor, classes) end
        pcall(setHeader, p.actor, C.header(p, all))
    end
    C.last = all -- the portals as of this pass (this map's and the other maps'), for the teleport watcher
    if key then
        local okPublish, errPublish = pcall(publish, list, key)
        if not okPublish then log('could not publish this map\'s portals: ' .. tostring(errPublish)) end
    end
    return list, all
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

local TEXT = { choose = 'Choose portal', open = 'Open' }
local LIST_WIDTH = 560 -- px

-- The console goes to the portal picked in its list.
local function goTo(promptOn, from, id)
    chosen[from.id] = id
    save()
    local _, all = C.pass(promptOn) -- the title is set at once
    local to
    for _, p in ipairs(all) do if p.id == id then to = p end end
    local sentence = N.title(from) .. ' goes to ' .. (to and N.title(to) or id)
    log(sentence)
    if not C.say(sentence) then log('(the message could not be shown on screen)') end
end

-- The portals `from` can go to, as the list's groups: a heading per map, this map first. The one it goes to now and the ones with no power
-- say so.
local function groups(all, from)
    local list, now = {}, N.destination(all, from)
    for _, p in ipairs(N.destinations(all, from)) do
        local group = list[#list]
        if not group or group.map ~= p.map then
            group = { map = p.map, heading = maps.label(p.map), buttons = {} }
            list[#list + 1] = group
        end
        group.buttons[#group.buttons + 1] = { id = p.id, text = N.name(p) .. (p == now and ' (current)' or '') .. (p.powered and '' or ' (no power)') }
    end
    return list
end

-- Shows the list on a console.
local function choose(promptOn, all, from)
    local function tell(sentence)
        log(sentence)
        C.say(sentence)
    end
    local list = groups(all, from)
    if #list == 0 then return tell(N.title(from) .. ': no other portal to go to') end
    local opened, why = window.open({
        title = N.title(from), hint = 'Choose where this portal goes.', width = LIST_WIDTH, groups = list,
        onPick = function(id) goTo(promptOn, from, id) end,
        onFail = function(reason) tell('The list of portals could not be shown: ' .. reason) end,
    })
    if not opened then tell('The list of portals could not be opened: ' .. why) end
end

-- A line was completed on a console.
local function onUse(promptOn, line, actor)
    local addr = call(function() return actor:GetAddress() end)
    ExecuteInGameThread(function() -- after the interaction is done with
        local ok, err = pcall(function()
            local list, all = C.pass(promptOn)
            local from
            for _, p in ipairs(list) do if p.addr == addr then from = p end end
            if not from then return end
            if line == 'open' then
                if not C.open(from.actor, N.title(from)) then log('the storage window of ' .. N.title(from) .. ' could not be opened') end
                return
            end
            choose(promptOn, all, from)
        end)
        if not ok then log('error: ' .. tostring(err)) end
    end)
end

-- Starts the prompts and the pass. o.window is WiseCore's shared window.lua; o.log(text) replaces the log line writer, o.file the destinations file, o.world the world module and
-- o.take(portal, amount) the delete of the fuel (tests).
function C.start(o)
    window = o.window
    if o and o.log then log = o.log end
    if o and o.file then file = o.file end
    if o and o.mapsFile then mapsFile = o.mapsFile end
    if o and o.world then world = o.world end
    chosen = N.parse(readFile(file))
    local on = false
    on = prompt.install({
        isOurs = isOurs,
        textFor = function(line) return TEXT[line] end,
        onUse = function(line, actor) onUse(on, line, actor) end,
        log = log,
    })
    if not on then log('a borrowed prompt class is missing: the Portal Console keeps the game\'s prompt (no list of portals)') end
    local listOn, whyNot = window.start(log)
    if not listOn then log('no list of portals: ' .. whyNot) end
    LoopInGameThreadWithDelay(PASS_MS, function() pcall(C.pass, on) end)
    local take = o and o.take or world.take
    local say = o and o.say or C.say
    hold.start({ log = log, say = say })
    pcall(teleport.start, {
        portals = function() return C.last end, log = log, say = say,
        fuelOf = function(p) return world.fuelOf(p) end,
        take = take, depart = o and o.depart or interworld.depart, hold = hold,
    })
    pcall(interworld.start, { mapKey = function() return currentMap() or 'here' end, portals = function() return C.last end, take = take, log = log, say = say, hold = hold })
    if type(RegisterLoadMapPreHook) == 'function' then
        pcall(RegisterLoadMapPreHook, function() -- the shields go with the world, and nothing is published while the next map loads
            world.forget()
            hold.forget()
            toldState = {}
            candidate, stable, quietUntil, visit = nil, 0, os.time() + PUBLISH_QUIET, nil
        end)
    end
    return on
end

return C
