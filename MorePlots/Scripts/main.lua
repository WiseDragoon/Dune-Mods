-- More Plots (single-player): raises how many plots a base can claim. The game allows 6: the Sub-Fief Console's own
-- plot plus 5 claimed with Staking Units, so a 2x3 at best. Staking Units still claim every plot past the console's,
-- the same way: only the limit changes.
--
-- How (read in the exe and checked live through the DevBridge, 2026-12-02, build 26983797; MODDING-NOTES "Land claims
-- (plots)"):
-- - The limit is UBuildingSettings.m_MaxNumLandclaimSegments, a class default the game's config sets to 6 (its code's
--   own default is 25). A map can have its own limit in m_MaxLandclaimSegmentsPerMap (only the Polar Cap does: 1);
--   the Polar Cap's has a setting of its own (default: the game's 1).
-- - The game reads it on every check, from the class default: when a Staking Unit is placed (the build preview) and
--   again when its claim completes ("segments < limit", the console's plot counted). So writing the class default
--   raises the limit at once, without a restart.
-- - Claimed plots are saved one row each (table landclaim_segments) and loaded back with no limit, so a base keeps all
--   its plots if this mod is removed; only new Staking Units are refused then, while it has 6 or more.
-- - Building limits per base (0.2.0): the game raises them with each claim (plots and vertical levels, which it counts
--   together) but its table (DT_BuildableStructureCategoryData) stops at 6 claims. With the setting on, each category
--   keeps its own last step up to 64 claims. The game reads the table's rows themselves, and puts the world's
--   "building piece limit multiplier" on top of what it finds there, so the multiplier applies to the new steps too.
--   Nothing deletes pieces over a limit: off (or the mod removed), a base over one just can't build more of that kind.
-- - Vertical levels (0.3.0): the console's row (DT_DuneTotemData Totem_Placeable) lists one height range per level,
--   0 to 5; the game allows a Vertical Staking Unit while the next level is in that list, and reads a base's range as
--   levels[min(level, last)]. The mod continues the list with the game's own step (15.36 m down, 20.48 m up a level)
--   up to the setting. Lowered, or the mod removed: a base above the list counts as its top level.
-- Settings: mod.ini, the launcher's gear, or Mod Settings (the game's Settings page), which applies them at once.
-- Cost: every 2 s, one property read (and a write if something put the game's value back), thirteen table rows read,
-- and a listing of the totems (well under 1 ms). No UObject is kept between passes but the settings object, a class
-- default the engine never frees.
--
-- RULE (from the Elevator, and DevBridge probes that crashed the game): check valid(o) before using any object from a
-- property, a lookup or a function's return. UE4SS's GetFName, GetClass and GetOuter on a null object crash the game,
-- and pcall cannot catch that.
local TAG = '[MorePlots] '
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local P = dofile(ROOT .. '/Scripts/plots.lua')

local SETTINGS = '/Script/DuneSandbox.Default__BuildingSettings'
local FIELD = 'm_MaxNumLandclaimSegments'
local TOTEM = 'DunePlaceableTotem'
local LIMITS = '/Game/Dune/Systems/Building/Data/DT_BuildableStructureCategoryData.DT_BuildableStructureCategoryData'
local LIMITS_FIELD = 'm_BuildableStructureLimitsOnServer'
-- The table's rows (categories) and how the log names them. Rows that do not grow (one entry: the consoles; a flat one:
-- fireplaces) are read and left alone.
local CATEGORIES = {
    { row = 'BuildingPiece', name = 'building pieces' }, { row = 'Decoration', name = 'decoration' },
    { row = 'Storage', name = 'storage' }, { row = 'Production', name = 'production' }, { row = 'Doors', name = 'doors' },
    { row = 'Light', name = 'light' }, { row = 'Projections', name = 'projections' }, { row = 'Fireplace', name = 'fireplaces' },
    { row = 'Totem', name = 'consoles' }, { row = 'Totem_Small', name = 'small consoles' },
}
local EVERY_MS = 2000

local function log(text) print(TAG .. text .. '\n') end
local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o) -- a live UObject (UE4SS userdata, or a test double with IsValid)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

