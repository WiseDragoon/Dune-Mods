-- DevBridge chunk (tools/bridge.sh GameTweaks/research/probe_dungeons.lua): T1 of the dungeon-unlock tests, see
-- dungeon_unlock.md. READ-ONLY. Run 2026-12-08/09 (the user stood at the Electric testing station); every name below was
-- confirmed live then. Shows: the best-completion list the unlock is computed from, each dungeon's scaling state and
-- asset limits, and the faction curve that caps the difficulty.
-- LESSON: in this UE4SS build a property that does not exist reads as a "TrivialObject" placeholder, NOT nil. So a name
-- is real only when the value is a number, a bool, a string or a struct/array of the expected type().
-- Rules (the game crashed on a null object's method call on 2026-12-08 and pcall does not catch that): only named properties
-- are read (never a walk over a class's properties: that hung the bridge); a method is called on an object only after
-- IsValid; scalar() never calls a method; fname() is for FName properties only. Writes nothing.
local out = {}
local function say(...) out[#out + 1] = string.format(...) end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function scalar(v)
    local t = type(v)
    if t == 'number' or t == 'boolean' or t == 'string' then return tostring(v) end
    return v == nil and 'nil' or ('<' .. t .. '>')
end
local function fname(v)
    if v == nil then return 'nil' end
    local ok, s = pcall(function() return v:ToString() end)
    return ok and s or '<unreadable>'
end
local function read(o, name)
    local ok, v = pcall(function() return o[name] end)
    if ok then return v end
end
local function nameOf(o) -- only after valid()
    local ok, v = pcall(function() return o:GetFName():ToString() end)
    return ok and v or '?'
end

-- 1. the list: DungeonCoordinatorComponent.m_BestCompletionStats = { bIsValid, Collection = TArray of
--    { DungeonName (FName), Difficulty, DurationMs, PlayersNum } }, one entry per dungeon the player has completed
for _, c in ipairs(FindAllOf('DungeonCoordinatorComponent') or {}) do
    if valid(c) then
        local s = read(c, 'm_BestCompletionStats')
        say('%s.m_BestCompletionStats.bIsValid = %s', nameOf(c), scalar(read(s, 'bIsValid')))
        local col = read(s, 'Collection')
        local ok, n = pcall(function() return col:GetArrayNum() end)
        say('Collection: %s entries', ok and tostring(n) or 'unreadable')
        if ok then
            pcall(function()
                col:ForEach(function(idx, e)
                    local st = e:get()
                    say('  #%s %-24s Difficulty=%s DurationMs=%s PlayersNum=%s', tostring(idx), fname(read(st, 'DungeonName')),
                        scalar(read(st, 'Difficulty')), scalar(read(st, 'DurationMs')), scalar(read(st, 'PlayersNum')))
                end)
            end)
        end
    end
end

-- 2. each dungeon's scaling component: m_State = { Difficulty (0 until chosen), PlayerCount, StartTime, bIsCompleted,
--    CompletionTime, bIsSettingDifficulty } (the two times are FDateTime structs: no readable fields; see dungeon_unlock.md)
--    and its asset: m_Data.Difficulty = { Min, Max }, m_Data.FactionDifficultyScaling = a float curve
for _, comp in ipairs(FindAllOf('DungeonScalingComponent') or {}) do
    if valid(comp) then
        local st = read(comp, 'm_State')
        say('%s m_State: Difficulty=%s PlayerCount=%s bIsCompleted=%s bIsSettingDifficulty=%s', nameOf(comp),
            scalar(read(st, 'Difficulty')), scalar(read(st, 'PlayerCount')), scalar(read(st, 'bIsCompleted')),
            scalar(read(st, 'bIsSettingDifficulty')))
        local asset = read(comp, 'm_DungeonDataAsset')
        if valid(asset) then
            local d = read(asset, 'm_Data')
            local range = read(d, 'Difficulty')
            local fac = read(d, 'FactionDifficultyScaling')
            say('  asset %s: Difficulty.Min=%s Max=%s', nameOf(asset), scalar(read(range, 'Min')), scalar(read(range, 'Max')))
            if valid(fac) then
                local vals = {}
                for x = 0, 12 do
                    local ok, v = pcall(function() return fac:GetFloatValue(x) end)
                    vals[#vals + 1] = string.format('%d:%s', x, ok and scalar(v) or 'ERR')
                end
                say('  faction curve %s (faction tier -> difficulty cap): %s', nameOf(fac), table.concat(vals, ' '))
            end
        end
    end
end
return table.concat(out, '\n')
