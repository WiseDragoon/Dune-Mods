-- DevBridge chunk (tools/bridge.sh GameTweaks/research/t4_unlock_watch.lua): T4 of the dungeon-unlock tests, see
-- dungeon_unlock.md. READ-ONLY. Question: is the unlock really PER DUNGEON, and does the exe's formula give the number the
-- difficulty dialog shows? ONE call starts a loop in the game thread that, once a second, looks at every dungeon whose
-- DungeonScalingComponent is loaded (the one the player is near) and logs on a change:
--   dungeon asset, its Difficulty.Min / Max, the player's list entry for it (0 if none), and the PREDICTED max unlocked
--       minDiff = max(1, min(Min, Max));  predicted = max(minDiff, min(Max, max(best, minDiff + 1) + 1))
--   (the faction cap, tier N allows N below the top rank, is NOT in the prediction: the user's tier is at least 7), plus
--   the whole list on a change.
-- Compare the prediction with what the dialog shows (the highest value with no red warning). Stops after MAX_MIN, 20 errors
-- or when the STOP file exists. Writes nothing to the game; every object is IsValid-checked before a method is called.
local LOG = 'Z:/tmp/claude-1000/s/691912649237/scratchpad/unlock_watch.log'
local STOP = 'Z:/tmp/claude-1000/s/691912649237/scratchpad/unlock_watch.stop'
local EVERY_MS, MAX_MIN = 1000, 180

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function read(o, name)
    local ok, v = pcall(function() return o[name] end)
    if ok then return v end
end
local function num(v) return type(v) == 'number' and v or nil end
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
local function log(text)
    local f = io.open(LOG, 'a')
    if f then
        f:write(os.date('!%H:%M:%S'), '  ', text, '\n')
        f:close()
    end
end

local function bests() -- { [dungeon name] = difficulty } from the player's list, and the list as text
    local by, parts = {}, {}
    for _, c in ipairs(FindAllOf('DungeonCoordinatorComponent') or {}) do
        if valid(c) then
            local col = read(read(c, 'm_BestCompletionStats'), 'Collection')
            pcall(function()
                col:ForEach(function(_, e)
                    local s = e:get()
                    local n, d = fname(read(s, 'DungeonName')), num(read(s, 'Difficulty'))
                    if d then by[n] = d; parts[#parts + 1] = n .. '=' .. d end
                end)
            end)
        end
    end
    table.sort(parts)
    return by, table.concat(parts, ' ')
end

local last = {}
local errors, finished = 0, false
log('watcher started: logging each loaded dungeon with its limits, the player\'s entry and the predicted max unlock')
local function tick()
    local by, list = bests()
    if list ~= last.list and list ~= '' then
        log('best-completion list: ' .. list .. (last.list and '   <-- CHANGE' or ''))
        last.list = list
    end
    for _, comp in ipairs(FindAllOf('DungeonScalingComponent') or {}) do
        if valid(comp) then
            local asset = read(comp, 'm_DungeonDataAsset')
            if valid(asset) then
                local name = nameOf(asset)
                local range = read(read(asset, 'm_Data'), 'Difficulty')
                local lo, hi = num(read(range, 'Min')), num(read(range, 'Max'))
                local best = by[name] or 0
                local pred = 'unknown'
                if lo and hi then
                    local minDiff = math.max(1, math.min(lo, hi))
                    pred = tostring(math.max(minDiff, math.min(hi, math.max(best, minDiff + 1) + 1)))
                end
                local st = read(comp, 'm_State')
                local line = string.format('%s: Min=%s Max=%s | entry=%s | PREDICTED max unlocked (no faction cap)=%s | chosen Difficulty=%s',
                    name, tostring(lo), tostring(hi), by[name] and tostring(best) or 'none', pred, tostring(num(read(st, 'Difficulty'))))
                if line ~= last[name] then
                    log(line .. (last[name] and '   <-- CHANGE' or ''))
                    last[name] = line
                end
            end
        end
    end
end

LoopInGameThreadWithDelay(EVERY_MS, function()
    if finished then return true end
    local f = io.open(STOP, 'r')
    if f then f:close(); finished = true; log('watcher stopped (stop file)'); return true end
    if os.clock() - started > MAX_MIN * 60 then finished = true; log('watcher stopped (time limit)'); return true end
    local ok, err = pcall(tick)
    if not ok then
        errors = errors + 1
        log('tick error: ' .. tostring(err))
        if errors >= 20 then finished = true; log('watcher stopped (20 errors)'); return true end
    end
    return false
end)
return 'watcher started; log: ' .. LOG
