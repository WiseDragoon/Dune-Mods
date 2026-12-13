-- Research probe (DevBridge, READS ONLY, leaves hooks and a loop installed until the game restarts), 2026-12-10, for the item
-- "Favorite" feature: WHEN does the game's own Quick Deposit (F on a chest) take the items out of the backpack, and from where?
-- It moves nothing: the player presses F on a chest themself (the game's own path, range and all), the probe only watches. It logs,
-- in order and with a tick counter (os.clock is CPU time here), for 6 s after each tap of a Quick Deposit interaction:
--   - Interaction:OnCompleteInteraction of a StoragePlaceableQuickDeposit (before and after the game's code)
--   - PlayerActionSystemHandler:ServerPerformAction (before and after), with the action's class (and its m_Placeable for a deposit)
--   - every change of what the backpack, the hotbar (RadialMenuShortcutInventory) and the equipment hold (template:count), per tick
-- What it answers: does the deposit happen INSIDE the ServerPerformAction call (so a post-hook sees the backpack already changed,
-- and a pre-hook can park the favorites for the length of one call), or some ticks later (so the favorites must stay parked
-- until the backpack stops changing)? Does it touch the hotbar or the equipment?
--   tools/bridge.sh StorageSorter/research/watch_native_deposit.lua      then F on a chest, then read LOGFILE
local LOGFILE = 'Z:/tmp/claude-1000/s/433261165918/scratchpad/native_deposit.log'
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/.claude/worktrees/exciting-leakey-5a18ed/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end

local ticks, seq, armedUntil = 0, 0, -1
local watched = {} -- inventory name -> last snapshot text
local function log(s)
    seq = seq + 1
    local f = io.open(LOGFILE, 'a')
    if f then f:write(string.format('#%d tick=%d %s\n', seq, ticks, s)) f:close() end
end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function className(o)
    local ok, n = pcall(function() return o:GetClass():GetFName():ToString() end)
    return ok and n or '?'
end

local NAMES = { 'BackpackInventory', 'RadialMenuShortcutInventory', 'EquipmentInventory' }
local function inventory(pawn, name)
    local mine = pawn:GetFName():ToString()
    for _, i in ipairs(FindAllOf('ItemInventory') or {}) do
        if valid(i) then
            local full = i:GetFullName()
            if full:find(mine, 1, true) and full:sub(-#name * 2 - 8) == '.' .. name .. '.' .. name .. '_Inner' then return i end
        end
    end
end
local function snapshot(pawn, name)
    local inv = inventory(pawn, name)
    if not valid(inv) then return '(not found)' end
    local totals, keys = {}, {}
    for _, it in ipairs(game.items(pawn, inv) or {}) do
        if not totals[it.template] then totals[it.template] = 0 keys[#keys + 1] = it.template end
        totals[it.template] = totals[it.template] + it.count
    end
    table.sort(keys)
    local parts = {}
    for _, t in ipairs(keys) do parts[#parts + 1] = t .. ':' .. totals[t] end
    return table.concat(parts, ' ')
end
local function watch(label)
    local _, pawn = game.player()
    if not valid(pawn) then return end
    for _, name in ipairs(NAMES) do
        local now = snapshot(pawn, name)
        if watched[name] == nil then
            watched[name] = now
            log(label .. ' ' .. name .. ' START: ' .. now)
        elseif watched[name] ~= now then
            log(label .. ' ' .. name .. ' CHANGED: ' .. now)
            watched[name] = now
        end
    end
end

log('-- recorder installed')
RegisterHook('/Script/DuneSandbox.Interaction:OnCompleteInteraction', function(self)
    pcall(function()
        local i = self:get()
        if valid(i) and className(i):find('StoragePlaceableQuickDeposit', 1, true) then
            armedUntil = ticks + math.floor(6000 / 16)
            watched = {}
            log('INTERACTION before (' .. className(i) .. ')')
            watch('at interaction before')
        end
    end)
end, function(self)
    pcall(function()
        if ticks <= armedUntil then
            log('INTERACTION after')
            watch('at interaction after')
        end
    end)
end)
RegisterHook('/Script/DuneSandbox.PlayerActionSystemHandler:ServerPerformAction', function(self, action)
    pcall(function()
        if ticks > armedUntil then return end
        local a = action:get()
        local m = a and a.m_ActionMessage
        local class = valid(m) and className(m) or '?'
        local placeable = '?'
        pcall(function() if valid(m.m_Placeable) then placeable = m.m_Placeable:GetFName():ToString() end end)
        log('ACTION before ' .. class .. ' placeable=' .. placeable)
        watch('at action before')
    end)
end, function(self, action)
    pcall(function()
        if ticks > armedUntil then return end
        log('ACTION after')
        watch('at action after')
    end)
end)
LoopInGameThreadWithDelay(16, function()
    ticks = ticks + 1
    if ticks <= armedUntil then pcall(watch, 'tick') end
    return false
end)
return 'installed; press F on a chest (looking at it, in range), then read ' .. LOGFILE
