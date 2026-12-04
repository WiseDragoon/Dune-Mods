-- Single Player Pause: pauses Dune: Awakening's single-player world while the Escape menu is open, and toggles a pause
-- with the Pause key. Single-player runs an in-process listen server, so the local game is the authority over the world.
-- Nothing happens while another player is connected.
--
-- How: GameplayStatics.SetGamePaused. Time dilation does not work here: Dune's world ignores it (game time kept running
-- 1:1 at 0.0001, v1.2.1 log).
-- A plain pause builds up a backlog in Funcom's FGL processor graph (UFGLWorldSubsystem -> TryDispatchProcessors) that
-- is processed on the first unpaused tick, at a cost that grows faster than the pause: 13.6 s paused -> 15.7 s
-- frozen, 19.4 s -> 31.6 s, 43 s -> about 5 min (v1.3.0 log and winedbg samples, 2026-11-24). So while paused the world is
-- let through for exactly one tick every PULSE_MS: unpause, then re-pause on the next engine tick (before the world
-- ticks again). The backlog stays small; the world advances one frame per pulse (about 2-3% speed).
local TAG = '[SinglePlayerPause] '
local MENU_CLASS = '/Script/DuneSandbox.InGameMenuWidget'
local POLL_MS = 250
local PULSE_MS = 500

local worldPaused = false -- this mod has the world paused (pulses run while true)
local manualPause = false -- the Pause key paused the game
local menuPause = false   -- the open Escape menu paused the game
local menus = {}          -- Escape menu widgets seen so far

local function log(text) print(TAG .. text .. '\n') end

local function valid(object) return object ~= nil and object.IsValid ~= nil and object:IsValid() end

local function statics() return StaticFindObject('/Script/Engine.Default__GameplayStatics') end

local function playerController()
    local pc = FindFirstOf('PlayerController')
    if valid(pc) then return pc end
    return nil
end

-- Single player only: exactly one player in the game state.
local function alone(gs, pc)
    local ok, state = pcall(function() return gs:GetGameState(pc) end)
    if not ok or not valid(state) then return false end
    local players = state.PlayerArray
    return players ~= nil and players:GetArrayNum() == 1
end

local function get(f) local ok, v = pcall(f) if ok then return v end return nil end

-- ---- pause ------------------------------------------------------------------------------------------------------
local function setPaused(paused, why)
    if not paused then worldPaused = false end -- stop the pulses first, whatever happens below
    local gs, pc = statics(), playerController()
    if not valid(gs) or not pc then return false end
    if paused and not alone(gs, pc) then
        log('not pausing: another player is connected')
        return false
    end
    local ok, err = pcall(function() gs:SetGamePaused(pc, paused) end)
    local now = get(function() return gs:IsGamePaused(pc) end)
    log((paused and 'pause' or 'resume') .. ' (' .. why .. '): paused ' .. tostring(now) .. (ok and '' or (', error ' .. tostring(err))))
    if paused and ok and now == true then worldPaused = true end
    return ok and now == paused
end

-- One unpaused world tick every PULSE_MS while paused (see the header). Logs the pulse's real duration now and then.
local pulses = 0
LoopInGameThreadWithDelay(PULSE_MS, function()
    if not worldPaused then return end
    local gs, pc = statics(), playerController()
    if not valid(gs) or not pc then return end
    local started = get(function() return gs:GetRealTimeSeconds(pc) end)
    if not pcall(function() gs:SetGamePaused(pc, false) end) then return end
    ExecuteInGameThreadAfterFrames(1, function()
        local gs2, pc2 = statics(), playerController()
        if not valid(gs2) or not pc2 then return end
        if worldPaused then pcall(function() gs2:SetGamePaused(pc2, true) end) end
        pulses = pulses + 1
        if pulses == 1 or pulses % 600 == 0 then
            local ended = get(function() return gs2:GetRealTimeSeconds(pc2) end)
            local took = (started and ended) and string.format('%.3f s', ended - started) or '?'
            log('pulse ' .. pulses .. ': one world tick took ' .. took)
        end
    end)
end)

-- ---- Escape menu ------------------------------------------------------------------------------------------------
-- The menu widget stays alive, collapsed, while closed; it counts as open while visible (or activated, for CommonUI).
local function shown(menu)
    local ok, visible = pcall(function() return menu:IsVisible() end)
    if ok and visible == true then return true end
    local ok2, active = pcall(function() return menu:IsActivated() end)
    return ok2 and active == true
end

local function menuOpen()
    for i = #menus, 1, -1 do
        local menu = menus[i]
        if not valid(menu) then
            table.remove(menus, i)
        elseif shown(menu) then
            return true
        end
    end
    return false
end

local function remember(menu)
    if not valid(menu) then return end
    for _, known in ipairs(menus) do
        if known == menu then return end
    end
    table.insert(menus, menu)
end

-- UE4SS matches subclasses too, so this also catches Dune's Blueprint version of the menu.
NotifyOnNewObject(MENU_CLASS, function(menu)
    remember(menu)
    log('found the Escape menu: ' .. menu:GetFullName())
end)
local existing = FindAllOf('InGameMenuWidget')
if existing then for _, menu in ipairs(existing) do remember(menu) end end

LoopInGameThreadWithDelay(POLL_MS, function()
    local open = menuOpen()
    if open and not menuPause and not manualPause then
        menuPause = setPaused(true, 'Escape menu opened')
    elseif not open and menuPause then
        menuPause = false
        if not manualPause then setPaused(false, 'Escape menu closed') end
    end
end)

RegisterKeyBind(Key.PAUSE, function()
    ExecuteInGameThread(function()
        if manualPause then
            manualPause = false
            if not menuPause then setPaused(false, 'Pause key') end
        else
            manualPause = setPaused(true, 'Pause key')
        end
    end)
end)

log('ready: Pause key toggles a pause; the Escape menu pauses the world while open')
