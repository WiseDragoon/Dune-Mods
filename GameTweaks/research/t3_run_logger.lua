-- DevBridge chunk (tools/bridge.sh GameTweaks/research/t3_run_logger.lua): T3 of the dungeon-unlock tests, see
-- dungeon_unlock.md. READ-ONLY. ONE call starts a loop in the game thread (a bridge call keeps no state, so the loop is
-- the state) that writes to LOG. It logs, once a second and only on a change (plus a heartbeat every 15 s):
--   * every DungeonScalingComponent's m_State: Difficulty (0 until chosen), PlayerCount, bIsCompleted, bIsSettingDifficulty,
--     and StartTime / CompletionTime taken apart with the engine's date getters (year to millisecond), next to the wall
--     clock (UTC) of the log line: if StartTime reads as today's UTC time of day the game's timer is a wall clock;
--   * the player's best-completion list (DungeonCoordinatorComponent.m_BestCompletionStats.Collection), whole, on a change.
-- It stops by itself after MAX_MIN minutes, after 20 errors, or when the file STOP exists (touch it from the shell).
-- Never writes to the game; every object is IsValid-checked before a method is called; every tick is in a pcall.
local LOG = 'Z:/tmp/claude-1000/s/691912649237/scratchpad/dungeon_run.log'
local STOP = 'Z:/tmp/claude-1000/s/691912649237/scratchpad/dungeon_run.stop'
local EVERY_MS, HEARTBEAT_TICKS, MAX_MIN = 1000, 15, 120

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function read(o, name)
    local ok, v = pcall(function() return o[name] end)
    if ok then return v end
end
local function scalar(v)
    local t = type(v)
    if t == 'number' or t == 'boolean' or t == 'string' then return tostring(v) end
    return v == nil and 'nil' or ('<' .. t .. '>')
end
local function fname(v)
    if v == nil then return '?' end
    local ok, s = pcall(function() return v:ToString() end)
    return ok and s or '?'
end
local function nameOf(o)
    local ok, v = pcall(function() return o:GetFName():ToString() end)
    return ok and v or '?'
end

local started = os.clock()
local function stamp() return string.format('%s +%6.1fs', os.date('!%H:%M:%S'), os.clock() - started) end
local function log(text)
    local f = io.open(LOG, 'a')
    if f then
        f:write(stamp(), '  ', text, '\n')
        f:close()
    end
end

local K -- the engine's math library: its date getters take an FDateTime struct
local function findK()
    if valid(K) then return K end
    local ok, o = pcall(StaticFindObject, '/Script/Engine.Default__KismetMathLibrary')
    if ok and valid(o) then K = o end
    return K
end
local GETTERS = { 'GetYear', 'GetMonth', 'GetDay', 'GetHour', 'GetMinute', 'GetSecond', 'GetMillisecond' }
local function parts(t) -- {y, mo, d, h, mi, s, ms} of an FDateTime struct, or nil
    local k = findK()
    if not k or type(t) ~= 'userdata' then return nil end
    local p = {}
    for i, g in ipairs(GETTERS) do
        local ok, v = pcall(function() return k[g](k, t) end)
        if not ok or type(v) ~= 'number' then return nil end
        p[i] = v
    end
    return p
end
local function dtText(p)
    if not p then return 'unreadable' end
    return string.format('%04d-%02d-%02d %02d:%02d:%02d.%03d', p[1], p[2], p[3], p[4], p[5], p[6], p[7])
end
local function secs(p) return p[4] * 3600 + p[5] * 60 + p[6] + p[7] / 1000 end

local last = {}   -- last logged signature by key
local ticks, errors = 0, 0
local finished = false
log('logger started; watching DungeonScalingComponent.m_State and the best-completion list')

local function tick()
    ticks = ticks + 1
    local heartbeat = ticks % HEARTBEAT_TICKS == 1
    for _, comp in ipairs(FindAllOf('DungeonScalingComponent') or {}) do
        if valid(comp) then
            local st = read(comp, 'm_State')
            if type(st) == 'userdata' then
                local p0, p1 = parts(read(st, 'StartTime')), parts(read(st, 'CompletionTime'))
                local sig = string.format('Difficulty=%s PlayerCount=%s bIsCompleted=%s bIsSettingDifficulty=%s',
                    scalar(read(st, 'Difficulty')), scalar(read(st, 'PlayerCount')), scalar(read(st, 'bIsCompleted')),
                    scalar(read(st, 'bIsSettingDifficulty')))
                local key = 'state' .. nameOf(comp)
                local times = string.format('Start=%s Completion=%s', dtText(p0), dtText(p1))
                if sig ~= last[key] or (last[key .. 't'] ~= times and not heartbeat) or heartbeat then
                    local diff = (p0 and p1) and string.format('  Completion-Start=%.3fs (same day only)', secs(p1) - secs(p0)) or ''
                    log(string.format('%s m_State: %s | %s%s%s', nameOf(comp), sig, times, diff, sig ~= last[key] and '   <-- CHANGE' or ''))
                    last[key], last[key .. 't'] = sig, times
                end
            end
        end
    end
    for _, c in ipairs(FindAllOf('DungeonCoordinatorComponent') or {}) do
        if valid(c) then
            local col = read(read(c, 'm_BestCompletionStats'), 'Collection')
            local list = {}
            pcall(function()
                col:ForEach(function(_, e)
                    local s = e:get()
                    list[#list + 1] = string.format('%s=%s/%sms', fname(read(s, 'DungeonName')), scalar(read(s, 'Difficulty')), scalar(read(s, 'DurationMs')))
                end)
            end)
            local sig = table.concat(list, ' ')
            if sig ~= last.list then
                log('best-completion list: ' .. sig .. (last.list and '   <-- CHANGE' or ''))
                last.list = sig
            end
        end
    end
end

LoopInGameThreadWithDelay(EVERY_MS, function()
    if finished then return true end -- true ends the loop
    local f = io.open(STOP, 'r')
    if f then f:close(); finished = true; log('logger stopped (stop file)'); return true end
    if os.clock() - started > MAX_MIN * 60 then finished = true; log('logger stopped (time limit)'); return true end
    local ok, err = pcall(tick)
    if not ok then
        errors = errors + 1
        log('tick error: ' .. tostring(err))
        if errors >= 20 then finished = true; log('logger stopped (20 errors)'); return true end
    end
    return false
end)
return 'logger started; log: ' .. LOG