-- ---- settings (mod.ini, edited in the launcher or Mod Settings) ---------------------------------------------------
local function readIni(path)
    local values = {}
    local f = io.open(path, 'r')
    if not f then return values end
    local section = ''
    for line in f:lines() do
        line = line:match('^%s*(.-)%s*$')
        local name = line:match('^%[(.-)%]$')
        if name then
            section = name
        elseif section == 'MorePlots' and line ~= '' and not line:match('^[;#]') then
            local k, v = line:match('^(.-)%s*=%s*(.-)$')
            if k then values[k] = v end
        end
    end
    f:close()
    return values
end

local cfg
local function loadSettings() cfg = P.settings(readIni(ROOT .. '/mod.ini')) end

-- ---- the game's limit ---------------------------------------------------------------------------------------------
-- The building settings' class default: there from the game's start, never freed, so found once and kept. A lookup
-- that misses costs about 35 ms: only retried every EVERY_MS until found.
local settingsObject
local function buildingSettings()
    if valid(settingsObject) then return settingsObject end
    local o = call(function() return StaticFindObject(SETTINGS) end)
    if valid(o) then
        settingsObject = o
        return o
    end
end

local own          -- the game's own limit: its value before this mod first wrote it
local enforced     -- the limit this mod last wrote
local resets = 0   -- times something put the game's value back since

-- A problem reporter: logs a problem once, until it changes or clears. report(text) returns false, text; report() (all
-- good) returns true. The plot limit and the building limits each have their own, so one never hides the other.
local function reporter()
    local last
    return function(text)
        if text and text ~= last then log(text) end
        last = text
        return text == nil, text
    end
end
local plotsReport, limitsReport, levelsReport = reporter(), reporter(), reporter()

local function shapeText(n)
    local w, h = P.rectangle(n)
    return string.format('%d plots per base (up to a %dx%d)', n, w, h)
end

-- Writes the setting into the game when the game's value differs. True when the game's limit is the target.
local function apply()
    local s = buildingSettings()
    if not s then return plotsReport('the game\'s building settings are not loaded yet; trying again') end
    local current = call(function() return s[FIELD] end)
    if math.type(current) ~= 'integer' then return plotsReport('could not read the game\'s plot limit (' .. FIELD .. ')') end
    if own == nil then
        own = current
        log(string.format('the game\'s own limit: %d plots per base', own))
    end
    local target = P.target(cfg.plots, own)
    if current == target then return plotsReport() end
    local wrote = pcall(function() s[FIELD] = target end)
    if not wrote or call(function() return s[FIELD] end) ~= target then
        return plotsReport('could not write the game\'s plot limit (' .. FIELD .. ')')
    end
    if enforced == target then
        -- the game (or another mod) put its value back since this mod wrote it
        resets = resets + 1
        if resets == 1 or resets % 30 == 0 then
            log(string.format('the plot limit was set back to %d (%d time%s); %d again', current, resets,
                resets == 1 and '' or 's', target))
        end
    else
        log('limit set: ' .. shapeText(target))
    end
    enforced = target
    return plotsReport()
end

-- ---- the Polar Cap's own limits -----------------------------------------------------------------------------------
-- Two per-map tables of the building settings beat the limits above on the maps listed in them: only PolarCap_1.
-- m_MaxLandclaimSegmentsPerMap (1 plot) and m_MaxLandclaimVerticalLevelsPerMap (3: the game allows a level while it is
-- under that number, so 2 Vertical Staking Units). They are TMap<EDuneMapId, int32>: the key is a struct, its name in
-- .Name. A value is read and written in place through ForEach (value:get / value:set). Looking an entry up by key
-- (Find, Contains) crashes the game (2026-12-06). The game's own value is kept the first time it is read, and a
-- setting never goes under it.
local POLAR, HAGGA = 'PolarCap_1', 'HaggaBasin'
local function settingsMap(field) -- a per-map table of the building settings
    return function()
        local s = settingsObject -- found (or not yet, as apply() says) by the plot limit's pass just before
        return valid(s) and call(function() return s[field] end) or nil
    end
end
-- The bases: the composed limits table's TotemsTotal row (DT_BuildableStructureComposedLimitsData) holds how many
-- consoles a player can have in all, per map (PolarCap_1 1, DeepDesert 3, HaggaBasin 3) and per server (3). Its map is
-- written in place like the settings' (a row's struct: the game reads the row itself, as with the other tables).
local COMPOSED = '/Game/Dune/Systems/Building/Data/DT_BuildableStructureComposedLimitsData.DT_BuildableStructureComposedLimitsData'
local BASES_ROW, BASES_MAP, BASES_SERVER = 'TotemsTotal', 'm_LimitNumberOfBuildablesPerMap', 'm_LimitNumberOfBuildablesPerServer'
local function basesRow()
    local t = call(function() local x = LoadAsset(COMPOSED) return x end)
    return valid(t) and call(function() return t:FindRow(BASES_ROW) end) or nil
