-- DevBridge chunk (tools/bridge.sh GameTweaks/research/t2_set_best.lua): T2 of the dungeon-unlock tests, see
-- dungeon_unlock.md. WRITES ONE INT in the game's memory: the Difficulty of one existing entry of
-- DungeonCoordinatorComponent.m_BestCompletionStats.Collection. NOT YET RUN. Run only when the user says go (their game).
-- Nothing is saved: a load or a restart rebuilds the list from the game's own save. To undo now, set VALUE back to the
-- value the entry had (printed as "before") and run again.
-- Never writes the entry's DungeonName (an FName: a Lua string there crashed the game on 2026-12-08), never adds or
-- removes an entry. The value is checked to be an integer from 1 to 999 (the asset's Difficulty.Max).
local NAME = 'DA_Dgn_152_Electric' -- the entry to change (the dungeon the user stands at)
local VALUE = 6                     -- the difficulty to give it (the user's save has 3)

local out = {}
local function say(...) out[#out + 1] = string.format(...) end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function read(o, name)
    local ok, v = pcall(function() return o[name] end)
    if ok then return v end
end
local function fname(v)
    if v == nil then return '' end
    local ok, s = pcall(function() return v:ToString() end)
    return ok and s or ''
end
if math.type(VALUE) ~= 'integer' or VALUE < 1 or VALUE > 999 then return 'VALUE must be an integer from 1 to 999' end

local function entries(col, visit) -- visit(entry struct) for every entry; the struct points into the game's array
    pcall(function() col:ForEach(function(_, e) visit(e:get()) end) end)
end

local done = 0
for _, c in ipairs(FindAllOf('DungeonCoordinatorComponent') or {}) do
    if valid(c) then
        local col = read(read(c, 'm_BestCompletionStats'), 'Collection')
        entries(col, function(st)
            if fname(read(st, 'DungeonName')) == NAME then
                say('before: %s Difficulty=%s', NAME, tostring(read(st, 'Difficulty')))
                local ok, err = pcall(function() st.Difficulty = VALUE end)
                say('write %s', ok and 'done' or ('ERROR ' .. tostring(err)))
                done = done + 1
            end
        end)
        entries(col, function(st) -- read back through a fresh walk of the game's array
            if fname(read(st, 'DungeonName')) == NAME then say('after (fresh read): %s Difficulty=%s', NAME, tostring(read(st, 'Difficulty'))) end
        end)
    end
end
if done == 0 then say('no entry named %s (the player has not completed it, or the list is not loaded)', NAME) end
return table.concat(out, '\n')
