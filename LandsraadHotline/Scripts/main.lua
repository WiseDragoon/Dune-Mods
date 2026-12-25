-- Landsraad Hotline: a buildable station that calls a representative of a Landsraad house, or a Landsraad vendor, to the player's
-- base (WiseCore/pieces.lua; the build menu's Special section). Single-player.
--   E       Call: a window opens with the icons of the 25 houses and of the six vendors. A click on one closes it, the representative
--           appears over the projector as a hologram, and the game's own conversation with them starts, with the replies they give in
--           the cities. When it is over, they go.
--   hold F  Manage (the game's): switched off there, it draws no power; the name given there shows in the title
-- Without power its lights are off.
-- The representative is a copy of ours (shared/talk.lua), there only during a call. The station's desk is the piece's own model; the
-- projector and the buttons are drawn beside it on an actor of ours (shared/silent_view.lua), and in the build preview as ghosts
-- (shared/piece_preview.lua). Where everything stands: layout.lua; who can be called: representatives.lua; the window:
-- grid.lua; the look: hologram.lua.
local TAG = '[LandsraadHotline] '
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local CLASS = 'BP_SpiceSiloContainer_C' -- the game's class of the piece's base (the Small Storage Container)

local PASS_MS = 1000      -- the placed stations: prompt, title, projector and buttons, lights
local WATCH_MS = 250      -- a call under way, or its window; a station picked up by the Move tool
local RING_S = 0.5        -- the hologram stands there this long before the conversation starts
local ARRIVAL_TIMEOUT_S = 10 -- a representative the game puts together itself, not there by then, does not come
local LATE_S = 60
local START_TIMEOUT_S = 3 -- a conversation not open by then failed
local HANG_UP_S = 1       -- nothing of the call on screen for this long ends it (the reward window opens as the conversation closes)
local FAILS_TO_WARN = 3   -- passes in a row the projector may fail to show before it is reported (one can, right after placing)

local function log(text) print(TAG .. text .. '\n') end
local function call(f) local ok, v = pcall(f) if ok then return v end end

local function readFile(path)
    local f = io.open(path, 'r')
    if not f then return nil end
    local text = f:read('a')
    f:close()
    return text
end
local VERSION = (readFile(ROOT .. '/mod.json') or ''):match('"version"%s*:%s*"([^"]*)"') or '?'

-- The code this mod shares with others is WiseCore's (Scripts/shared). All of it is needed.
local shared = {}
for _, name in ipairs({ 'station', 'talk', 'silent_view', 'ghost', 'piece_preview', 'prompt_title' }) do
    local ok, file = pcall(function() return dofile(NativeSharedFolder() .. '/' .. name .. '.lua') end)
    if not ok then
        log(string.format('ready (%s); NOT WORKING: this WiseCore has no %s.lua, update WiseCore (%s)', VERSION, name, tostring(file)))
        return
    end
    shared[name] = file
end
local station, talk, view, ghosts = shared.station, shared.talk, shared.silent_view, shared.ghost
local layout = dofile(ROOT .. '/Scripts/layout.lua')
local reps = dofile(ROOT .. '/Scripts/representatives.lua')
local hologram = dofile(ROOT .. '/Scripts/hologram.lua')
local grid = dofile(ROOT .. '/Scripts/grid.lua')
local ROW, NAME = layout.piece.row, layout.piece.name

local warned = {}
local function warnOnce(key, text)
    if warned[key] then return end
    warned[key] = true
    log(text)
end
local function say(text)
    log(text)
    if not station.message(text) then log('(the message could not be shown on screen)') end
end

-- ---- the placed stations --------------------------------------------------------------------------------------------
local stations = {} -- id -> { address, view (its actor's path), lit (its lights are on), fails, boxed }
local loading = false
local prompt

local function setTitle(actor)
    shared.prompt_title.set(call(function() return actor.m_InteractionsComponent end), station.customName(actor) or NAME)
end

local function carried(address) return ghosts.carried()[address] == true end

local function pass()
    local seen = {}
    for _, p in ipairs(station.placed(CLASS, ROW)) do
        seen[p.id] = true
        local rec = stations[p.id] or { fails = 0 }
        stations[p.id] = rec
        rec.address = p.actor:GetAddress()
        if prompt then prompt.apply(p.actor) end
        setTitle(p.actor)
        if not rec.boxed then rec.boxed = station.fitPromptBox(p.actor, layout.promptBox) end
        if not (rec.view and view.update(rec.view, p, not carried(rec.address))) then
            local why
            rec.view, why = view.spawn(p.actor, p, layout.parts)
            rec.lit = true -- as the models come
            rec.fails = rec.view and 0 or rec.fails + 1
            if rec.fails == FAILS_TO_WARN then warnOnce('view', 'the projector and the buttons could not be shown: ' .. tostring(why)) end
        end
        -- no power, no lights
        local powered = station.powered(p.actor)
        if rec.view and rec.lit ~= powered then
            rec.lit = powered
            local done = view.light(rec.view, powered, layout.lights)
            log('the lights go ' .. (powered and 'on' or 'off') .. (done and '' or ', but not all of them could be changed'))
        end
    end
    for id, rec in pairs(stations) do
        if not seen[id] then
            view.remove(rec.view)
            stations[id] = nil
        end
    end
end

-- A station just picked up by the Move tool: its preview shows the whole of it, so its own projector goes at once.
local function hideCarried()
    if not next(stations) then return end
    local set = ghosts.carried()
    for _, rec in pairs(stations) do
        if set[rec.address] and rec.view then view.update(rec.view, nil, false) end
    end
end

-- ---- the call -------------------------------------------------------------------------------------------------------
-- The one under way: { station (its id), rep, spot, order (one the game puts together: talk.order), npc (the copy's path, once there), at,
-- startedAt, open, failed, retried, busy (a window of theirs is open), freeAt }.
local line = nil
local late = {} -- orders given up, { order, at } each: whoever still comes within LATE_S is sent away

local function hangUp(why)
    if line.npc then talk.remove(line.npc) else late[#late + 1] = { order = line.order, at = os.clock() } end
    log('the call to ' .. line.rep.name .. ' is over: ' .. why)
    line = nil
end

local REFUSALS = {
    off = 'The Landsraad Hotline is switched off. Hold F and switch it on.',
    short = 'The Landsraad Hotline has no power: your base uses more power than it produces.',
}

local function dress()
    line.at = os.clock()
    local dressed, why = hologram.dress(talk.speaker(line.npc))
    if not dressed then warnOnce('hologram', line.rep.name .. ' is shown without the hologram: ' .. tostring(why)) end
end

-- Whether a call can be made from a station now; what is in the way is said.
local function canCall(p)
    if line then return false end
    local free, busy = talk.free()
    if not free then log('no call: ' .. busy) return false end
    local powered, why = station.powered(p.actor)
    if not powered then say(REFUSALS[why]) end
    return powered
end

local function ring(p, rep)
    if not canCall(p) then return end
    local from = os.clock()
    local spot = { x = p.x, y = p.y, z = p.z + layout.FLOAT, yaw = p.yaw + 90 }
    local npc, order, failed
    if rep.row then
        order, failed = talk.order(rep.row)
    else
        npc, failed = talk.spawn(p.actor, spot, rep.body, rep.name, rep.shop and function(copy)
            if not reps.giveShop(copy, rep) then log(rep.name .. ' has no shop: it could not be given') end
        end)
    end
    if not (npc or order) then return say('The call to ' .. rep.name .. ' failed: ' .. tostring(failed) .. '.') end
    line = { station = p.id, rep = rep, spot = spot, npc = npc, order = order, at = from }
    if npc then dress() end
    log(string.format('calling %s (%d ms)', rep.title, math.floor((os.clock() - from) * 1000 + 0.5)))
end

-- The window that asks whom to call; `asking` is the station (its id) it was opened at.
local asking = nil
local function ask(p)
    if grid.isOpen() or not canCall(p) then return end
    local ok, why = grid.open({ title = station.customName(p.actor) or NAME, hint = 'Choose whom to call.', groups = reps.groups() })
    if not ok then return say('The list of houses could not be opened: ' .. why .. '.') end
    asking = p.id
end

-- Every WATCH_MS while it is open: the one picked is called once the window is gone (a window that closes in the same instant as a
-- conversation starts would leave the game's conversations stuck).
local function answer()
    local done, result = grid.step()
    if done == nil then return end
    local id = asking
    asking = nil
    if not done then return say('The list of houses could not be shown: ' .. result .. '.') end
    if not result then return end
    for _, p in ipairs(station.placed(CLASS, ROW)) do
        if p.id == id then return ring(p, reps.byId(result)) end
    end
end

-- Until the representative the game puts together is there: then over the projector, as a hologram.
local function await()
    line.npc = talk.arrived(line.order)
    if line.npc then
        log(string.format('%s came after %.1f s', line.rep.name, os.clock() - line.at))
        talk.place(line.npc, line.spot)
        dress()
    elseif os.clock() - line.at > ARRIVAL_TIMEOUT_S then
        say('The call to ' .. line.rep.name .. ' failed: the game did not bring them.')
        hangUp('nobody came')
    end
end

local function start()
    local rep, events = line.rep, 0
    line.startedAt, line.failed = os.clock(), false
    local ok, why = talk.start(talk.speaker(line.npc), rep.tree, function(tree) if rep.house then events = reps.fillHouse(tree, rep) end end)
    if not ok then
        say('The call to ' .. rep.name .. ' failed: ' .. why .. '.')
        return hangUp(why)
    end
    log('the conversation is asked for' .. (rep.house and string.format(' (the house written into %d of its events)', events) or ''))
end

-- Every WATCH_MS during a call.
local function watch()
    for i = #late, 1, -1 do
        local path = talk.arrived(late[i].order)
        if path then talk.remove(path) end
        if path or os.clock() - late[i].at > LATE_S then table.remove(late, i) end
    end
    if not line then return end
    local now = os.clock()
    if not stations[line.station] or carried(stations[line.station].address) then return hangUp('the station is gone or being moved') end
    if not line.npc then return await() end
    if not talk.speaker(line.npc) then return hangUp('the representative is gone') end
    if not line.startedAt then
        if now - line.at >= RING_S then start() end
    elseif talk.inConversation() then
        line.open, line.freeAt = true, nil
    elseif line.open then
        local free, busy = talk.free()
        if not free then
            if not line.busy then log('the conversation is over, but ' .. busy) end -- the reward or the shop
            line.busy, line.freeAt = true, nil
            return
        end
        line.freeAt = line.freeAt or now
        if now - line.freeAt >= HANG_UP_S then hangUp('the conversation ended') end
    elseif line.failed or now - line.startedAt > START_TIMEOUT_S then
        local repaired, why = false, 'tried before'
        if not line.retried then repaired, why = talk.repair() end
        if repaired then
            log('the game\'s conversations were stuck (an interrupted start): repaired, starting again')
            line.retried = true
            return start()
        end
        say('The call to ' .. line.rep.name .. ' failed. If no character in the cities talks to you either, load your world again '
            .. '(main menu, Continue).')
        hangUp('the game refused the conversation; no repair: ' .. tostring(why))
    end
end

-- ---- start ----------------------------------------------------------------------------------------------------------
local ready, missing = talk.check()
if ready then ready, missing = grid.check() end
if ready then
    prompt = station.prompt({
        keys = { 'e', 'manage' }, log = log,
        isOurs = function(actor) return station.isPiece(actor, CLASS, ROW) end,
        text = function() return 'Call' end,
        onUse = function(_, actor)
            local address = actor:GetAddress()
            ExecuteInGameThread(function() -- after the interaction is done with
                local ok, err = pcall(function()
                    for _, p in ipairs(station.placed(CLASS, ROW)) do
                        if p.actor:GetAddress() == address then return ask(p) end
                    end
                end)
                if not ok then log('error: ' .. tostring(err)) end
            end)
        end,
    })
    if not prompt then ready, missing = false, 'a prompt class of the game is missing' end
end
if ready then
    grid.listen()
    if not talk.onFailed(function() if line and line.startedAt and not line.open then line.failed = true end end) then
        log('a refused conversation cannot be noticed at once: it is after ' .. START_TIMEOUT_S .. ' s')
    end
    shared.piece_preview.install({ ghosts = ghosts, row = ROW, layout = function() return layout.ghosts() end, log = log, silent = true })
end

-- A world unloads (main menu, travel): the views and the representative go with it.
if type(RegisterLoadMapPreHook) == 'function' and type(RegisterLoadMapPostHook) == 'function' then
    RegisterLoadMapPreHook(function()
        loading = true
        line, stations, late, asking = nil, {}, {}, nil
        grid.forget()
    end)
    RegisterLoadMapPostHook(function() loading = false end)
end

local function every(ms, what, f)
    LoopInGameThreadWithDelay(ms, function()
        if loading or not ready then return end
        local ok, err = pcall(f)
        if not ok then warnOnce(what .. tostring(err), what .. ' error: ' .. tostring(err)) end
    end)
end
every(PASS_MS, 'station', pass)
every(WATCH_MS, 'move', hideCarried)
every(WATCH_MS, 'window', answer)
every(WATCH_MS, 'call', watch)

log(string.format('ready (%s)%s', VERSION, ready and '' or '; NOT WORKING: ' .. tostring(missing)))