end
local function basesMap()
    local row = basesRow()
    return row and call(function() return row[BASES_MAP] end) or nil
end
local function basesText(n) return string.format('%d base%s', n, n == 1 and '' or 's') end
local MAP_LIMITS = {
    { map = settingsMap('m_MaxLandclaimSegmentsPerMap'), key = POLAR, where = 'Polar Cap', what = 'plot limit',
      want = function() return cfg.polar end,
      say = function(n) return string.format('%d plot%s per base', n, n == 1 and '' or 's') end },
    { map = settingsMap('m_MaxLandclaimVerticalLevelsPerMap'), key = POLAR, where = 'Polar Cap', what = 'vertical level limit',
      want = function() return cfg.polarLevels + 1 end,
      say = function(n) return string.format('%d Vertical Staking Unit%s per base', n - 1, n == 2 and '' or 's') end },
    { map = basesMap, key = HAGGA, where = 'Hagga Basin', what = 'base limit', want = function() return cfg.bases end, say = basesText },
    { map = basesMap, key = POLAR, where = 'Polar Cap', what = 'base limit', want = function() return cfg.basesPolar end, say = basesText },
}
for _, spec in ipairs(MAP_LIMITS) do spec.report = reporter() end

-- The most consoles a player can have in all: the game counts them across every map against the Totem category's
-- limit, so it is the sum of every map's limit (the settings' for Hagga Basin and the Polar Cap, the game's own for the
-- others, the Deep Desert's 3). 0 while no setting is above the game's own (the game's total stands: 3), nil when the
-- table is not loaded.
local function basesTotal()
    local map = basesMap()
    if map == nil then return nil end
    local want = {}
    for _, spec in ipairs(MAP_LIMITS) do
        if spec.map == basesMap then want[spec.key] = spec end
    end
    local total, seen, raised = 0, 0, false
    local ok = pcall(function()
        map:ForEach(function(k, v)
            local name, current = call(function() return k:get().Name:ToString() end), call(function() return v:get() end)
            local spec = want[name]
            if math.type(current) == 'integer' then
                seen = seen + 1
                local n = spec and P.target(spec.want(), spec.own or current) or current
                if spec and n > (spec.own or current) then raised = true end
                total = total + n
            end
        end)
    end)
    if not ok or seen == 0 then return nil end
    return raised and total or 0
end

local function applyMapLimit(spec)
    local report = spec.report
    local map = spec.map()
    if map == nil then return report() end -- its table is not loaded yet: the next pass
    local slot, seen = nil, 0
    local ok = pcall(function()
        map:ForEach(function(k, v)
            seen = seen + 1
            if call(function() return k:get().Name:ToString() end) == spec.key then slot = v end
        end)
    end)
    if not ok then return report('could not read the per-map ' .. spec.what .. 's (ForEach failed)') end
    if not slot then
        if seen == 0 then return report() end -- no per-map limits at all: nothing to do
        return report('the per-map ' .. spec.what .. 's have no ' .. spec.key .. ' entry: left alone')
    end
    local current = call(function() return slot:get() end)
    if math.type(current) ~= 'integer' then return report('could not read the ' .. spec.where .. '\'s ' .. spec.what) end
    if spec.own == nil then
        spec.own = current
        log('the game\'s own ' .. spec.where .. ' limit: ' .. spec.say(current))
    end
    local target = P.target(spec.want(), spec.own)
    if current == target then return report() end
    local wrote = pcall(function() slot:set(target) end)
    if not wrote or call(function() return slot:get() end) ~= target then
        return report('could not write the ' .. spec.where .. '\'s ' .. spec.what)
    end
    if spec.enforced ~= target then log(spec.where .. ' limit set: ' .. spec.say(target)) end
    spec.enforced = target
    return report()
end

-- The row's own per-server number (3): the total over the maps, never under the game's own, so it never holds a
-- raised map back. The Totem category's limit (building limits, below) gets the same number.
local serverOwn, serverReport = nil, reporter()
local function applyServerBases()
    local row = basesRow()
    if not row then return serverReport() end
    local current = call(function() return row[BASES_SERVER] end)
    if math.type(current) ~= 'integer' then return serverReport('could not read the base limit per server') end
    if serverOwn == nil then serverOwn = current end
    local target = P.target(basesTotal() or 0, serverOwn)
    if current == target then return serverReport() end
    local wrote = pcall(function() row[BASES_SERVER] = target end)
    if not wrote or call(function() return row[BASES_SERVER] end) ~= target then
        return serverReport('could not write the base limit per server')
    end
    log('base limit per server set: ' .. basesText(target))
    return serverReport()
end

-- Every per-map limit, and the bases' per-server one; true when each is as wanted, else false and why (the first).
local function applyPolar()
    local allOk, firstWhy = true, nil
    do
        local ok, why = applyServerBases()
        if not ok then allOk, firstWhy = false, why end
    end
    for _, spec in ipairs(MAP_LIMITS) do
        local ok, why = applyMapLimit(spec)
        if not ok and allOk then allOk, firstWhy = false, why end
    end
    return allOk, firstWhy
end

-- ---- data table rows, grown in place ----------------------------------------------------------------------------
-- The game keeps pointers to the rows of the two tables this mod grows (building limits, the console's vertical levels),
-- so a row's array edited in place counts at once. A row's array is read and written as a plain list through a kind:
-- how one entry is read, written and compared. Reading never goes past an array's end (UE4SS would grow it).
local LIMIT_ENTRY = {
    read = function(e)
        local target = call(function() return e.m_TargetNumberOfLandclaims end)
        local max = call(function() return e.m_MaximumNumberOfBuildables end)
        if math.type(target) == 'integer' and math.type(max) == 'integer' then return { target = target, max = max } end
    end,
    write = function(x) return { m_TargetNumberOfLandclaims = x.target, m_MaximumNumberOfBuildables = x.max } end,
    same = function(a, b) return a.target == b.target and a.max == b.max end,
}
local function number(v) return type(v) == 'number' and v == v end
local LEVEL_ENTRY = { -- FLandclaimVerticalRangeLevelData: m_VerticalRange, a FloatRange (bound types, values in cm)
    read = function(e)
        local r = call(function() return e.m_VerticalRange end)
        local lo = r ~= nil and call(function() return r.LowerBound end)
        local hi = r ~= nil and call(function() return r.UpperBound end)
        if lo == nil or hi == nil then return nil end
        local lt, lv = call(function() return lo.Type end), call(function() return lo.Value end)
        local ut, uv = call(function() return hi.Type end), call(function() return hi.Value end)
        if math.type(lt) == 'integer' and math.type(ut) == 'integer' and number(lv) and number(uv) then
            return { lt = lt, lv = lv, ut = ut, uv = uv }
        end
    end,
    write = function(x)
        return { m_VerticalRange = { LowerBound = { Type = x.lt, Value = x.lv }, UpperBound = { Type = x.ut, Value = x.uv } } }
    end,
    same = function(a, b)
        return a.lt == b.lt and a.ut == b.ut and math.abs(a.lv - b.lv) < 0.01 and math.abs(a.uv - b.uv) < 0.01
    end,
}

local function readList(arr, kind)
    local n = call(function() return #arr end)
    if math.type(n) ~= 'integer' then return nil end
    local list = {}
    for i = 1, n do
        local e = call(function() return arr[i] end)
        local x = e ~= nil and kind.read(e)
        if not x then return nil end
        list[i] = x
    end
    return list
end

local function sameList(a, b, kind)
    if #a ~= #b then return false end
    for i = 1, #a do if not kind.same(a[i], b[i]) then return false end end
    return true
end

-- Replaces a row's array; true when it reads back as written.
local function writeList(arr, list, kind)
    local wrote = pcall(function()
        arr:Empty()
        for i, x in ipairs(list) do arr[i] = kind.write(x) end
    end)
    local back = readList(arr, kind)
    return wrote and back ~= nil and sameList(back, list, kind)
end

-- Puts a row's array to `want`, unless it is so already. On a write that does not read back right, the game's own
-- entries go back (a half-written row would be worse than none grown) and false is returned.
local function syncRow(arr, now, want, game, kind)
    if sameList(now, want, kind) or writeList(arr, want, kind) then return true end
    if want ~= game then writeList(arr, game, kind) end
    return false
end

-- ---- building limits per base ------------------------------------------------------------------------------------
-- DT_BuildableStructureCategoryData: per category, { claims, max buildables } for 1 to 6 claims (a claim is a plot or
-- a vertical level: the game counts both). The game reads these rows on every placement check and for its limit
-- displays, and puts the world's multiplier on top. Growing continues each row's own last step up to P.TABLE_TOP
-- claims; off puts the game's rows back. Only written when a row differs from what the setting wants, so a reloaded
-- table (back to the game's) is grown again on the next pass.
local originals = {}   -- row -> the game's own entries, as first read
local limitsText       -- what the log last said about the limits
local limitsBroken     -- why the last write failed: no more writes until the settings change

local function applyLimits()
    if limitsBroken then return limitsReport(limitsBroken) end
    local tbl = call(function() local t = LoadAsset(LIMITS) return t end) -- loaded: ~0 ms; LoadAsset returns two values
    if not valid(tbl) then return limitsReport('the game\'s building limits table is not loaded yet; trying again') end
    local found, grown, steps = 0, 0, {}
    for _, c in ipairs(CATEGORIES) do
        local row = call(function() return tbl:FindRow(c.row) end)
        local arr = row and call(function() return row[LIMITS_FIELD] end)
        local now = arr and readList(arr, LIMIT_ENTRY)
        if now then
            found = found + 1
            if not originals[c.row] then originals[c.row] = now end
            local want, step = P.extendLimits(originals[c.row], P.TABLE_TOP)
            if want and cfg.grow then
                grown = grown + 1
                steps[#steps + 1] = '+' .. step .. ' ' .. c.name
            else
                want = originals[c.row]
            end
            if c.row == 'Totem' then want = P.raiseMax(originals[c.row], basesTotal() or 0) end
            if not syncRow(arr, now, want, originals[c.row], LIMIT_ENTRY) then
                limitsBroken = 'could not write the building limits of ' .. c.row
                return limitsReport(limitsBroken)
            end
        end
    end
    if found == 0 then return limitsReport('the building limits table has none of its known rows: left alone') end
    local text = grown > 0
        and ('building limits grow past 6 claims: ' .. table.concat(steps, ', ') .. ' per claim (the world\'s multiplier on top)')
        or 'building limits: the game\'s own (they stop growing at 6 claims)'
    if text ~= limitsText then
        log(text)
        limitsText = text
    end
    return limitsReport()
end

-- ---- vertical levels ---------------------------------------------------------------------------------------------
-- DT_DuneTotemData: the console's row lists its vertical levels (level 0, then one per Vertical Staking Unit), each a
-- range below and above the console. The game allows a new level while it is in that list (CanExtendLandclaimVertically:
-- next level < levels), both for the build preview and when the claim completes, and reads a base's range as
-- levels[min(level, last)]: a base above the list counts as its top level. It reads the row itself (its cache holds
-- pointers to the rows), so a longer list counts at once. Rows that can't be extended vertically are left alone.
local LEVELS = '/Game/Dune/Systems/Building/Data/DT_DuneTotemData.DT_DuneTotemData'
local LEVEL_ROWS = { 'Totem_Placeable', 'TotemTemporary_Placeable', 'Totem_Small_Placeable' }
local levelOriginals = {}
local levelsText, levelsBroken

local function applyLevels()
    if levelsBroken then return levelsReport(levelsBroken) end
    local tbl = call(function() local t = LoadAsset(LEVELS) return t end)
    if not valid(tbl) then return levelsReport('the game\'s console table is not loaded yet; trying again') end
    local found, text = 0, nil
    for _, name in ipairs(LEVEL_ROWS) do
        local row = call(function() return tbl:FindRow(name) end)
        local arr = row and call(function() return row.m_VerticalRangeLevels end)
        local now = arr and readList(arr, LEVEL_ENTRY)
        if now then
            found = found + 1
            if not levelOriginals[name] then levelOriginals[name] = now end
            local game = levelOriginals[name]
            local want = call(function() return row.m_bCanBeExtendedVertically end) == true
                and P.extendLevels(game, cfg.levels) or game
            if not syncRow(arr, now, want, game, LEVEL_ENTRY) then
                levelsBroken = 'could not write the vertical levels of ' .. name
                return levelsReport(levelsBroken)
            end
            if name == 'Totem_Placeable' and #want > 0 then
                text = string.format('vertical levels: up to %d per base (the game\'s: %d), %s', #want - 1, #game - 1,
                    P.reachText(want))
            end
        end
    end
    if found == 0 then return levelsReport('the console table has none of its known rows: left alone') end
    if text and text ~= levelsText then
        log(text)
        levelsText = text
    end
    return levelsReport()
end

-- ---- the bases, for the log ---------------------------------------------------------------------------------------
-- Each placed Sub-Fief Console with its plot count (the console's own plot included, as the game counts it). Skipped:
-- the game's hidden copy (no entity, under the world at 0, 0) and consoles of a world being left (they read 0, 0).
local function bases()
    local list = {}
    for _, t in ipairs(call(function() return FindAllOf(TOTEM) end) or {}) do
        if valid(t) then
            local entity = call(function() return t.EntityId.m_Id end)
            local hologram = call(function() return t.m_bIsHologram end)
            local at = call(function() return t:K2_GetActorLocation() end)
            local x, y = at and call(function() return at.X end), at and call(function() return at.Y end)
            local plots = call(function() return #t.m_LandclaimSegmentsInfo.m_LandclaimSegmentsData end)
            if entity and entity ~= 0 and hologram ~= true and x and y and not (x == 0 and y == 0) and plots then
                list[#list + 1] = { x = x, y = y, plots = plots }
            end
        end
    end
    return list
end

local lastBases
local function reportBases()
    local text = P.basesText(bases())
    if text ~= lastBases then
        if text ~= 'no bases' then log(text .. ' (limit ' .. tostring(enforced or own or '?') .. ')') end
        lastBases = text
    end
end

-- The mod's version, from mod.json.
local function version()
    local f = io.open(ROOT .. '/mod.json', 'r')
    local text = f and f:read('a') or ''
    if f then f:close() end
    return text:match('"version"%s*:%s*"([^"]*)"') or '?'
end

-- ---- start --------------------------------------------------------------------------------------------------------
-- A launcher's update keeps the user's mod.ini, so a new version's settings (1.1.0: the Polar Cap's) would show in no
-- menu. The package ships its own as mod.ini.default; mod.ini is rebuilt from it with the user's values, before reading.
do
    local added, why = dofile(ROOT .. '/Scripts/settings_upgrade.lua').apply(ROOT .. '/mod.ini', ROOT .. '/mod.ini.default')
    if added and #added > 0 then
        log('settings added to mod.ini by this version: ' .. table.concat(added, ', '))
    elseif not added and not why:find('^no ') then
        log('mod.ini could not be updated with this version\'s settings: ' .. why)
    end
end
loadSettings()
local function settingsText()
    return shapeText(cfg.plots) .. ', Polar Cap ' .. cfg.polar .. ' plots and ' .. cfg.polarLevels .. ' vertical levels, ' .. cfg.levels .. ' vertical levels, ' .. basesText(cfg.bases) .. ' (Polar Cap ' .. cfg.basesPolar .. '), building limits '
        .. (cfg.grow and 'keep growing' or 'the game\'s own')
end
-- mod.ini changed (Mod Settings wrote it): read it again and apply it.
local function applySettings()
    loadSettings()
    log('settings read: ' .. settingsText())
    limitsBroken, levelsBroken = nil, nil -- a new try
    local plotsOk, plotsWhy = apply()
    local limitsOk, limitsWhy = applyLimits()
    local levelsOk, levelsWhy = applyLevels()
    local polarOk, polarWhy = applyPolar()
    if not polarOk then return false, polarWhy end
    if not plotsOk then return false, plotsWhy end
    if not limitsOk then return false, limitsWhy end
    if not levelsOk then return false, levelsWhy end
    return true
end
-- Mod Settings (NckDotCom's menu), when installed.
pcall(function() dofile(ROOT .. '/Scripts/mod_settings_link.lua').start({ id = 'MorePlots', root = ROOT, log = log,
    onApply = applySettings }) end)
-- A world loaded: name its bases again.
pcall(RegisterLoadMapPostHook, function() lastBases = nil end)

local lastError, errors = nil, 0
LoopInGameThreadWithDelay(EVERY_MS, function()
    local ok, err = pcall(function()
        apply()
        applyLimits()
        applyLevels()
        applyPolar()
        reportBases()
    end)
    if not ok then
        errors = errors + 1
        if err ~= lastError or errors % 100 == 1 then log('error (' .. errors .. '): ' .. tostring(err)) end
        lastError = err
    end
end)

pcall(apply)
pcall(applyLimits)
pcall(applyLevels)
pcall(applyPolar)
log(string.format('ready (%s): %s', version(), settingsText()))
