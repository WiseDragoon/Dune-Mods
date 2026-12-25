-- Storage Sorter: a buildable (WiseCore/pieces.lua) that keeps its base's storage sorted. Every few seconds it moves the
-- stacks in the base's outputs (refineries, recyclers, any storage named "Dump") into its chests and storage
-- containers, by the names given to them, and gathers each item where it belongs (Scripts/plan.lua has the rules).
-- A base is every piece with the sorter's totem; other bases are left alone.
--
-- Moves go through the game's own server-side code (Scripts/game.lua), merged onto the target's stack of the item when
-- it has one. A storage is filled to the brim, so a stack may move in parts. A merge or a split passes the stacks
-- through the player's trading inventory for a moment (one of their own, with no volume limit), because the game
-- allows merging and splitting there without opening anything.
--
-- Also the Trash Bin (WiseCore/pieces.lua): what is put in one is recycled by a Recycler of its base once the bin is
-- closed near it (Scripts/bin.lua has the rules), whether sorting is on or not.
--
-- And the game's Quick Deposit (F) on a Storage Terminal or a Dump: it takes every stack of the backpack that the whole
-- network holds the item of (Scripts/deposit.lua has the rules; Scripts/plan.lua M.deposit decides where each goes).
--
-- Settings: mod.ini, the launcher's gear, or the NBS Settings menu (F10), which applies them at once.
-- Cost: a pass finds the base's pieces (a few ms), re-reads only the storages whose content changed, and plans in about
-- 30 ms (60 storages, 174 stacks, measured in game on the user's base 2026-11-28; 0.2.3 took 260 ms).
local TAG = '[StorageSorter] '
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
-- The native helper's Lua side is WiseCore's (Scripts/shared/native.lua, found by NativeSharedFolder). Without it (an older WiseCore) the
-- sorter says why it is not sorting.
local nativeLoaded, N = pcall(function() return dofile(NativeSharedFolder() .. '/native.lua') end)
-- So is the window of the looks and of the storage report (Scripts/shared/window.lua, WiseCore 1.1.9). Without it only those are missing, and
-- they say why.
local windowLoaded, window = pcall(function() return dofile(NativeSharedFolder() .. '/window.lua') end)
if not windowLoaded then
    local missing = 'WiseCore\'s window.lua is not available (' .. tostring(window) .. '), update WiseCore'
    window = { start = function() return false, missing end, open = function() return nil, missing end }
end
local plan = dofile(ROOT .. '/Scripts/plan.lua')
local game = dofile(ROOT .. '/Scripts/game.lua')
local bin = dofile(ROOT .. '/Scripts/bin.lua')
local feed = dofile(ROOT .. '/Scripts/feed.lua')
local lists = dofile(ROOT .. '/Scripts/lists.lua')
local vehicles = dofile(ROOT .. '/Scripts/vehicles.lua')
local service = dofile(ROOT .. '/Scripts/service.lua')
local refuel = dofile(ROOT .. '/Scripts/refuel.lua')
local supply = dofile(ROOT .. '/Scripts/supply.lua')
local terminal = dofile(ROOT .. '/Scripts/terminal.lua')
local deposit = dofile(ROOT .. '/Scripts/deposit.lua')
local favorites = dofile(ROOT .. '/Scripts/favorites.lua')
local favoriteui = dofile(ROOT .. '/Scripts/favoriteui.lua')
local favoritehide = dofile(ROOT .. '/Scripts/favoritehide.lua')
local park = dofile(ROOT .. '/Scripts/park.lua')
local parkrunModule = dofile(ROOT .. '/Scripts/parkrun.lua')
local NBS = dofile(ROOT .. '/Scripts/nbs_settings_client.lua')
local prompt = dofile(ROOT .. '/Scripts/prompt.lua')
local looks = dofile(ROOT .. '/Scripts/looks.lua')
local cranepreview = dofile(ROOT .. '/Scripts/cranepreview.lua')
local LOOKS_FILE = ROOT .. '/looks.txt'                         -- each sorter's look (the launcher keeps it on updates)
local PARK_FILE = ROOT .. '/parked.txt'                       -- favorites set aside while the game's Quick Deposit runs (a journal; the launcher keeps it too)
local MARKERS_FILE = ROOT .. '/parkedlists.txt'                 -- markers of the Blacklist and Trash chests set aside while the game pays from the chests (a journal)
local FAVORITES_FILE = ROOT .. '/favorites.txt'                 -- the player's favorite items, by database id (the launcher keeps it too)

local STACKS_EVERY_S = 60  -- stack limits are looked up again this often (WPS Stacks' presets change them)
local MAX_FAILURES = 3     -- a round stops after this many refused moves (something may be wrong with all of them)
local REFUSED_FOR_S = 300  -- a refused move is tried again after this long, or once the storage's content changes

local function log(text) print(TAG .. text .. '\n') end

-- Files: written whole (renamed over the old one), and read whole.
local function saveText(path, text)
    if text == '' then
        os.remove(path)
        return true
    end
    local tmp = path .. '.tmp'
    local f = io.open(tmp, 'w')
    if not f then return false end
    f:write(text)
    f:close()
    os.remove(path) -- rename doesn't replace a file on Windows
    return os.rename(tmp, path) ~= nil
end
local function readFile(path)
    local f = io.open(path, 'r')
    if not f then return nil end
    local text = f:read('a')
    f:close()
    return text
end

-- ---- settings (mod.ini, edited in the launcher or the NBS Settings menu) ------------------------------------------
local function readIni(path)
    local values, section = {}, ''
    local f = io.open(path, 'r')
    if not f then return values end
    for line in f:lines() do
        line = line:match('^%s*(.-)%s*$')
        local name = line:match('^%[(.-)%]$')
        if name then
            section = name
        elseif line ~= '' and not line:match('^[;#]') then
            local k, v = line:match('^(.-)%s*=%s*(.-)$')
            if k then values[section .. '.' .. k] = v end
        end
    end
    f:close()
    return values
end

-- A launcher's update keeps the user's mod.ini, so a new version's settings never reached it (1.1.0: its four new ones
-- showed in no menu). The package ships its own as mod.ini.default; mod.ini is rebuilt from it, with the user's values.
-- (the upgrade itself is WiseCore's: Scripts/shared/settings_upgrade.lua, found by NativeSharedFolder)
do
    local loaded, upgrade = pcall(function() return dofile(NativeSharedFolder() .. '/settings_upgrade.lua') end)
    if not loaded then
        print(TAG .. 'mod.ini is not updated with this version\'s settings: ' .. tostring(upgrade) .. '\n')
    else
        local added, why = upgrade.apply(ROOT .. '/mod.ini', ROOT .. '/mod.ini.default')
        if added and #added > 0 then
            print(TAG .. 'settings added to mod.ini by this version: ' .. table.concat(added, ', ') .. '\n')
        elseif not added and not why:find('^no ') then
            print(TAG .. 'mod.ini could not be updated with this version\'s settings: ' .. why .. '\n')
        end
    end
end

local cfg = {}
local function loadSettings()
    local ini = readIni(ROOT .. '/mod.ini')
    local function flag(name, default)
        local v = ini['StorageSorter.' .. name]
        if v == nil then return default end
        v = v:lower()
        return v == 'true' or v == '1' or v == 'yes'
    end
    local function number(name, default, lo, hi)
        local v = tonumber(ini['StorageSorter.' .. name])
        return v and math.floor(math.max(lo, math.min(hi, v))) or default
    end
    cfg.enabled = flag('Enabled', true)
    cfg.vehicles = flag('UnloadVehicles', true)
    cfg.interval = number('Interval', 10, 2, 300)
    cfg.moves = number('MovesPerRound', 20, 1, 100)
    cfg.logMoves = flag('LogMoves', true)
    cfg.build = flag('BuildFromAllBases', true)
    cfg.stock = number('BuildStock', 100, 1, 1000)
    cfg.craft = flag('CraftFromAllBases', true)
    cfg.generators = flag('RefillGenerators', true)
    cfg.bestFirst = flag('BestQualityFirst', true)
    cfg.coolers = flag('RefillCoolers', true)
    cfg.deathstills = flag('RefillDeathstills', true)
    cfg.scrap = flag('RecycleScrap', true)
    cfg.service = flag('ServiceVehicles', true)
    cfg.rockets = number('RocketsPerVehicle', 250, 0, 100000)
    cfg.gel = number('GelPerTank', 1000, 0, 100000)
    cfg.darts = number('DartsPerTank', 1000, 0, 100000)
    cfg.quickDeposit = flag('QuickDeposit', true)
    cfg.chestLists = flag('ChestLists', true)
    -- the favorite key is an Unreal key name (the launcher's keybind type stores T, F7, SpaceBar...); it is read once, at the start
    local key = (ini['StorageSorter.FavoriteKey'] or ''):match('^%s*(.-)%s*$')
    cfg.favoriteKey = (key ~= '' and key ~= 'None' and key:match('^[%w_]+$')) and key or 'Y'
end
loadSettings()

local function settingsText()
    local function upTo(n) return n > 0 and 'up to ' .. n or 'left alone' end
    return string.format('%s, every %d s, up to %d moves a round, moves %s, parked vehicles %s, building %s, crafting %s, '
        .. 'generators %s, cooling systems %s, deathstills %s, scrap %s, vehicle service %s, quick deposit %s, Blacklist and Trash chests %s', cfg.enabled and 'on' or 'off',
        cfg.interval, cfg.moves, cfg.logMoves and 'logged' or 'not logged',
        cfg.vehicles and 'unloaded after each trip' or 'left alone',
        cfg.build and string.format('with every base\'s storage (materials for %d pieces)', cfg.stock) or 'with this base\'s storage only',
        cfg.craft and 'with every base\'s storage (counted in the window, brought on order)' or 'with this base\'s storage only',
        cfg.generators and ('refilled, ' .. (cfg.bestFirst and 'best' or 'lowest') .. ' quality first') or 'left alone',
        cfg.coolers and 'refilled' or 'left alone',
        cfg.deathstills and 'refilled' or 'left alone', cfg.scrap and 'sent to a Trash Bin' or 'sorted',
        cfg.service and string.format('on (rockets %s, a tank\'s gel %s, its darts %s)', upTo(cfg.rockets), upTo(cfg.gel), upTo(cfg.darts)) or 'off',
        cfg.quickDeposit and 'takes what every storage holds' or 'the game\'s own', cfg.chestLists and 'on' or 'off')
end

local function manifest()
    local f = io.open(ROOT .. '/mod.json', 'r')
    local text = f and f:read('a') or ''
    if f then f:close() end
    return { version = text:match('"version"%s*:%s*"([^"]*)"') or '?', author = text:match('"author"%s*:%s*"([^"]*)"') or '' }
end

-- ---- sorting -----------------------------------------------------------------------------------------------------
-- Where the game refused an item: [template .. '\n' .. storage id] = { sum (that storage's checksum then), at }. The
-- item isn't planned there again until the storage's content changes or REFUSED_FOR_S passes (live 2026-11-29: one
-- refused move, retried every round, stopped all sorting for minutes; and a merge refused right after loading, while
-- the stack limits were the game's defaults, would work minutes later).
local refused = {}

-- byId: the round's targets; a refusal for one not among them (a generator, when only the storages are planned) is
-- kept until it expires.
local function standingRefusals(byId)
    local avoid = {}
    for k, r in pairs(refused) do
        local template, id = k:match('^(.-)\n(.*)$')
        local stale = os.time() - r.at >= REFUSED_FOR_S or (byId[id] and game.checksum(byId[id].inv) ~= r.sum)
        if stale then
            refused[k] = nil
        elseif byId[id] then
            avoid[template] = avoid[template] or {}
            avoid[template][id] = true
        end
    end
    return avoid
end

-- The storages' contents, as plan.lua takes them: the list, the catalog of their items, and the storages by id. One
-- unreadable this time is left out.
-- The refuel session in flight (below, with the rest of the service), and whether the player's own fuel cells are recorded as
-- parked on disk: the rounds leave those cells alone, wherever they were parked.
local fuel, fuelJournal = nil, false
local function heldCells()
    local held = {}
    if fuel then
        for _, c in ipairs(fuel.s.parked) do held[c.id] = true end -- the player's own, parked in a storage
        for _, c in ipairs(fuel.s.queue) do held[c.id] = true end  -- the base's, waiting to be staged (one moved away fails the session)
        if fuel.s.cell then held[fuel.s.cell.id] = true end
    end
    return held
end

-- The Blacklist and Trash chests' rules (Scripts/lists.lua), joined over every base the player may use: refreshed by
-- refreshRules (every round, and for each Quick Deposit); readStorages marks the stacks they keep with it.
local chestRules = lists.empty()
local parkChests = {} -- the list chests as last read (key, inventory path, list, base: no objects), for the markers' parking

-- A blacklisted stack in a Dump stays there, where the sorter would empty it otherwise: said once for each (the log is where it is seen
-- that the list did its work, as nothing moves).
local keptTold = {}
local function noteKept(list, catalog)
    if next(chestRules.black) == nil then return end
    for _, s in ipairs(list) do
        if s.kind == 'storage' and plan.isDump(s) then
            for _, it in ipairs(s.items) do
                if it.list == lists.BLACK then
                    local key = s.id .. ' ' .. it.template
                    if not keptTold[key] then
                        keptTold[key] = true
                        local c = catalog[it.template]
                        log(string.format('Blacklist: %d %s in a Dump stay where they are', it.count, c and c.name or it.template))
                    end
                end
            end
        end
    end
end

local function readStorages(pawn, stores)
    local list, catalog, byId = {}, {}, {}
    local held = heldCells()
    for _, s in ipairs(stores) do
        local items = game.items(pawn, s.inv)
        if items then
            local copy = {}
            for _, it in ipairs(items) do
                if not held[it.id] then
                    copy[#copy + 1] = { slot = it.slot, id = it.id, template = it.template, count = it.count }
                    if catalog[it.template] == nil then
                        catalog[it.template] = game.catalogEntry(pawn, it.template, it.id) or false
                    end
                end
            end
            list[#list + 1] = { id = s.id, kind = s.kind, name = s.name, slots = s.slots, volume = s.volume, items = copy,
                specialized = s.specialized }
            byId[s.id] = s
        end
    end
    for template, entry in pairs(catalog) do if entry == false then catalog[template] = nil end end
    lists.mark(list, chestRules)
    noteKept(list, catalog)
    return list, catalog, byId
end

-- ---- parked vehicles (Scripts/vehicles.lua has the rules): unloaded once after each trip ----------------------------
-- Every second the vehicles are looked at (where they stand, whether someone sits in them or a Carrier Ornithopter
-- carries them); one due is unloaded by the next round, which starts at once: its cargo is one more output of its base.
local S = { nextPass = 0, nextStacks = os.time() + STACKS_EVERY_S, errors = 0, lastError = nil, moved = 0,
    due = {}, started = {}, idle = {} }
local vstate = vehicles.newState()

-- The vehicle service (Scripts/service.lua): a vehicle due in a base with a Vehicle Service Crane waits for it, and is
-- served by the rounds. svcCranes: the totems with a crane (this second); svcSeen: the vehicles seen this second.
local svc = service.newState()
local svcCranes, svcSeen = {}, {}
local svcRetry = {}  -- [vehicle key] = when to try again after a failure (not before: a failure may repeat every round)
local svcExpect = {} -- [vehicle key] = { at, sets }: a repair sent, to be read back (the game's setter applies on the next tick)
local SVC_RETRY_S, SVC_LANDS_S = 60, 3
-- Fuel (the session itself is `fuel`, above): the player's own cells are recorded here while they are parked, as template, amount
-- and slot (never item ids: they are handed out again at every load); fuelAfter: how a vehicle's last session ended, until
-- serveVehicle reads it; fuelSeen: a vehicle's fuel (0..1) when the player last sat in it; fuelTries: recovery attempts.
local FUEL_FILE = ROOT .. '/fuelcells.txt'
local FUEL_STALE_S = 5   -- a session not stepped for this long (the player sat in a vehicle, a world loaded) is undone
local FUEL_TRIES = 20    -- seconds of trying to find parked cells again after a start, before the list is dropped
local fuelAfter, fuelSeen, fuelTries = {}, {}, 0
local svcServed = {} -- [vehicle key] = true: serviced since it was last due; it is not served again until it is due after another trip
fuelJournal = readFile(FUEL_FILE) ~= nil
local fuelIo = { journal = function(list)
    local done = saveText(FUEL_FILE, list and refuel.serialize(list) or '')
    if done then fuelJournal = list ~= nil end
    return done
end }

local function vehiclesSecond(now)
    S.due = {}
    svcSeen = {}
    if not (cfg.vehicles or cfg.service) then
        vstate = vehicles.newState() -- switched on again later: whatever is parked then is settled, not unloaded
        svc = service.newState()
        return
    end
    local areas = {}
    for _, s in ipairs(game.sorters()) do
        if s.totem and not areas[s.totem] then areas[s.totem] = game.baseArea(s.totem) end
    end
    local list = game.vehicles()
    for _, v in ipairs(list) do
        for totem, boxes in pairs(areas) do
            if vehicles.inside(boxes, v.x, v.y, v.z) then v.base = totem break end
        end
    end
    local due = vehicles.look(vstate, list)
    svcCranes = {}
    if cfg.service then
        local seatedPath, fraction = game.seatedFuel() -- the fuel of the vehicle the player sits in: a full tank is not refuelled
        for _, v in ipairs(list) do
            if v.seated then
                local w = svc.waiting[v.key]
                if w then w.fuelDone, w.noDrain, w.fuelWhy, w.fuelFails = nil, nil, nil, nil end -- driven again: its tank is not what it was
                if seatedPath and v.path == seatedPath then fuelSeen[v.key] = fraction end
            end
        end
        for _, c in ipairs(game.cranes()) do
            if c.totem then svcCranes[c.totem] = true end
        end
        for key in pairs(svcServed) do
            if not due[key] then svcServed[key] = nil end -- not due: a trip began (or it was settled): due again later means served again
        end
        local serve, fresh = {}, false
        for key, totem in pairs(due) do
            if svcCranes[totem] and not svcServed[key] then
                serve[key] = totem
                if not svc.waiting[key] then fresh = true end
            end
        end
        service.arrive(svc, serve)
        svcSeen = list
        if fresh then S.nextPass = math.min(S.nextPass, now) end -- a vehicle just arrived: served now, not at the next round
    end
    for _, v in ipairs(list) do
        if due[v.key] then
            if cfg.vehicles and cfg.enabled then -- with sorting off no round unloads (and settles) it: settled here
                S.due[#S.due + 1] = { key = v.key, totem = due[v.key], path = v.path, label = vehicles.label(v.class),
                    x = v.x, y = v.y, z = v.z }
                if not S.started[v.key] then
                    S.started[v.key] = true
                    S.nextPass = math.min(S.nextPass, now) -- unloaded now, not at the next round
                end
            else
                vehicles.unloaded(vstate, v.key, v.x, v.y, v.z) -- not unloaded: settled, so it is due once after each trip
            end
        end
    end
end

-- After a round: a vehicle being unloaded is settled (not unloaded again until its next trip) once its cargo is empty,
-- or once nothing more could move from it while the round wasn't cut short by its move limit (nowhere to go).
local function finishVehicles(pawn, unloading, limited)
    for _, u in ipairs(unloading) do
        local after = game.items(pawn, u.rec.inv)
        local n = after and #after
        local settle = n == 0 or (n and not limited and n >= u.before)
        if settle then
            if n == 0 and u.before > 0 then
                log(string.format('%s unloaded (%d stack%s)', u.d.label, u.before, u.before == 1 and '' or 's'))
            elseif n and n > 0 then
                log(string.format('%s: %d stack%s with nowhere to go, left in it', u.d.label, n, n == 1 and '' or 's'))
            end
            vehicles.unloaded(vstate, u.d.key, u.d.x, u.d.y, u.d.z)
            S.started[u.d.key] = nil
        end
    end
end

-- ---- the vehicle service: ammunition, then repair (fuel comes later) -------------------------------------------------
-- The base's stacks of an item, from its storages (not outputs, machines or bins: a refinery's output is emptied by the
-- sorter, and what the player keeps in a machine is the machine's): { { id, slot, count, store } }, and their total.
local function stocksOf(list, byId, template)
    local stacks, total = {}, 0
    for _, e in ipairs(list) do
        if e.kind == 'storage' and byId[e.id] then
            for _, it in ipairs(e.items) do
                if it.template == template and it.count > 0 then
                    stacks[#stacks + 1] = { id = it.id, slot = it.slot, count = it.count, store = byId[e.id] }
                    total = total + it.count
                end
            end
        end
    end
    return stacks, total
end

local WIRE = 'WeldingMaterial'

-- Tops the vehicle's gun up from the base's stacks of what it fires (service.ammoFor), to the number its setting says. Returns
-- what it did: { moved (how many), name (of what), failed (reason) } and whether nothing is left to load (full, no gun, or the
-- setting is 0).
local function stockAmmo(ctx, pawn, v, list, byId)
    local gun = game.vehicleAmmo(v.path)
    if not gun then return {}, true end
    if not gun.gun then return { failed = 'its gun could not be read' }, false end
    local ammo = service.ammoFor(gun.gun)
    if not ammo or cfg[ammo.limit] == 0 then return {}, true end
    local items = game.items(pawn, gun.inv)
    if not items then return {}, false end
    local have = 0
    for _, it in ipairs(items) do if it.template == ammo.template then have = have + it.count end end
    local need = cfg[ammo.limit] - have
    if need <= 0 then return {}, true end
    local stacks = stocksOf(list, byId, ammo.template)
    local parts, short = service.take(stacks, need)
    local moved = 0
    for _, part in ipairs(parts) do
        local ok, how = game.moveStack(ctx, part.stack.id, ammo.template, part.take, gun.inv,
            part.take < part.stack.count and part.stack.store.inv or nil)
        if not ok then return { moved = moved, name = ammo.name, failed = ammo.name .. ': ' .. tostring(how) }, false end
        moved = moved + part.take
    end
    return { moved = moved, name = ammo.name }, short == 0 and moved >= need
end

-- Repairs the vehicle's modules with Welding Wire from the base's storages: the wires first (deleted from the storage
-- as the game's own delete), then the durability set with the game's setter, which is saved. Returns what it did:
-- { wires, parts, failed (reason), waiting (a repair sent, not yet read back) } and whether nothing is left to repair.
local function repairVehicle(pc, pawn, ctx, v, list, byId, now)
    local mods = game.vehicleModules(v.path)
    if not mods then return {}, false end
    local ex = svcExpect[v.key]
    if ex then
        if now - ex.at < SVC_LANDS_S then return { waiting = true }, false end
        svcExpect[v.key] = nil
        for _, set in ipairs(ex.sets) do
            for _, m in ipairs(mods) do
                if m.uid == set.uid and math.abs(m.rel - set.rel) > 0.02 then
                    svcRetry[v.key] = now + 10 * SVC_RETRY_S
                    return { failed = string.format('module %d reads %.3f, not the %.3f it was set to: no repair for ten minutes', m.uid, m.rel, set.rel) }, false
                end
            end
        end
    end
    if not service.damaged(mods) then return {}, true end
    local stacks, total = stocksOf(list, byId, WIRE)
    if total == 0 then return {}, false end
    local ready, why = game.redirectReady(pc, pawn, v.path)
    if not ready then return { failed = nil, waiting = true, why = why }, false end
    local changed, used = service.repair(mods, total)
    if used == 0 then return {}, true end
    -- the wires: deleted from the base's stacks, a delete at a time (the used count is what was really deleted)
    local parts = service.take(stacks, used)
    local deleted = 0
    for _, part in ipairs(parts) do
        local s = part.stack
        if not game.deleteItem(ctx, pawn, s.store.inv, s, part.take) then break end
        deleted = deleted + part.take
    end
    if deleted == 0 then return { failed = 'the wires could not be taken from the storage' }, false end
    if deleted < used then changed = service.repair(mods, deleted) end -- fewer wires: the same order, a shorter run
    local wrecked, sets = {}, {}
    for _, c in ipairs(changed) do
        sets[#sets + 1] = { uid = c.uid, rel = c.rel }
        for _, m in ipairs(mods) do if m.uid == c.uid and m.rel <= 0 then wrecked[c.uid] = true end end
    end
    local ok, err = game.setDurabilities(pc, pawn, v.path, sets, wrecked)
    if not ok then return { wires = deleted, failed = 'wires taken, but ' .. tostring(err) }, false end
    svcExpect[v.key] = { at = now, sets = sets }
    return { wires = deleted, parts = #sets }, false
end

-- ---- the vehicle service: fuel (Scripts/refuel.lua) ----------------------------------------------------------------------------
-- The game's refuel takes cells from the player's backpack, so a session parks the player's own cells in a storage of the base,
-- stages the base's cells one at a time and sends the refuel after each; it spans many seconds. serviceBase begins it, the 1 Hz
-- loop (fuelSecond, whatever the settings) takes a step a second and always puts the player's cells back.

-- Begins a session for the vehicle, if it can: one at a time, the player on foot, no cells still recorded as parked.
-- Returns true, or nil and why ('busy': not now, nothing to say about it).
local function startFuel(pc, pawn, ctx, v, totem, list, byId)
    if fuel or fuelJournal or not game.onFoot(pc, pawn) then return nil, 'busy' end
    local base = {}
    for _, e in ipairs(list) do
        if byId[e.id] then base[#base + 1] = byId[e.id] end
    end
    local ops, why = game.fuelOps({ pc = pc, pawn = pawn, ctx = ctx, vehicle = v.path, templates = refuel.CELLS,
        journal = fuelIo.journal, base = base, cells = game.baseFuelCells(pawn, base, refuel.CELLS) })
    if not ops then return nil, why end
    local s, whyNot = refuel.begin(ops)
    if not s then return nil, whyNot end
    fuel = { s = s, key = v.key, path = v.path, totem = totem, name = vehicles.label(v.class), lastTick = os.time() }
    return true
end

local function endFuel(f)
    local s = f.s
    fuelAfter[f.key] = { result = s.result, why = s.why }
    if s.stuck > 0 then
        log(string.format('%s: %d of your fuel cells could not be put back at once: they are in a storage of your base, tried again', f.name, s.stuck))
    end
    if s.stuckCell then log(f.name .. ': a fuel cell of the base is left in your backpack: put it back in a storage') end
    fuel = nil
end

local function baseRecords()
    local out, seen = {}, {}
    for _, sorter in ipairs(game.sorters()) do
        if sorter.totem and not seen[sorter.totem] then
            seen[sorter.totem] = true
            for _, r in ipairs(game.storages(sorter.totem)) do out[#out + 1] = r end
        end
    end
    return out
end

-- Every second, whether sorting is on or not: a session takes its next step, or (none, but cells still recorded as parked: a
-- crash, a world change) the player's cells are found again and put back. Only with the player on foot: seated, nothing is
-- touched, and the session goes on, or is undone, once they are on foot again.
local function fuelSecond(now)
    if not (fuel or fuelJournal) then return end
    local pc, pawn = game.player()
    if not pc or not game.onFoot(pc, pawn) then return end
    local ctx = game.context(pc, pawn)
    if not ctx then return end
    local env = { pc = pc, pawn = pawn, ctx = ctx, templates = refuel.CELLS, journal = fuelIo.journal }
    if fuel then
        local f = fuel
        env.vehicle = f.path
        env.fallbacks = function()
            local paths = {}
            for _, r in ipairs(game.storages(f.totem)) do
                if r.kind == 'storage' and not r.specialized and not r.own then paths[#paths + 1] = r.id end
            end
            return paths
        end
        local ops = game.fuelOps(env)
        if not ops then return end -- tried again next second
        if not cfg.service then
            refuel.abort(f.s, ops, 'the vehicle service was switched off')
        elseif now - f.lastTick > FUEL_STALE_S then
            refuel.abort(f.s, ops, 'interrupted')
        end
        f.lastTick = now
        local ok, state = pcall(refuel.step, f.s, ops)
        if not ok then
            log(f.name .. ': refuel error: ' .. tostring(state))
            pcall(refuel.abort, f.s, ops, 'error')
            state = 'done'
        end
        if state == 'done' then endFuel(f) end
        return
    end
    local entries = refuel.parse(readFile(FUEL_FILE))
    if #entries > 0 then
        env.base = baseRecords()
        local ops = #env.base > 0 and game.fuelOps(env)
        if ops then
            local back, _, missing = refuel.recover(entries, ops)
            if back > 0 then log(string.format('%d of your fuel cells that a refuel had parked are back in your backpack', back)) end
            if missing == 0 then
                fuelIo.journal(nil)
                fuelTries = 0
                return
            end
        end
        fuelTries = fuelTries + (ops and 1 or 0)
        if fuelTries < FUEL_TRIES then return end
        local lost = {}
        for _, e in ipairs(entries) do lost[#lost + 1] = string.format('%s %.1f (slot %d)', e.template, e.amount, e.slot) end
        log('your fuel cells that a refuel had parked were not all found again in your bases: ' .. table.concat(lost, ', '))
    end
    fuelIo.journal(nil)
    fuelTries = 0
end

-- One vehicle waiting in this base: ammunition, repair and fuel. Returns the number of things done.
local function serveVehicle(pc, pawn, ctx, v, list, byId, now)
    if fuel and fuel.key == v.key then return 0 end -- its refuel is going on: the rest waits
    local name = vehicles.label(v.class)
    local did, complete = 0, true
    local r, full = stockAmmo(ctx, pawn, v, list, byId)
    if r.moved and r.moved > 0 then
        did = did + 1
        log(string.format('%s: %d %s loaded', name, r.moved, r.name))
    end
    if r.failed then
        svcRetry[v.key] = now + SVC_RETRY_S
        log(string.format('%s: %s (tried again in a minute)', name, r.failed))
    end
    complete = complete and full
    local rep, whole = repairVehicle(pc, pawn, ctx, v, list, byId, now)
    if rep.wires then
        did = did + 1
        log(string.format('%s: %d part%s repaired with %d Welding Wire%s', name, rep.parts or 0, rep.parts == 1 and '' or 's', rep.wires, rep.wires == 1 and '' or 's'))
    end
    if rep.failed then
        svcRetry[v.key] = svcRetry[v.key] or (now + SVC_RETRY_S)
        log(string.format('%s: %s', name, rep.failed))
    end
    complete = complete and whole and not svcExpect[v.key]
    -- the fuel, last: how the last session ended; else a session (unless the tank was seen full when the player left it)
    local w = svc.waiting[v.key]
    if w and not w.fuelDone then
        local seen, after = fuelSeen[v.key], fuelAfter[v.key]
        fuelAfter[v.key] = nil
        if not vehicles.hasTank(v.class) then
            w.fuelDone = true
        elseif seen and seen >= 0.999 then
            w.fuelDone = true
        elseif after then
            if after.result == 'full' then
                w.fuelDone, did = true, did + 1
                log(name .. ': refuelled')
            elseif after.result == 'nodrain' then
                w.noDrain = (w.noDrain or 0) + 1
                if w.noDrain >= 2 then -- twice, no fuel taken and no word: the tank is full (or the game would not take the cell)
                    w.fuelDone = true
                    log(name .. ': no fuel taken: the tank is full, or the game did not take the fuel cell')
                else
                    svcRetry[v.key] = svcRetry[v.key] or (now + SVC_RETRY_S)
                end
            elseif after.result == 'cells' then
                log(name .. ': the base is out of fuel cells, the tank is not full (tried again when there are more)')
                svcRetry[v.key] = svcRetry[v.key] or (now + SVC_RETRY_S)
            else -- failed: a session moves the player's cells twice, so a failure that repeats waits long
                w.fuelFails = (w.fuelFails or 0) + 1
                local wait = w.fuelFails >= 3 and 10 * SVC_RETRY_S or SVC_RETRY_S
                log(string.format('%s: refuel stopped: %s (tried again in %d minute%s)', name, tostring(after.why), wait // 60, wait == 60 and '' or 's'))
                svcRetry[v.key] = svcRetry[v.key] or (now + wait)
            end
        elseif not fuel then
            local started, why = startFuel(pc, pawn, ctx, v, w.totem, list, byId)
            if started then
                did = did + 1
            elseif why ~= 'busy' and why ~= w.fuelWhy then
                w.fuelWhy = why
                log(string.format('%s: refuel postponed: %s', name, tostring(why)))
            end
        end
    end
    complete = complete and (w == nil or w.fuelDone == true)
    if complete then
        service.finish(svc, v.key)
        svcServed[v.key] = true
        fuelSeen[v.key] = nil
        log(string.format('%s: serviced', name))
    end
    return did
end

-- The base's waiting vehicles, if it has a Vehicle Service Crane. Returns the number of things done.
local function serviceBase(pc, pawn, totem, list, byId)
    if not (cfg.service and svcCranes[totem]) then return 0 end
    local now = os.time()
    local ctx
    local done = 0
    for _, v in ipairs(service.waitingIn(svc, svcSeen)) do
        if v.base == totem and not v.seated and not v.attached and (svcRetry[v.key] or 0) <= now then
            ctx = ctx or game.context(pc, pawn)
            if not ctx then return done end
            local ok, did = pcall(serveVehicle, pc, pawn, ctx, v, list, byId, now)
            if ok then
                done = done + did
            else
                svcRetry[v.key] = now + SVC_RETRY_S
                log('vehicle service error: ' .. tostring(did) .. ' (tried again in a minute)')
            end
        end
    end
    return done
end

local runMoves -- below: a round's moves

-- A storage-like target's items, copied (plan.lua and feed.lua change them), with their catalog entries added. nil if
-- unreadable.
local function readTarget(pawn, t, catalog)
    local items = game.items(pawn, t.inv)
    if not items then return nil end
    local copy = {}
    for i, it in ipairs(items) do
        copy[i] = { slot = it.slot, id = it.id, template = it.template, count = it.count }
        if not catalog[it.template] then catalog[it.template] = game.catalogEntry(pawn, it.template, it.id) end
    end
    return copy
end

-- What goes into a Trash Bin: the scrap while "Recycle scrap" is on, and the Trash chests' items (lists.trashSet); nil when
-- nothing does. Kept until the rules or the setting change (the bins' loop asks every 100 ms).
local trashCache = {}
local function trashWanted()
    if trashCache.rules ~= chestRules or trashCache.scrap ~= cfg.scrap then
        trashCache = { rules = chestRules, scrap = cfg.scrap, set = lists.trashSet(chestRules, cfg.scrap and feed.SCRAP or nil) }
    end
    return trashCache.set
end

-- The base's Trash Bin that trash goes into: of its closed bins the one nearest a Recycler (feed.scrapBin), with its items
-- read (and added to byId). nil when there is none to use, then also how many bins the base has.
local function trashBin(pawn, totem, catalog, byId)
    local bins = game.baseBins(totem)
    if #bins == 0 then return nil, 0 end
    for _, r in ipairs(game.recyclers()) do
        if r.totem == totem then
            for _, b in ipairs(bins) do
                local d = b.x and math.sqrt((b.x - r.x) ^ 2 + (b.y - r.y) ^ 2 + (b.z - r.z) ^ 2)
                if d and (not b.nearest or d < b.nearest) then b.nearest = d end
            end
        end
    end
    local target = feed.scrapBin(bins)
    if target then
        target.items = readTarget(pawn, target, catalog)
        if target.items then
            byId[target.id] = target
            return target, #bins
        end
    end
    return nil, #bins
end

local trashTold = {} -- base -> the Trash list was reported to have no bin to use (until it has one)

-- Generators, scrap and trash (Scripts/feed.lua): the base's generators, wind turbines and windtraps get what they burn
-- from its storage, filled to the brim; its scrap and what the Trash chests name go into one of its Trash Bins (the one
-- nearest a Recycler), which recycles it once the player is next to the Recycler. All are moves like the sorter's (adds the
-- targets to byId). Returns the number of moves made and the first refusal's reason, or nil.
local function feedBase(pc, pawn, totem, list, catalog, byId)
    local moves = {}
    local avoid
    local targets = {}
    if cfg.generators or cfg.coolers then
        for _, m in ipairs(game.machines(totem, feed.rows(cfg.generators, cfg.coolers))) do
            m.items = readTarget(pawn, m, catalog)
            if m.items then
                targets[#targets + 1] = m
                byId[m.id] = m
            end
        end
    end
    local target
    local wanted = trashWanted()
    if wanted then
        local bins
        target, bins = trashBin(pawn, totem, catalog, byId)
        if not target and not trashTold[totem] and bins == 0 and lists.holdsAny(list, chestRules.trash) then
            trashTold[totem] = 'none'
            log('Trash chests: this base has no Trash Bin, so what they name stays where it is')
        elseif target or bins > 0 then
            if trashTold[totem] == 'none' then trashTold[totem] = nil end
        end
    end
    if #targets == 0 and not target then return 0, nil end
    avoid = standingRefusals(byId)
    for _, mv in ipairs(feed.feedMoves(targets, list, catalog, cfg.bestFirst, avoid, wanted)) do moves[#moves + 1] = mv end
    local scrap = feed.scrapMoves(target, list, catalog, avoid, wanted)
    for _, mv in ipairs(scrap) do moves[#moves + 1] = mv end
    if target and next(chestRules.trash) then
        -- trash that nothing could take: the bin has no room for it (or the game refused it there before)
        local waiting = #scrap == 0 and lists.holdsAny(list, chestRules.trash)
        if waiting and trashTold[totem] ~= 'full' then
            trashTold[totem] = 'full'
            log('Trash chests: the base\'s Trash Bin has no room for what they name (or the game refused it there), so it waits in the storages')
        elseif not waiting and trashTold[totem] == 'full' then
            trashTold[totem] = nil
        end
    end
    if #moves == 0 then return 0, nil end
    return runMoves(pc, pawn, moves, catalog, byId)
end

-- Deathstills (Scripts/feed.lua): an idle one of the base gets a corpse from its storage, wherever the player is in the
-- world (the user, 2026-12-06: "it has to work from far away"). A deathstill has no storage of its own: the corpse goes
-- into the backpack, and the deathstill window's own request takes it from there, sent with the player's character
-- next to the deathstill for that instant (game.depositCorpse). A corpse not taken goes back to a storage, and that
-- deathstill is asked again after DEATHSTILL_RETRY_S. One paused because the base's water storage is full refuses
-- every corpse: it isn't asked at all. Returns the number of corpses deposited.
local DEATHSTILL_RETRY_S = 30
local deathstillWait = {} -- deathstill path -> when it may be asked again
local deathstillTold = {} -- deathstill path -> its refusal was logged (until one is taken)
local waterTold = {} -- base -> its paused deathstills were logged (until none is paused)
-- Corpses no storage would take back, waiting in the backpack: item id -> { totem, it, fromId }. (Right after a load the
-- game's limits are its defaults for minutes, and a storage holding more than they allow refuses anything: the user's
-- Medium Storage Container, 152 stacks in it, 2026-12-07.) Tried again every round. Item ids are handed out anew at
-- every load, so a new world forgets them.
local stranded = {}

-- Puts a corpse (it) back in a storage: the one it came from (fromId), else another storage of the base with room for
-- it. Returns that storage, or nil.
local function giveBack(ctx, pawn, it, fromId, list, byId)
    local from = byId[fromId]
    if from and game.move(ctx, it.id, from.inv) then return from end
    for _, s in ipairs(list) do
        local to = s.kind == 'storage' and not s.specialized and s.id ~= fromId and byId[s.id]
        if to and not to.own and game.fits(pawn, to, it) and game.move(ctx, it.id, to.inv) then return to end
    end
    return nil
end

-- Tries again to put this base's stranded corpses back (whether or not deathstills are fed). Not while the backpack
-- can't be read (you are in a vehicle): they wait. Returns how many went back.
local function returnStranded(pc, pawn, totem, list, byId)
    if next(stranded) == nil then return 0 end
    local backpack = game.backpack(pawn)
    local ctx = backpack and game.context(pc, pawn)
    if not ctx then return 0 end
    local n = 0
    for id, s in pairs(stranded) do
        if s.totem == totem then
            local held = game.contains(backpack, id)
            if held == false then
                stranded[id] = nil -- not there any more: taken after all, or you put it away
            elseif held then
                local to = giveBack(ctx, pawn, s.it, s.fromId, list, byId)
                if to then
                    stranded[id] = nil
                    n = n + 1
                    log('deathstill: the corpse left in your backpack is back in ' .. to.label)
                end
            end
        end
    end
    return n
end

local function feedDeathstills(pc, pawn, totem, list, byId)
    local now = os.time()
    local all = game.deathstills(totem)
    local paused = 0
    for _, d in ipairs(all) do
        if d.waterFull and not d.deposited then paused = paused + 1 end
    end
    if paused == 0 then
        waterTold[totem] = nil
    elseif not waterTold[totem] then
        waterTold[totem] = true
        log(string.format('deathstill: the base\'s water storage is full, so %d deathstill%s paused and get no corpse until some water is used',
            paused, paused == 1 and ' is' or 's are'))
    end
    if next(stranded) ~= nil then return 0 end -- a corpse still waits in the backpack: no more taken out until it is back
    local idle = feed.idleDeathstills(all, deathstillWait, now)
    if #idle == 0 then return 0 end
    local corpses = feed.corpses(list)
    if #corpses == 0 then return 0 end
    local backpack = game.backpack(pawn)
    local ctx = backpack and game.context(pc, pawn)
    if not ctx then return 0 end
    local done = 0
    for _, d in ipairs(idle) do
        local c = table.remove(corpses, 1)
        if not c then break end
        local from = byId[c.s.id]
        if game.freeSlots(backpack) < 1 or not game.move(ctx, c.it.id, backpack) then -- refused: it stays where it is
            deathstillWait[d.key] = now + DEATHSTILL_RETRY_S
            if not deathstillTold[d.key] then
                deathstillTold[d.key] = true
                log('deathstill: no room in your backpack for a corpse')
            end
            break
        end
        local sent, why = game.depositCorpse(ctx, d.actor)
        local held = game.contains(backpack, c.it.id) -- nil: the backpack can't be read, so not known to be gone
        if held == false then
            done = done + 1
            deathstillTold[d.key] = nil
            if cfg.logMoves then log('deposited: 1 Corpse from ' .. from.label .. ' in a deathstill') end
        else
            local to = held and giveBack(ctx, pawn, c.it, c.s.id, list, byId)
            deathstillWait[d.key] = now + DEATHSTILL_RETRY_S
            if not to then
                stranded[c.it.id] = { totem = totem, it = c.it, fromId = c.s.id }
                log('deathstill: a corpse is waiting in your backpack (' .. from.label .. ' would not take it back, nor did the'
                    .. ' base\'s other storages); tried again every round')
                break
            elseif not deathstillTold[d.key] then
                deathstillTold[d.key] = true
                log('deathstill: ' .. (sent and 'refused a corpse' or ('could not ask for a corpse: ' .. tostring(why)))
                    .. (to ~= from and (', put in ' .. to.label .. ' (' .. from.label .. ' had no room for it)') or '')
                    .. '; tried again every ' .. DEATHSTILL_RETRY_S .. ' s')
            end
        end
    end
    return done
end

-- Whether this game's item functions are the ones the mod knows, and if not, why: asked when a map has loaded (checkGame, below). Until
-- then nothing here touches an item. The hooks, the key and the loops are registered while the game starts, and ask this first.
local ready, why = false, 'no map has loaded yet'
local parkrun -- the favorites set aside for the game's Quick Deposit (Scripts/parkrun.lua), made below once the favorites are known
local markers -- the Blacklist and Trash chests' items set aside while the game pays from the chests (the same), made below
-- A journal of an earlier game is waiting to be returned: the favorites an earlier version set aside in the trading inventory must not be swept
-- as a failed move's stacks.
local function parkBusy() return parkrun ~= nil and parkrun.busy() end

local unreadTold = false -- the specialized storages' rules were reported unreadable (until they are read)

-- Sorts one base. Returns the number of moves made and nil, or that number and the first refusal's reason.
local function sortBase(pc, pawn, totem)
    local stores, unread = game.storages(totem)
    if unread > 0 and not unreadTold then
        log(string.format('%d specialized storage(s) left alone: the game\'s list of what they take could not be read (tried again soon)', unread))
    end
    unreadTold = unread > 0
    -- what a failed move left in the staging inventory: sorted like an output's (not while favorites are set aside in it: parkBusy)
    local left = not parkBusy() and game.leftovers(pawn)
    if left then stores[#stores + 1] = left end
    local unloading = {} -- this base's parked vehicles due: { d, rec (their cargo as an output), before (its stacks) }
    for _, d in ipairs(S.due) do
        local rec = d.totem == totem and game.vehicleCargo(d.path, d.label)
        if rec then
            stores[#stores + 1] = rec
            unloading[#unloading + 1] = { d = d, rec = rec, before = #(game.items(pawn, rec.inv) or {}) }
        end
    end
    local list, catalog, byId = readStorages(pawn, stores)
    local done, first = 0, nil
    if cfg.generators or cfg.coolers or trashWanted() then
        local n, why = feedBase(pc, pawn, totem, list, catalog, byId)
        done, first = done + n, first or why
        if n > 0 then list, catalog, byId = readStorages(pawn, stores) end
    end
    if returnStranded(pc, pawn, totem, list, byId) > 0 then list, catalog, byId = readStorages(pawn, stores) end
    if cfg.deathstills then
        if feedDeathstills(pc, pawn, totem, list, byId) > 0 then list, catalog, byId = readStorages(pawn, stores) end
    end
    if cfg.service then
        local n = serviceBase(pc, pawn, totem, list, byId)
        done = done + n
        if n > 0 then list, catalog, byId = readStorages(pawn, stores) end
    end
    if not cfg.enabled then return done, first end
    -- a round whose input is the last one's, which found nothing to move, finds nothing again (plan.signature): the planner is skipped
    local names, avoid, sums = game.itemNames(), standingRefusals(byId), {}
    for id, s in pairs(byId) do sums[id] = game.checksum(s.inv) end
    local held = {}
    for id in pairs(heldCells()) do held[#held + 1] = tostring(id) end
    table.sort(held)
    local extra = { table.concat(held, ',') }
    for _, kind in ipairs({ 'black', 'trash' }) do
        local set = {}
        for template in pairs(chestRules[kind]) do set[#set + 1] = template end
        table.sort(set)
        extra[#extra + 1] = table.concat(set, ',')
    end
    local signature = plan.signature(list, sums, catalog, cfg.moves, names, avoid, table.concat(extra, ';'))
    local moves = {}
    if S.idle[totem] ~= signature then
        moves = plan.plan(list, catalog, cfg.moves, names, avoid)
        S.idle[totem] = #moves == 0 and signature or nil
    end
    if #moves > 0 then
        local n, why = runMoves(pc, pawn, moves, catalog, byId)
        done, first = done + n, first or why
    end
    finishVehicles(pawn, unloading, #moves >= cfg.moves)
    return done, first
end

-- Makes a round's moves. Returns the number made and nil, or that number and the first refusal's reason.
runMoves = function(pc, pawn, moves, catalog, byId)
    local ctx, why = game.context(pc, pawn)
    if not ctx then return 0, why end
    local done, failures, first = 0, 0, nil
    for _, mv in ipairs(moves) do
        local from, to = byId[mv.from], byId[mv.to]
        local inPlace = mv.from == mv.to -- two stacks of one item in one storage, merged
        local ok, how = game.moveStack(ctx, mv.id, mv.template, mv.count, to.inv, mv.partial and from.inv or nil, inPlace)
        local name = catalog[mv.template] and catalog[mv.template].name ~= '' and catalog[mv.template].name or mv.template
        if cfg.logMoves or not ok then
            local where = inPlace and ('in ' .. to.label) or ('from ' .. from.label .. ' to ' .. to.label)
            log(string.format('%s: %d %s %s', ok and how or ('FAILED, ' .. how), mv.count, name, where))
        end
        if ok then
            done = done + 1
        else
            refused[mv.template .. '\n' .. mv.to] = { sum = game.checksum(to.inv), at = os.time() }
            failures, first = failures + 1, first or how
            if failures >= MAX_FAILURES then break end
        end
    end
    return done, first
end

local promptOn = false
local call = game.call

-- ---- trash bins (Scripts/bin.lua): what is put in a bin is recycled once it is closed near a Recycler ------------
-- Two loops. Every bin.TICK_MS (100 ms) the bins found last are looked at again by path (a hash lookup each): a bin
-- just closed has its stacks recycled at once, several per tick while the game handles requests when they are sent.
-- Every second the bins and Recyclers are searched for again (FindAllOf) and each bin's title shows its status.
local BIN_REQUESTS_PER_TICK = 5 -- requests per tick at most: a move and a request each, kept off a single frame
local binState = bin.newState()
local binTick = 0
local known = { bins = {}, recyclers = {} } -- actor paths from the last search (no object is kept between ticks)
local warned = {}
local function warnOnce(text)
    if warned[text] then return end
    warned[text] = true
    log(text)
end

local function distance(ax, ay, az, bx, by, bz) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2) end

local function itemName(pawn, template, id)
    local e = game.catalogEntry(pawn, template, id)
    return e and e.name ~= '' and e.name or template
end

local function byKey(list, key)
    for _, x in ipairs(list) do if x.key == key then return x end end
    return nil
end

-- A bin's items, as a list of its own (game.items hands out its cache, and settle() takes recycled stacks off).
local function itemsOf(pawn, inv)
    local list = {}
    for i, it in ipairs(game.items(pawn, inv) or {}) do list[i] = it end
    return list
end

-- Each Recycler's distance from the player (r.dist), and each bin's base's nearest Recycler (b.nearest).
local function measure(pawn, bins, recyclers)
    local px, py, pz = game.position(pawn)
    for _, r in ipairs(recyclers) do r.dist = px and distance(px, py, pz, r.x, r.y, r.z) or math.huge end
    for _, b in ipairs(bins) do
        local x, y, z = game.position(b.actor)
        for _, r in ipairs(recyclers) do
            if x and r.totem == b.totem then
                local d = distance(x, y, z, r.x, r.y, r.z)
                if not b.nearest or d < b.nearest.dist then b.nearest = { recycler = r, dist = d } end
            end
        end
    end
end

-- The pending request's outcome, once known: a stack not recycled goes back into its bin. True when the next request
-- may go now (it was recycled or refused), false to wait (no answer yet, the Recycler busy or its output full).
local function settle(pc, pawn, bins, recyclers, now, held)
    local p = binState.pending
    local backpack = game.backpack(pawn)
    if not backpack then return false end
    local r = byKey(recyclers, p.recycler)
    if r then r.free, r.freeVolume = game.freeSlots(r.out), game.freeVolume(r.out) end
    local outcome = bin.check(binState, game.holds(backpack, p.id), now, binTick, r ~= nil and bin.tight(r))
    if not outcome then return false end
    local from = byKey(bins, p.bin)
    local name = itemName(pawn, p.template, p.id)
    if outcome == 'recycled' then
        if from then
            for i, it in ipairs(from.items) do if it.id == p.id then table.remove(from.items, i) break end end
        end
        if cfg.logMoves then log(string.format('recycled: %d %s from %s', p.count, name, from and from.label or game.BIN_NAME)) end
        return true
    end
    held.ctx = held.ctx or game.context(pc, pawn)
    local back = held.ctx and from and game.move(held.ctx, p.id, from.inv)
    if outcome == 'refused' or not back then
        log(string.format('the Recycler %s %d %s: %s', outcome == 'refused' and 'refused' or 'could not take', p.count,
            name, back and ('back in ' .. from.label) or 'left in your backpack'))
    end
    if outcome == 'full' then S.nextPass = math.min(S.nextPass, now) end -- a sorter empties the output right away
    return outcome == 'refused'
end

-- Recycles the next stacks: each into the backpack, then the Recycler's request; a request the game handled at once
-- lets the next one go in the same tick.
local function recycleSome(pc, pawn, bins, recyclers, now)
    local held = {}
    for _ = 1, BIN_REQUESTS_PER_TICK do
        if binState.pending and not settle(pc, pawn, bins, recyclers, now, held) then return end
        local job = bin.next(binState, bins, recyclers, now)
        if not job then return end
        local backpack = game.backpack(pawn)
        if not backpack or game.freeSlots(backpack) < 1 then
            binState.noRoom = now
            return
        end
        held.ctx = held.ctx or game.context(pc, pawn)
        if not held.ctx then return warnOnce('trash bins: the move command could not be made') end
        if not game.move(held.ctx, job.item.id, backpack) then
            -- no room for it (the backpack's volume), or it went elsewhere: make sure it is back in the bin
            if not game.holds(job.bin.inv, job.item.id) then game.move(held.ctx, job.item.id, job.bin.inv) end
            binState.noRoom = now
            return
        end
        if not game.recycle(held.ctx, job.recycler.actor, job.item.id, job.item.count) then
            game.move(held.ctx, job.item.id, job.bin.inv)
            return warnOnce('trash bins: the recycle request could not be made (has the game changed?)')
        end
        bin.sent(binState, job, binTick)
    end
    if binState.pending then settle(pc, pawn, bins, recyclers, now, held) end
end

-- Every bin tick: the known bins again (a bin just closed is noticed here), and their stacks recycled if any wait.
-- Scrap is recycled without the bin being opened and closed on it while "Recycle scrap" is on (the sorter puts it there).
local function binsTick()
    binState.always = trashWanted()
    if #known.bins == 0 then return end
    local now = os.time()
    local pc, pawn = game.player()
    if not pawn then return end
    local bins = {}
    for _, path in ipairs(known.bins) do
        local b = game.binAt(path)
        if b then
            b.items = itemsOf(pawn, b.inv)
            bins[#bins + 1] = b
        end
    end
    bin.observe(binState, bins)
    if not (binState.pending or bin.hasWork(binState, bins, now)) then return end
    local recyclers = {}
    for _, path in ipairs(known.recyclers) do recyclers[#recyclers + 1] = game.recyclerAt(path) end
    measure(pawn, bins, recyclers)
    recycleSome(pc, pawn, bins, recyclers, now)
end

-- Every second: the bins and Recyclers searched for again, and each bin's status in its title.
local function binsSecond()
    binState.always = trashWanted()
    local bins = game.bins()
    known.bins = {}
    for _, b in ipairs(bins) do
        known.bins[#known.bins + 1] = b.path
        pcall(game.fitCollision, b.actor, game.BIN_BOX) -- solid, and the construction tool can aim at it
    end
    if #bins == 0 then
        known.recyclers = {}
        return
    end
    local recyclers = game.recyclers()
    known.recyclers = {}
    for _, r in ipairs(recyclers) do known.recyclers[#known.recyclers + 1] = r.path end
    local _, pawn = game.player()
    if not pawn then return end
    for _, b in ipairs(bins) do b.items = itemsOf(pawn, b.inv) end
    measure(pawn, bins, recyclers)
    local now = os.time()
    for _, b in ipairs(bins) do pcall(game.setHeader, b.actor, b.label .. '\n' .. bin.status(binState, b, now)) end
end

-- ---- building with every base's storage (Scripts/supply.lua: its rules and its tick) ----------------------------------
-- Every SUPPLY_MS while the player builds inside one of their bases (a piece picked, its preview on the base's land):
-- when that piece's materials run low there, as the game counts them (the player's inventories and the base's
-- chests), they are brought from the player's other bases' chests and storage containers into this base's storage.
-- The game's own "Required Materials" then shows them, and building takes them as always (the user, 2026-12-03: "it
-- would be nice if [build from storage] worked with all the storages from all bases").
local SUPPLY_MS = 250
local LOANS_FILE = ROOT .. '/craftloans.txt' -- stacks lent for crafting, recorded before they move (supply.lua)
local loansIo = { save = function(text) return saveText(LOANS_FILE, text) end }
local function newSupplyState()
    local st = supply.newState()
    st.io = loansIo
    local f = io.open(LOANS_FILE, 'r')
    if f then
        st.pending = supply.parseLoans(f:read('a'))
        f:close()
        if #st.pending > 0 then
            log(string.format('crafting: %d stack(s) lent in an earlier session go home once no crafting window is open', #st.pending))
        end
    end
    return st
end
local sup = newSupplyState()

-- Crafting with every base's storage (Scripts/supply.lua): the recipe the window shows, from the game's own
-- CraftingPanel:OnRecipeSelected; and its buttons clicked (Craft, Max, Craft Amount), hooked before the game acts, which
-- lend the materials at once. Keys call none of these (live 2026-12-03): supply.craftTick lends ahead for them.
do
    local function order(self)
        if not (ready and game.hookPanel(self)) then return end -- the personal crafting window's button: none of ours
        if markers then pcall(markers.tick) end -- the Blacklist and Trash chests' items away before the game takes its materials
        local ok, err = pcall(supply.order, game, cfg, sup, log, warnOnce, os.time())
        if not ok then warnOnce('crafting with every base\'s storage: error: ' .. tostring(err)) end
    end
    local hooks = {
        { 'CraftingPanel:OnRecipeSelected', function(self, id)
            if not (ready and game.hookPanel(self)) then return end -- the personal crafting window (no fabricator) selects too: none of ours
            local rec
            pcall(function()
                local v = id:get()
                rec = { recipe = v.RecipeId.Name:ToString(), quality = v.QualityLevel }
            end)
            supply.recipeSelected(sup, rec)
            if markers then pcall(markers.tick) end -- (a window just drawn: its base is the one the game pays from)
            local ok, err = pcall(supply.craftBefore, game, cfg, sup, rec) -- its counts before the game draws it
            if not ok then warnOnce('crafting with every base\'s storage: error: ' .. tostring(err)) end
        end, function(self) -- after the game drew it: put right if anything still differs
            if not (ready and game.hookPanel(self)) then return end
            local ok, err = pcall(supply.craftNow, game, cfg, sup, log, warnOnce)
            if not ok then warnOnce('crafting with every base\'s storage: error: ' .. tostring(err)) end
        end },
        { 'CraftingPanel:OnCraftButtonUsed', order },
        { 'CraftingPanel:OnCraftOneButtonUsed', order },
        { 'CraftingPanel:OnCraftMaxButtonUsed', order },
        { 'CraftingPanel:OnCraftAmountButtonUsed', order },
    }
    local failed = {}
    for _, h in ipairs(hooks) do
        if not pcall(RegisterHook, '/Script/DuneSandbox.' .. h[1], h[2], h[3]) then failed[#failed + 1] = h[1] end
    end
    if #failed > 0 then log('crafting with every base\'s storage: could not hook ' .. table.concat(failed, ', ')) end
end

-- ---- the Storage Terminal (Scripts/terminal.lua): every base's storage in one window ---------------------------------
-- Every TERMINAL_MS: an open terminal gathers every stack of every base into itself; closed, it sends each one back.
-- What it gathered is recorded in terminal.txt (the mod's folder, kept by the launcher on updates) before it moves, so a
-- crash or a reload while it is open still sends everything home.
local TERMINAL_MS = 100
local TERMINAL_FILE = ROOT .. '/terminal.txt'
local tstate = terminal.newState()
do
    local f = io.open(TERMINAL_FILE, 'r')
    if f then
        local text = f:read('a')
        f:close()
        tstate.records, tstate.saved = terminal.parse(text), text
        local n = 0
        for _ in pairs(tstate.records) do n = n + 1 end
        if n > 0 then log(string.format('Storage Terminal: %d stack(s) recorded as away from home: they go back once the terminal is seen closed', n)) end
    end
end
local terminalIo = {
    save = function(text)
        if text == '' then
            os.remove(TERMINAL_FILE)
            return true
        end
        local tmp = TERMINAL_FILE .. '.tmp'
        local f = io.open(tmp, 'w')
        if not f then return false end
        f:write(text)
        f:close()
        os.remove(TERMINAL_FILE) -- rename doesn't replace a file on Windows
        return os.rename(tmp, TERMINAL_FILE) ~= nil
    end,
}

-- Reads the Blacklist and Trash chests of every base the player may use again (Scripts/lists.lua) into chestRules, and says so
-- in the log when the lists change. With "Blacklist and Trash chests" off the rules are empty, and the chests are left alone.
local rulesText, rulesUnreadTold
local function refreshRules(pawn)
    local chests, unread = {}, 0
    if cfg.chestLists then chests, unread = game.listChests(pawn) end
    parkChests = {}
    for _, c in ipairs(chests) do parkChests[#parkChests + 1] = { key = c.key, id = c.id, list = c.list, base = c.base } end
    if unread > 0 then
        -- a list chest that could not be read just now (an item of it not readable yet) must not make its kinds leave the lists for a
        -- round: the sorter would move blacklisted items and leave trash alone. The lists as they were stay.
        if not rulesUnreadTold then
            rulesUnreadTold = true
            log(string.format('Blacklist and Trash chests: %d list chest%s could not be read, so the lists stay as they were until it can', unread,
                unread == 1 and '' or 's'))
        end
        return chestRules
    end
    rulesUnreadTold = nil
    local old = chestRules
    chestRules = lists.rules(chests, markers and markers.held() or nil) -- what is set aside still counts
    local change, removed = lists.diff(old, chestRules, game.itemName)
    local text = lists.hasAny(chestRules) and lists.summary(chestRules) or nil
    if change or text ~= rulesText then
        rulesText = text
        local line = 'Blacklist and Trash chests: ' .. (text or 'no items listed') .. (change and (' (' .. change .. ')') or '')
        local back = markers and markers.backAt
        if removed and back and os.time() - back <= 300 then
            line = line .. string.format('; items were put back into the list chests %d s ago: one used up by the game would show like this', os.time() - back)
        end
        log(line)
    end
    return chestRules
end

local function pass()
    local pc, pawn = game.player()
    if not pawn then return end
    refreshRules(pawn)
    local seen = {}
    for _, sorter in ipairs(game.sorters()) do
        if sorter.totem and not seen[sorter.totem] then
            seen[sorter.totem] = true
            local done, stopped = sortBase(pc, pawn, sorter.totem)
            S.moved = S.moved + done
            if stopped then error(stopped, 0) end
        end
    end
end

-- ---- start -------------------------------------------------------------------------------------------------------
local about = manifest()
do -- what the game says when a refuel call ends (the vehicle's fuel after the cell was used up)
    local hooked, hookWhy = game.hookRefuel()
    if not hooked then log('refuel: the game\'s answer to a refuel could not be hooked (' .. tostring(hookWhy) .. '): a full tank is read from the cell instead') end
end
-- mod.ini changed (the NBS Settings menu or Mod Settings wrote it): read it again and apply it.
local function applySettings()
    loadSettings()
    S.nextPass = 0
    log('settings applied: ' .. settingsText())
    return true
end
local menu = NBS.new({
    id = 'StorageSorter', name = 'Storage Sorter', version = about.version, author = about.author,
    folder = ROOT:match('([^/]+)$'), ini = 'mod.ini', onApply = applySettings,
})
-- Mod Settings (NckDotCom's menu), when installed: same file, same apply.
-- (the link is WiseCore's: Scripts/shared/mod_settings_link.lua, found by NativeSharedFolder)
local linked, linkWhy = pcall(function()
    dofile(NativeSharedFolder() .. '/mod_settings_link.lua').start({ id = 'StorageSorter', root = ROOT, log = log, onApply = applySettings })
end)
if not linked then log('Mod Settings link: ' .. tostring(linkWhy)) end

-- The check behind `ready`, made when a map has loaded, until it passes: the game has made all its own classes and functions before it
-- opens any map. Made once while the mods load (up to 1.9.3), it could come before the game was done, and the sorter then stayed off until
-- the game was closed (a reporter's log, 2026-12-22: "an item accessor has changed" at one start, fine at the next, same game file).
local function checkGame()
    if ready then return end
    if nativeLoaded then
        ready, why = game.init(N)
    else
        ready, why = false, 'WiseCore\'s native.lua did not load (' .. tostring(N) .. '): is WiseCore installed and up to date?'
    end
    pcall(menu.status, menu, ready and 'on' or 'error', ready and '' or why)
    log(string.format('ready (%s): %s%s', about.version, settingsText(), ready and '' or ('; NOT SORTING: ' .. tostring(why))))
end

-- ---- looks (Scripts/looks.lua): the container or a character standing at the sorter ------------------------------
local L = { list = looks.list(), chosen = looks.parse(readFile(LOOKS_FILE)), shown = {}, at = {} }

local function keyOf(actor)
    local x, y, z = game.position(actor)
    return x and looks.key(x, y, z) or nil
end

local function saveLooks()
    local f, err = io.open(LOOKS_FILE, 'w')
    if not f then return log('could not write looks.txt: ' .. tostring(err)) end
    f:write(looks.serialize(L.chosen))
    f:close()
end

-- Shows each sorter's chosen look (once per change: a character is spawned, the container hidden), and removes the
-- characters of sorters that are gone. Characters are display only, so they are made again after every load. A
-- sorter the player moved takes its look along (looks.follow); its character is made again where it now stands.
local function applyLooks(sorters)
    local seen = {}
    for _, sorter in ipairs(sorters) do
        local key = keyOf(sorter.actor)
        local id = sorter.entity or call(function() return sorter.actor:GetAddress() end)
        if key and id and looks.follow(L.chosen, L.at, id, key) then saveLooks() end
        if key then
            seen[key] = true
            local want = L.chosen[key] or ''
            if want ~= '' and looks.position(L.list, want) == 1 then want = '' end -- no longer a look: the container
            local cur = L.shown[key]
            local stale = cur and cur.path and not game.exists(cur.path)
            if not cur or cur.look ~= want or stale then
                if cur and cur.path then game.removeLook(cur.path) end
                local path = want ~= '' and game.spawnLook(sorter.actor, want) or nil
                game.showContainer(sorter.actor, path == nil)
                L.shown[key] = { look = want, path = path }
                if want ~= '' and not path then log('could not show the look ' .. want .. ' (the container stays)') end
            end
        end
    end
    for key, cur in pairs(L.shown) do
        if not seen[key] then
            if cur.path then game.removeLook(cur.path) end
            L.shown[key] = nil
        end
    end
end

-- What a window could not do, told on screen (the log has it when that fails too).
local function tellOf(what)
    return function(text)
        text = what .. ': ' .. text
        if not game.showMessage(text) then log(text) end
    end
end

-- E: a window with the pictures of the looks (WiseCore's shared window.lua; the user, 2026-12-25). A click shows that look.
local LOOKS_WIDTH, LOOKS_COLUMNS, LOOKS_HEIGHT, LOOKS_PICTURE = 1026, 9, 150, 104 -- px

local function chooseLook(actor)
    local key = keyOf(actor)
    if not key then return end
    local groups = looks.groups(L.list, ROOT .. '/Icons/Looks')
    for _, g in ipairs(groups) do g.columns, g.height, g.icon, g.fullColor = LOOKS_COLUMNS, LOOKS_HEIGHT, LOOKS_PICTURE, true end
    local tell = tellOf('Looks')
    local opened, reason = window.open({ title = 'Storage Sorter',
        hint = 'It shows ' .. L.list[looks.position(L.list, L.chosen[key])].name .. '. Choose another look.', width = LOOKS_WIDTH, groups = groups,
        onPick = function(path)
            L.chosen[key] = path
            saveLooks()
            applyLooks(game.sorters())
        end, onFail = tell })
    if not opened then tell(reason) end
end

-- Hold E: the storage report of the sorter's base, in a window (WiseCore's shared window.lua; the user, 2026-12-25; plan.report).
local REPORT_WIDTH = 560 -- px

local function showReport(actor)
    if not ready then return end -- the prompt's title says why
    local _, pawn = game.player()
    if not pawn then return end
    local tell = tellOf('Storage report')
    local totem = call(function() return actor.m_TotemOwnerEntityId.m_Id end)
    if not totem or totem == 0 then return tell('this sorter is not in a base') end
    local list, catalog = readStorages(pawn, game.storages(totem))
    local rows = plan.report(list, catalog, game.itemNames())
    if #rows == 0 then return tell('no storages in this base') end
    local opened, reason = window.open({ title = 'Storage report', hint = 'Volume used and held by the storages of each name.',
        width = REPORT_WIDTH, groups = { { rows = rows } }, onFail = tell })
    if not opened then tell(reason) end
end

local function onUse(line, actor)
    if line == 'report' then return showReport(actor) end
    if line == 'look' then return chooseLook(actor) end
end

-- The Vehicle Service Crane's one prompt line: the game shows a piece's title only with a line under it, so the crane
-- keeps one (hold E, no effect) that says what the service is doing in its base.
local function craneText(actor)
    local totem = game.call(function() return actor.m_TotemOwnerEntityId.m_Id end)
    local n = 0
    for _, w in pairs(svc.waiting) do
        if w.totem == totem then n = n + 1 end
    end
    if not cfg.service then return 'Vehicle service is off' end
    if n == 0 then return 'Vehicle service: ready' end
    return string.format('Servicing %d vehicle%s', n, n == 1 and '' or 's')
end

local function lookText(actor)
    local key = keyOf(actor)
    local at = looks.position(L.list, key and L.chosen[key])
    return string.format('Look %d/%d: %s', at, #L.list, L.list[at].name)
end

-- The sorter's status (in its prompt's title).
local function statusText(actor)
    if not ready then return 'Not sorting: ' .. tostring(why) end
    if not call(function() return actor.m_TotemOwnerEntityId.m_Id ~= 0 end) then return 'Not in a base: build it inside one' end
    if not cfg.enabled then return 'Sorting is off (settings)' end
    if S.moved == 0 then return 'Sorting this base' end
    return string.format('Sorting: %d stack%s moved', S.moved, S.moved == 1 and '' or 's')
end
-- ---- favorite items (Scripts/favorites.lua, Scripts/favoriteui.lua) -----------------------------------------------------
-- A favorite is known by its database id (it lasts: slots, other inventories and restarts do not change it), kept in favorites.txt.
local favStore = favorites.parse(readFile(FAVORITES_FILE))

-- The database id (text) and the name of an item by its entity id, or nil when it cannot be read.
local function favoriteKeyOf(pawn, id)
    local d = ready and game.item(pawn, id)
    if not d then return nil end
    local key = favorites.idOf(d.db)
    if not key then return nil end
    return key, d.template
end

-- Whether the item is a favorite, or nil when it cannot be read.
local function isFavorite(id)
    local _, pawn = game.player()
    if not pawn then return nil end
    local key, template = favoriteKeyOf(pawn, id)
    if not key then return nil end
    return favorites.has(favStore, key, template)
end

-- Marks the item, or unmarks it; returns whether it is a favorite now, or nil when it cannot be read.
local function toggleFavorite(id)
    local _, pawn = game.player()
    if not pawn then return nil end
    local key, template = favoriteKeyOf(pawn, id)
    if not key then return nil end
    local now = favorites.toggle(favStore, key, template)
    if not saveText(FAVORITES_FILE, favorites.serialize(favStore)) then
        log('favorites: favorites.txt could not be written (the change holds until the game closes)')
    end
    log(string.format('favorite: %s %s (id %s), %d favorite%s', now and 'marked' or 'unmarked', template, key, favorites.count(favStore),
        favorites.count(favStore) == 1 and '' or 's'))
    return now
end

-- ---- favorites and the game's own Quick Deposit (Scripts/park.lua and Scripts/parkrun.lua) --------------------------------
-- The game's deposit cannot leave an item alone: the backpack's favorites are set aside in the bank when the tap completes
-- (before the game's code, which takes the items some 30 ms later) and put back by the loop at the end of this file.
parkrun = parkrunModule.favorites({
    park = park, game = game, file = PARK_FILE, log = log, read = readFile, save = saveText,
    keyOf = favoriteKeyOf, nameOf = game.itemName,
    isFavorite = function(key, template) return favorites.has(favStore, key, template) end,
})

-- The items of the Blacklist and Trash chests, set aside in the bank while a crafting window or a picked piece makes their base the one
-- the game pays from (it pays from the base's chests: a marker could be used up), and put back after.
markers = parkrunModule.markers({
    park = park, game = game, file = MARKERS_FILE, log = log, read = readFile, save = saveText,
    keyOf = favoriteKeyOf, nameOf = game.itemName,
    chests = function() return parkChests end,
    watch = function() return cfg.chestLists and #parkChests > 0 end,
    enabled = function() return cfg.chestLists end,
    use = function()
        local bases, why = {}, {}
        local crafting, building = game.craftBase(), game.buildingBase()
        if crafting then bases[crafting] = true why[#why + 1] = 'crafting window of base ' .. crafting end
        if building then bases[building] = true why[#why + 1] = 'piece picked in base ' .. building end
        return bases, table.concat(why, ', ')
    end,
})

-- ---- Quick Deposit on a Storage Terminal or a Dump (Scripts/deposit.lua has the rules) ---------------------------------
-- The tap (Scripts/prompt.lua) only notes the request; the loop below serves it, a few moves a tick.
local DEPOSIT_MS = 100
local dstate = deposit.newState()
local depositGame = setmetatable({ read = readStorages, names = game.itemNames, refusals = standingRefusals, run = runMoves,
    showMessage = game.showMessage, listRules = refreshRules, trashBin = trashBin,
    isFavorite = function(pawn, it)
        local key, template = favoriteKeyOf(pawn, it.id)
        return key ~= nil and favorites.has(favStore, key, template)
    end }, { __index = game })

local function quickDeposit(actor)
    if not (ready and cfg.quickDeposit) then return end
    local facts = game.depositFacts(actor)
    local kind = deposit.kind(facts, { terminalRow = game.TERMINAL_ROW, storageRows = game.STORAGE_ROWS,
        hasSorter = function(totem)
            for _, sorter in ipairs(game.sorters()) do
                if sorter.totem == totem then return true end
            end
            return false
        end })
    if kind then deposit.request(dstate, kind, facts.totem, facts.id) end
end

do
    local on, reason = window.start(log)
    if not on then log('no window for the looks and the storage report: ' .. reason) end
end
promptOn = prompt.install({
    isOurs = function(actor) return game.isSorter(actor) or game.isCrane(actor) end,
    textFor = function(line, actor)
        if game.isCrane(actor) then return craneText(actor) end
        return line == 'look' and 'Choose look' or 'Storage report'
    end,
    onUse = function(line, actor)
        if game.isCrane(actor) then return end -- the crane's one line only shows its status (and keeps its title on the prompt)
        return onUse(line, actor)
    end,
    log = log,
})
if not promptOn then log('a borrowed prompt class is missing: the sorter keeps the game\'s prompt (no status, no looks)') end
local okTap, tapErr = pcall(prompt.installQuickDeposit, quickDeposit, log, function() if ready then parkrun.before() end end)
if not okTap then log('Quick Deposit on the Terminal and Dump: the game\'s interactions could not be hooked: ' .. tostring(tapErr)) end

-- The tooltip's Favorite line and its key, and the Recycler and vendor windows without the favorites.
do
    local okUi, uiErr = pcall(favoriteui.install, { key = cfg.favoriteKey, favorite = isFavorite, toggle = toggleFavorite, log = log })
    if not okUi then log('favorites: ' .. tostring(uiErr)) end
    local okHide, hideErr = pcall(favoritehide.install, { log = log, active = function() return ready end, staticAt = game.staticAt, staticAtPointer = game.staticAtPointer, isFavorite = function(template, db)
        local key = favorites.idOf(db)
        return key ~= nil and favorites.has(favStore, key, template)
    end })
    if not okHide then log('favorites: ' .. tostring(hideErr)) end
end

-- World loads (the game's LoadMap: going back to the main menu and continuing, travelling). Item ids are handed out
-- again at every load, so nothing learned about the last world's items carries over (game.forgetWorld). Nothing runs
-- while a world loads.
local loading = false
if type(RegisterLoadMapPreHook) == 'function' and type(RegisterLoadMapPostHook) == 'function' then
    RegisterLoadMapPreHook(function() loading = true end)
    RegisterLoadMapPostHook(function()
        game.forgetWorld()
        refused = {}
        stranded = {}
        if binState.pending then log('a stack being recycled when the world changed may be in your backpack') end
        binState, known = bin.newState(), { bins = {}, recyclers = {} }
        dstate = deposit.newState()
        parkrun.reset() -- what was set aside is returned from the journal
        markers.reset()
        vstate, S.due, S.started = vehicles.newState(), {}, {} -- a new world: what is parked in it is settled
        -- a session in flight is dropped; cells it had parked stay recorded in fuelcells.txt and are found again (fuelSecond)
        fuel, fuelAfter, fuelSeen, fuelTries, svcServed = nil, {}, {}, 0, {}
        fuelJournal = readFile(FUEL_FILE) ~= nil
        -- a new world: loans of the last one are still recorded in craftloans.txt (by database id, which lasts):
        -- picked up again and sent home
        sup = newSupplyState()
        -- a new world: the terminal's records stay (they name items by database id, which lasts), the rest goes
        local records, saved = tstate.records, tstate.saved
        tstate = terminal.newState()
        tstate.records, tstate.saved = records, saved
        loading = false
        checkGame()
    end)
    log('started (' .. about.version .. '): the game is checked when a map has loaded')
else
    log('this UE4SS has no map load hooks: restart the game after loading another world, or the sorter misreads items')
    checkGame()
end

-- The favorites set aside for the game's Quick Deposit come back (Scripts/park.lua): a short loop, idle unless some are set aside.
do
    local parkFailed = false
    LoopInGameThreadWithDelay(50, function()
        if loading or not ready then return false end
        local ok, err = pcall(parkrun.step)
        if not ok and not parkFailed then
            parkFailed = true
            log('favorites: returning the set aside items failed: ' .. tostring(err))
        end
        return false
    end)
    -- The Blacklist and Trash chests' items: set aside while the game could pay from their base, put back after (idle without list chests).
    local markersFailed
    LoopInGameThreadWithDelay(100, function()
        if loading or not ready then return false end
        local ok, err = pcall(markers.tick)
        if not ok and markersFailed ~= tostring(err) then
            markersFailed = tostring(err)
            log('chest lists: setting items aside or putting them back failed: ' .. markersFailed)
        end
        return false
    end)
end

local linkFailed = false
LoopInGameThreadWithDelay(1000, function()
    if loading then return end
    local now = os.time()
    local linked, linkWhy = pcall(menu.step, menu)
    if not linked and not linkFailed then
        linkFailed = true
        log('NBS Settings link error: ' .. tostring(linkWhy))
    end
    do -- every second: the sorters' prompt lines and looks, so a new sorter shows them at once
        local sorters = game.sorters()
        -- only where a sorter stands: the Manage class is not loaded in a map without a base (the reporter's logs, Arrakeen) and finding it
        -- there costs two misses of 28 ms every second (their stutter once a second after travelling, 2026-12-14)
        local classes = promptOn and #sorters > 0 and prompt.classes()
        if classes then
            for _, sorter in ipairs(sorters) do
                pcall(game.setPrompts, sorter.actor, classes)
                -- the title: its name (the one given in Manage, so a character can be Alfred), its look, its status
                local name = game.customName(sorter.actor)
                pcall(game.setHeader, sorter.actor, (name ~= '' and name or 'Storage Sorter') .. '\n' .. lookText(sorter.actor)
                    .. '\n' .. statusText(sorter.actor))
            end
        end
        local okLooks, lookErr = pcall(applyLooks, sorters)
        if not okLooks then log('looks error: ' .. tostring(lookErr)) end
        -- the Vehicle Service Cranes' arms, claws and props (components are not saved: added again after every load), and no
        -- Use, Manage or Quick Deposit (its base, the Small Storage Container, offers them; the user, 2026-12-08): one line only, its status
        local okCranes, craneErr = pcall(function()
            for _, crane in ipairs(game.cranes()) do
                local fitted, fitWhy = game.fitCrane(crane.actor)
                if fitted then log('a Vehicle Service Crane got its arm, claws and props') elseif fitWhy then warnOnce("a Vehicle Service Crane's parts: " .. fitWhy) end
                local line = promptOn and prompt.class('report')
                game.setPrompts(crane.actor, line and { line } or {})
            end
        end)
        if not okCranes then warnOnce('crane error: ' .. tostring(craneErr)) end
    end
    if ready then -- every second, whether sorting is on or not: the trash bins found again, and their titles
        local okBins, binErr = pcall(binsSecond)
        if not okBins then warnOnce('trash bins error: ' .. tostring(binErr)) end
    end
    if ready then -- every second, whether sorting is on or not: a refuel session's next step, or the player's parked cells back
        local okF, fErr = pcall(fuelSecond, now)
        if not okF then warnOnce('refuel error: ' .. tostring(fErr)) end
    end
    if ready and (cfg.enabled or cfg.service) then -- every second: the vehicles (one parked after a trip starts a round at once)
        local okV, vErr = pcall(vehiclesSecond, now)
        if not okV then warnOnce('vehicles error: ' .. tostring(vErr)) end
    end
    -- a round: sorting, and the generators, deathstills and scrap, each when switched on
    local active = cfg.enabled or cfg.generators or cfg.coolers or cfg.deathstills or cfg.scrap or cfg.service or cfg.chestLists or next(stranded) ~= nil
    if not (ready and active) or now < S.nextPass then return end
    S.nextPass = now + cfg.interval
    if now >= S.nextStacks then
        S.nextStacks = now + STACKS_EVERY_S
        game.forgetStacks()
    end
    local ok, err = pcall(pass)
    if not ok then
        S.errors = S.errors + 1
        if err ~= S.lastError or S.errors % 100 == 1 then
            log('error (' .. S.errors .. '): ' .. tostring(err))
            pcall(menu.warn, menu, tostring(err))
        end
        S.lastError = err
    end
end)

-- The trash bins' own loop (bin.TICK_MS): closing a bin is noticed within it, and its stacks go at once.
LoopInGameThreadWithDelay(bin.TICK_MS, function()
    if loading or not ready then return end
    binTick = binTick + 1
    local ok, err = pcall(binsTick)
    if not ok then warnOnce('trash bins error: ' .. tostring(err)) end
end)

-- The Storage Terminal's loop (TERMINAL_MS): a window opened is noticed within it, and the gathering goes on there.
LoopInGameThreadWithDelay(TERMINAL_MS, function()
    if loading or not ready then return end
    local ok, err = pcall(terminal.step, game, tstate, terminalIo, log, os.time())
    if not ok then warnOnce('Storage Terminal error: ' .. tostring(err)) end
end)

-- Quick Deposit's loop (DEPOSIT_MS): a tap on a Storage Terminal or a Dump is served within it.
LoopInGameThreadWithDelay(DEPOSIT_MS, function()
    if loading or not ready or not dstate.job then return end
    local ok, err = pcall(deposit.step, depositGame, dstate, log)
    if not ok then
        dstate.job = nil
        warnOnce('Quick Deposit error: ' .. tostring(err))
    end
end)

-- Every frame while a crafting window is open (supply.watchTick): the game's own updates to the window's counts seen in
-- the frame they land, and the counts set again. A few byte comparisons a frame; nothing without a window.
LoopInGameThreadWithDelay(1, function()
    if loading or not ready or not sup.view then return end
    local ok, err = pcall(supply.watchTick, game, sup, warnOnce)
    if not ok then
        sup.view = nil
        warnOnce('crafting with every base\'s storage: error: ' .. tostring(err))
    end
end)

-- Building with every base's storage: its own loop (SUPPLY_MS), so a piece just picked is supplied at once. Cheap
-- while nothing is built (the player's build component read once); the other bases are read only when bringing.
LoopInGameThreadWithDelay(SUPPLY_MS, function()
    if loading or not (ready and (cfg.build or cfg.craft)) then return end
    local ok, err = pcall(supply.tick, game, cfg, sup, log, warnOnce, os.time())
    if not ok then warnOnce('building with every base\'s storage: error: ' .. tostring(err)) end
    ok, err = pcall(supply.craftTick, game, cfg, sup, log, warnOnce, os.time())
    if not ok then warnOnce('crafting with every base\'s storage: error: ' .. tostring(err)) end
end)

-- The Vehicle Service Crane's build preview: its arm, claws and props as ghosts beside the game's preview of its base (Scripts/cranepreview.lua).
-- The ghost code is WiseCore's (Scripts/shared/ghost.lua); without it the preview shows the base only, as before, and the rest works.
do
    local okGhosts, ghosts = pcall(function() return dofile(NativeSharedFolder() .. '/ghost.lua') end)
    if okGhosts and type(ghosts.new) == 'function' and type(ghosts.placeable) == 'function' and type(ghosts.handler) == 'function'
        and type(ghosts.verdict) == 'function' then
        cranepreview.install({ ghosts = ghosts, row = game.CRANE_ROW, layout = game.craneLayout, log = log })
    else
        log('the Vehicle Service Crane\'s build preview shows its base only: WiseCore\'s ghost.lua is not available ('
            .. (okGhosts and 'it is too old' or tostring(ghosts)) .. '), update WiseCore')
    end
end
