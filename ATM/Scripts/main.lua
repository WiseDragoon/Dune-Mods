-- ATM: a buildable ATM (WiseCore/pieces.lua; the build menu's Storage section) that gives the bankers' options anywhere:
-- deposit Solaris, withdraw them (how many, in the game's own amount box), or open the bank storage. Single-player.
--   E       Use ATM: the bankers' own conversation (Scripts/game.lua), spoken by the ATM
--   F       Choose model: a window with the pictures of seven terminals and two characters (Scripts/models.lua, WiseCore's window.lua)
--   hold F  Manage (the game's): a name given there shows in the ATM's title and its conversation
-- Each placed ATM has a speaker: a copy of the bankers' NPC class standing in it (hidden inside a terminal, or the
-- chosen character). The game checks the bank's deposits, withdrawals and storage against the conversation's speaker,
-- not against the bankers, so they work anywhere (tested at the user's base, 2026-11-30).
local TAG = '[ATM] '
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local models = dofile(ROOT .. '/Scripts/models.lua')
local game = dofile(ROOT .. '/Scripts/game.lua')
local prompt = dofile(ROOT .. '/Scripts/prompt.lua')
-- The window of the models is WiseCore's (Scripts/shared/window.lua, 1.1.9). Without it only that is missing, and it says why.
local windowLoaded, window = pcall(function() return dofile(NativeSharedFolder() .. '/window.lua') end)
if not windowLoaded then
    local missing = 'WiseCore\'s window.lua is not available (' .. tostring(window) .. '), update WiseCore'
    window = { start = function() return false, missing end, open = function() return nil, missing end }
end
local MODELS_FILE = ROOT .. '/models.txt' -- each ATM's model (the launcher keeps it on updates)

local PASS_MS = 1000       -- ATMs found again, their models, prompts and speakers
local WATCH_MS = 250       -- a conversation being opened, or open
local SPAWNS_PER_PASS = 2  -- speakers made per pass at most (a few ms each)
local START_TIMEOUT_S = 3  -- a conversation not open by then failed
local MODEL_SHOWN_S = 10   -- the title names the model this long after a change
local FAILS_TO_WARN = 3    -- passes in a row a model may fail to show before it is reported

local function log(text) print(TAG .. text .. '\n') end
local call = game.call

local warned = {}
local function warnOnce(key, text)
    if warned[key] then return end
    warned[key] = true
    log(text)
end

local function say(text)
    log(text)
    if not game.showMessage(text) then log('(the message could not be shown on screen)') end
end

local function manifest()
    local f = io.open(ROOT .. '/mod.json', 'r')
    local text = f and f:read('a') or ''
    if f then f:close() end
    return text:match('"version"%s*:%s*"([^"]*)"') or '?'
end

-- ---- each ATM's model (models.txt) ---------------------------------------------------------------------------------
local function readFile(path)
    local f = io.open(path, 'r')
    if not f then return nil end
    local text = f:read('a')
    f:close()
    return text
end

local chosen = models.parse(readFile(MODELS_FILE)) -- position key -> model path
local seenAt = {}                                  -- entity -> position key where it was last seen (models.follow)

local function saveModels()
    local f, err = io.open(MODELS_FILE, 'w')
    if not f then return log('could not write models.txt: ' .. tostring(err)) end
    f:write(models.serialize(chosen))
    f:close()
end

-- ---- the ATMs -----------------------------------------------------------------------------------------------------
local atms = {}      -- position key -> { speaker = path }
local loading = false
local promptOn = false
local ready, why = false, 'not started'

-- The title: the ATM's name, and for MODEL_SHOWN_S after a model change, which one it is (the user, 2026-11-30).
local function header(name, model, showModel)
    if not showModel then return name end
    return string.format('%s\nModel %d/%d: %s', name, models.index(model.path), #models.LIST, model.name)
end

-- Every second: every placed ATM shows its model, its prompt lines and title, and has its speaker; the speakers of
-- ATMs gone (dismantled, moved, out of range) go.
local function pass()
    local placed = game.atms()
    -- only where one stands: the game's Manage class is not loaded in a map without a base, and looking for it there costs two misses of
    -- 28 ms every second (the Storage Sorter's stutter after travelling to Arrakeen, 2026-12-14)
    local classes = promptOn and #placed > 0 and prompt.classes()
    local seen, spawns = {}, 0
    for _, atm in ipairs(placed) do
        local key = models.key(atm.x, atm.y, atm.z)
        local id = atm.entity or call(function() return atm.actor:GetAddress() end)
        if id and models.follow(chosen, seenAt, id, key) then saveModels() end
        seen[key] = true
        local rec = atms[key] or {}
        atms[key] = rec
        local model = models.get(chosen[key])
        local name = models.title(model, game.customName(atm.actor))
        if classes then pcall(game.setPrompts, atm.actor, classes) end
        pcall(game.setHeader, atm.actor, header(name, model, rec.modelUntil ~= nil and os.clock() < rec.modelUntil))
        if game.showsModel(atm.actor, model) then
            rec.fails = 0
        else
            -- Applied again every pass until it shows. Right after an ATM is placed one pass can fail (both times it
            -- happened, 2026-11-30, the next pass showed it): only a model still missing after FAILS_TO_WARN passes
            -- is reported, with what is wrong.
            local shown, wrong = game.applyModel(atm.actor, model)
            rec.fails = shown and 0 or (rec.fails or 0) + 1
            if rec.fails == FAILS_TO_WARN then
                warnOnce('model ' .. model.path, 'could not show the model ' .. model.name .. ': ' .. tostring(wrong))
            end
            rec.boxFor = nil
        end
        if rec.boxFor ~= model.path and game.fitPromptBox(atm.actor, model) then rec.boxFor = model.path end
        -- the terminal: a view of its own, on the ATM's spot (game.lua: why not on the piece); a character needs none
        local view = rec.view and game.view(rec.view)
        if model.kind ~= 'static' then
            if rec.view then game.removeView(rec.view) rec.view = nil end
        elseif view and game.updateView(view, atm, model) then
            rec.viewFails = 0
        elseif spawns < SPAWNS_PER_PASS then
            spawns = spawns + 1
            if rec.view then game.removeView(rec.view) end
            local path, whyNot = game.spawnView(atm, model)
            rec.view = path
            rec.viewFails = path and 0 or (rec.viewFails or 0) + 1
            if rec.viewFails == FAILS_TO_WARN then
                warnOnce('view ' .. model.path, 'could not show the model ' .. model.name .. ': ' .. tostring(whyNot))
            end
        end
        local npc = rec.speaker and game.speaker(rec.speaker)
        if npc then
            game.updateSpeaker(npc, atm, model, name)
        elseif spawns < SPAWNS_PER_PASS then
            spawns = spawns + 1
            local path, whyNot = game.spawnSpeaker(atm, model, name)
            rec.speaker = path
            if not path then warnOnce('speaker', 'an ATM\'s speaker could not be made: ' .. tostring(whyNot)) end
        else
            rec.speaker = nil
        end
    end
    for key, rec in pairs(atms) do
        if not seen[key] then
            game.removeSpeaker(rec.speaker)
            game.removeView(rec.view)
            atms[key] = nil
        end
    end
end

-- ---- the conversation ---------------------------------------------------------------------------------------------
-- The one being opened or open: { at, path (the ATM's), name, failed, open, retried }.
local talk = nil

local function balances()
    local coins, credit = game.solaris()
    return string.format('carried %s, banked %s', tostring(coins), tostring(credit))
end

-- E on an ATM (its path; retried: a second try after a repair).
local function useAtm(path, retried)
    if talk then return end
    local actor = game.find(path)
    local atm = actor and game.atmOf(actor)
    if not atm then return end
    local key = models.key(atm.x, atm.y, atm.z)
    local rec = atms[key] or {}
    atms[key] = rec
    local model = models.get(chosen[key])
    local name = models.title(model, game.customName(atm.actor))
    local npc = rec.speaker and game.speaker(rec.speaker)
    if not npc then
        local p, whyNot = game.spawnSpeaker(atm, model, name)
        rec.speaker = p
        npc = p and game.speaker(p)
        if not npc then return say('The ATM could not open: ' .. tostring(whyNot)) end
    end
    talk = { at = os.clock(), path = path, name = name, retried = retried }
    local ok, whyNot = game.startConversation(npc, name, model)
    if not ok then
        talk = nil
        log('not opened: ' .. tostring(whyNot))
        return
    end
    log('opened ' .. name .. ' (' .. balances() .. ')')
end

-- Every WATCH_MS while a conversation is being opened or open: the asset's name goes back when it ends; a start that
-- failed is retried once if the game's conversations were stuck and could be repaired, else the player is told.
local function watch()
    if not talk then return end
    if game.inConversation() then
        talk.open = true
        return
    end
    if talk.open then
        game.restoreConversation()
        log('closed (' .. balances() .. ')')
        talk = nil
        return
    end
    if not (talk.failed or os.clock() - talk.at > START_TIMEOUT_S) then return end
    game.restoreConversation()
    local t = talk
    talk = nil
    if not t.retried then
        local repaired, whyNot = game.repairConversations()
        if repaired then
            log('the game\'s conversations were stuck (an interrupted start): repaired, opening again')
            return useAtm(t.path, true)
        end
        log('no repair: ' .. tostring(whyNot))
    end
    say('The ATM could not open the bank. If the bankers in the cities don\'t talk either, the game\'s conversations '
        .. 'are stuck: load your world again (main menu, Continue).')
end

-- F: a window with the pictures of the models (the user, 2026-12-25). A click shows that model at the ATM `key`.
local function chooseModel(key)
    local function tell(reason) say('The models could not be shown: ' .. reason) end
    local opened, reason = window.open({ title = 'ATM', hint = 'It shows ' .. models.get(chosen[key]).name .. '. Choose another model.', width = 840,
        groups = { { columns = 5, height = 190, icon = 144, fullColor = true, items = models.items(ROOT .. '/Icons/Looks') } }, -- px
        onPick = function(path)
            chosen[key] = path
            saveModels()
            atms[key] = atms[key] or {}
            atms[key].modelUntil = os.clock() + MODEL_SHOWN_S
            pass() -- shown at once
        end, onFail = tell })
    if not opened then tell(reason) end
end

local function onUse(line, actor)
    local path = game.pathOf(actor)
    if not path then return end
    ExecuteInGameThread(function() -- after the interaction is done with
        local ok, err = pcall(function()
            if line == 'use' then return useAtm(path) end
            local actor = game.find(path)
            local atm = actor and game.atmOf(actor)
            if atm then chooseModel(models.key(atm.x, atm.y, atm.z)) end
        end)
        if not ok then log('error: ' .. tostring(err)) end
    end)
end

-- ---- start --------------------------------------------------------------------------------------------------------
local loaded, talkFile = pcall(function() return dofile(NativeSharedFolder() .. '/talk.lua') end)
if loaded then ready, why = game.init(models, talkFile) else why = 'WiseCore is missing or too old: ' .. tostring(talkFile) end
if ready then
    local started, whyNot = window.start(log)
    if not started then log('no window for the models: ' .. whyNot) end
    promptOn = prompt.install({ isOurs = game.isAtm, onUse = onUse, log = log })
    if not promptOn then log('a borrowed prompt class is missing: the ATM keeps the game\'s prompt (no Use ATM)') end
    local hooked = game.onStartFailed(function()
        if talk and not talk.open then talk.failed = true end
    end)
    if not hooked then log('no hook on a failed conversation start: a failure is noticed after ' .. START_TIMEOUT_S .. ' s') end
end

-- World loads (main menu and Continue, travel): the speakers go with the world; the asset's name goes back.
if type(RegisterLoadMapPreHook) == 'function' and type(RegisterLoadMapPostHook) == 'function' then
    RegisterLoadMapPreHook(function()
        loading = true
        talk = nil
        atms, seenAt = {}, {}
        pcall(game.forgetWorld)
    end)
    RegisterLoadMapPostHook(function() loading = false end)
end

local errors, lastError = 0, nil
LoopInGameThreadWithDelay(PASS_MS, function()
    if loading or not ready then return end
    local ok, err = pcall(pass)
    if not ok then
        errors = errors + 1
        if err ~= lastError or errors % 100 == 1 then log('error (' .. errors .. '): ' .. tostring(err)) end
        lastError = err
    end
end)

LoopInGameThreadWithDelay(WATCH_MS, function()
    if loading or not ready then return end
    local ok, err = pcall(watch)
    if not ok then warnOnce('watch ' .. tostring(err), 'conversation watch error: ' .. tostring(err)) end
end)

log(string.format('ready (%s)%s', manifest(), ready and '' or ('; NOT WORKING: ' .. tostring(why))))
