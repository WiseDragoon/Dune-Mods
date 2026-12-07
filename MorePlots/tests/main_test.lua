-- Offline test of MorePlots/Scripts/main.lua against a fake UE4SS and a fake game, built from what was measured on
-- 2026-12-02 (build 26983797): the building settings' class default holds m_MaxNumLandclaimSegments = 6 from the game's
-- start; each placed Sub-Fief Console (DunePlaceableTotem) lists its plots in m_LandclaimSegmentsInfo
-- .m_LandclaimSegmentsData (the console's own plot included: 6 on both of the user's bases); FindAllOf also returns the
-- game's hidden copy (entity 0, at 0, 0, -5000, no plots).
-- The building limits table (DT_BuildableStructureCategoryData) holds, per category, { claims, max } entries for 1 to 6
-- claims (Totem and Totem_Small one entry, Fireplace flat), as read live; UE4SS arrays grow when read or written past
-- their end, so any such read is recorded and fails the test.
-- Run from the repository root: lua5.4 MorePlots/tests/main_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

-- ---- files: the mod's mod.ini goes to a temporary copy ------------------------------------------------------------
local realOpen, redirect = io.open, {}
io.open = function(path, mode) return realOpen(redirect[path] or path, mode) end
local function readFile(path) local f = realOpen(path, 'r') local s = f:read('a') f:close() return s end
local function writeFile(path, s) local f = realOpen(path, 'w') f:write(s) f:close() end
local iniText = readFile('MorePlots/mod.ini')
local iniFile = os.tmpname()
redirect['MorePlots/mod.ini'] = iniFile
local function setIni(plots, grow, levels, polar, polarLevels)
    local text = iniText
    if plots then text = text:gsub('MaxPlots=%d+', 'MaxPlots=' .. plots) end
    if grow ~= nil then text = text:gsub('GrowBuildingLimits=%a+', 'GrowBuildingLimits=' .. tostring(grow)) end
    if levels then text = text:gsub('MaxVerticalLevels=%d+', 'MaxVerticalLevels=' .. levels) end
    if polar then text = text:gsub('MaxPlotsPolarCap=%d+', 'MaxPlotsPolarCap=' .. polar) end
    if polarLevels then text = text:gsub('MaxVerticalLevelsPolarCap=%d+', 'MaxVerticalLevelsPolarCap=' .. polarLevels) end
    writeFile(iniFile, text)
end

-- ---- logs, the loop, the map hook, the Mod Settings link -----------------------------------------------------------
local logs = {}
print = function(s) logs[#logs + 1] = s end
local function logged(text) for _, l in ipairs(logs) do if l:find(text, 1, true) then return true end end return false end
local function count(text) local n = 0 for _, l in ipairs(logs) do if l:find(text, 1, true) then n = n + 1 end end return n end
local loops, mapHooks = {}, {}
function LoopInGameThreadWithDelay(ms, fn) loops[#loops + 1] = { ms = ms, fn = fn } return #loops end
function RegisterLoadMapPostHook(fn) mapHooks[#mapHooks + 1] = fn end
local function tick(n) for _ = 1, n or 1 do for _, l in ipairs(loops) do l.fn() end end end
local link -- what the mod handed the Mod Settings link
local realDofile = dofile
dofile = function(path)
    if path:match('mod_settings_link%.lua$') then
        return { start = function(o) link = o return {} end }
    end
    return realDofile(path)
end

-- ---- objects. UE4SS's own methods on a null object crash the game: every use is recorded and fails the test.
local touches = {}
local function touched(what) touches[#touches + 1] = what .. debug.traceback('', 3) end
local NULL = setmetatable({}, { __index = function(_, k)
    if k == 'IsValid' then return function() return false end end
    touched('null.' .. tostring(k))
    return function() return NULL end
end, __newindex = function(_, k) touched('null write ' .. tostring(k)) end })

-- The building settings' class default: a reflected int property, read and written like UE4SS does (writes counted).
local cdo, writes
local function newSettings(limit)
    local fields = { m_MaxNumLandclaimSegments = limit }
    -- the per-map table: a TMap<FName, int32> read through ForEach(function(key, value)), values with get/set
    local function newMap(initial)
        local st = { value = initial, sets = 0 }
        return st, { ForEach = function(_, fn)
            fn({ get = function() return { Name = { ToString = function() return 'PolarCap_1' end } } end },
                { get = function() return st.value end, set = function(_, v)
                    if math.type(v) ~= 'integer' then error('an IntProperty takes an integer, got ' .. tostring(v)) end
                    st.value, st.sets = v, st.sets + 1
                end })
        end }
    end
    fields.polar, fields.m_MaxLandclaimSegmentsPerMap = newMap(1)
    fields.polarLevels, fields.m_MaxLandclaimVerticalLevelsPerMap = newMap(3)
    writes = 0
    return setmetatable({}, {
        __index = function(_, k)
            if k == 'IsValid' then return function() return true end end
            return fields[k]
        end,
        __newindex = function(_, k, v)
            if k ~= 'm_MaxNumLandclaimSegments' then error('unexpected write ' .. tostring(k)) end
            if math.type(v) ~= 'integer' then error('an IntProperty takes an integer, got ' .. tostring(v)) end
            fields[k] = v
            writes = writes + 1
        end,
    }), fields
end

-- A placed console with its plots; opts: entity, x, y, plots, hologram.
local function totem(o)
    local data = {}
    for i = 1, o.plots or 0 do data[i] = { m_GridLocation = { X = i, Y = 0 } } end
    return {
        IsValid = function() return true end,
        EntityId = { m_Id = o.entity },
        m_bIsHologram = o.hologram or false,
        K2_GetActorLocation = function() return { X = o.x, Y = o.y, Z = o.z or 7000 } end,
        m_LandclaimSegmentsInfo = { m_LandclaimSegmentsData = data },
        grow = function(self) data[#data + 1] = { m_GridLocation = { X = 9, Y = 9 } } end,
    }
end

-- ---- UE4SS globals ------------------------------------------------------------------------------------------------
local settingsLoaded, misses = true, 0
local totems = {}
function StaticFindObject(path)
    if path == '/Script/DuneSandbox.Default__BuildingSettings' and settingsLoaded then return cdo end
    misses = misses + 1
    return NULL
end
function FindAllOf(name)
    if name ~= 'DunePlaceableTotem' then return nil end
    return #totems > 0 and totems or nil -- UE4SS gives nil when there are none
end

-- The building limits table. A row's array works like UE4SS's TArray: #, [i], [#+1] = { ... } appends, Empty().
local violations = {}
local function newArray(entries)
    local items = {}
    for i, e in ipairs(entries) do items[i] = { m_TargetNumberOfLandclaims = e[1], m_MaximumNumberOfBuildables = e[2] } end
    return setmetatable({ items = items, refuse = false, corruptAt = false, writes = 0 }, {
        __len = function(a) return #a.items end,
        __index = function(a, k)
            if k == 'Empty' then
                return function(self)
                    self.writes = self.writes + 1
                    if not self.refuse then self.items = {} end
                end
            end
            if math.type(k) == 'integer' then
                if k < 1 or k > #a.items then
                    violations[#violations + 1] = 'read past the end: ' .. k .. ' of ' .. #a.items
                    a.items[k] = { m_TargetNumberOfLandclaims = 0, m_MaximumNumberOfBuildables = 0 } -- UE4SS grows it
                end
                return a.items[k]
            end
        end,
        __newindex = function(a, k, v)
            if math.type(k) ~= 'integer' then error('unexpected field ' .. tostring(k)) end
            if type(v) ~= 'table' or math.type(v.m_TargetNumberOfLandclaims) ~= 'integer'
                or math.type(v.m_MaximumNumberOfBuildables) ~= 'integer' then
                error('a limit entry takes two integers')
            end
            a.writes = a.writes + 1
            if a.refuse then return end -- a row whose writes do not take
            if k > #a.items + 1 then violations[#violations + 1] = 'write past the end: ' .. k .. ' of ' .. #a.items end
            a.items[k] = { m_TargetNumberOfLandclaims = v.m_TargetNumberOfLandclaims,
                m_MaximumNumberOfBuildables = k == a.corruptAt and 0 or v.m_MaximumNumberOfBuildables }
        end,
    })
end
local GAME_ROWS = {
    BuildingPiece = { 2500, 3000, 3500, 4000, 4500, 5000 }, Production = { 40, 48, 56, 64, 72, 80 },
    Light = { 30, 36, 42, 48, 54, 60 }, Storage = { 75, 90, 105, 120, 135, 150 },
    Decoration = { 350, 420, 490, 560, 630, 700 }, Doors = { 35, 42, 49, 56, 63, 70 },
    Projections = { 10, 12, 14, 16, 18, 20 }, Totem = { 3 }, Totem_Small = { 2 }, Fireplace = { 5, 5, 5, 5, 5, 5 },
}
local function newTable(rowNames)
    local rows = {}
    for name, maxes in pairs(GAME_ROWS) do
        local entries = {}
        for i, m in ipairs(maxes) do entries[i] = { i, m } end
        rows[name] = { m_BuildableStructureLimitsOnServer = newArray(entries) }
    end
    return {
        IsValid = function() return true end,
        FindRow = function(_, name) if rowNames ~= false then return rows[name] end end,
        rows = rows,
    }
end
local LIMITS_PATH = '/Game/Dune/Systems/Building/Data/DT_BuildableStructureCategoryData.DT_BuildableStructureCategoryData'
local limitsTable, tableLoaded = newTable(), true

-- The console table (DT_DuneTotemData): each row's m_VerticalRangeLevels, entries { m_VerticalRange = { LowerBound =
-- { Type, Value }, UpperBound = { Type, Value } } }, as read live: Totem_Placeable 6 levels (extendable),
-- TotemTemporary_Placeable none, Totem_Small_Placeable one (not extendable).
local function levelItem(lt, lv, ut, uv)
    return { m_VerticalRange = { LowerBound = { Type = lt, Value = lv }, UpperBound = { Type = ut, Value = uv } } }
end
local function newLevelArray(ranges)
    local items = {}
    for i, r in ipairs(ranges) do items[i] = levelItem(0, r[1], 0, r[2]) end
    return setmetatable({ items = items, refuse = false, corruptAt = false, writes = 0 }, {
        __len = function(a) return #a.items end,
        __index = function(a, k)
            if k == 'Empty' then
                return function(self)
                    self.writes = self.writes + 1
                    if not self.refuse then self.items = {} end
                end
            end
            if math.type(k) == 'integer' then
                if k < 1 or k > #a.items then
                    violations[#violations + 1] = 'read past the end of levels: ' .. k .. ' of ' .. #a.items
                    a.items[k] = levelItem(0, 0, 0, 0)
                end
                return a.items[k]
            end
        end,
        __newindex = function(a, k, v)
            if math.type(k) ~= 'integer' then error('unexpected field ' .. tostring(k)) end
            local r = type(v) == 'table' and v.m_VerticalRange
            local lo, hi = r and r.LowerBound, r and r.UpperBound
            if not (lo and hi and math.type(lo.Type) == 'integer' and math.type(hi.Type) == 'integer'
                and type(lo.Value) == 'number' and type(hi.Value) == 'number') then
                error('a vertical level takes { m_VerticalRange = { LowerBound = { Type, Value }, UpperBound = ... } }')
            end
            a.writes = a.writes + 1
            if a.refuse then return end
            if k > #a.items + 1 then violations[#violations + 1] = 'write past the end of levels: ' .. k end
            a.items[k] = levelItem(lo.Type, k == a.corruptAt and 0 or lo.Value, hi.Type, hi.Value)
        end,
    })
end
local GAME_LEVELS = {}
for k = 0, 5 do GAME_LEVELS[k + 1] = { -2304 - 1536 * k, 2816 + 2048 * k } end
local function newConsoleTable()
    local rows = {
        Totem_Placeable = { m_bCanBeExtendedVertically = true, m_VerticalRangeLevels = newLevelArray(GAME_LEVELS) },
        TotemTemporary_Placeable = { m_bCanBeExtendedVertically = true, m_VerticalRangeLevels = newLevelArray({}) },
        Totem_Small_Placeable = { m_bCanBeExtendedVertically = false,
            m_VerticalRangeLevels = newLevelArray({ { -1280, 1792 } }) },
    }
    return { IsValid = function() return true end, FindRow = function(_, name) return rows[name] end, rows = rows }
end
local LEVELS_PATH = '/Game/Dune/Systems/Building/Data/DT_DuneTotemData.DT_DuneTotemData'
local consoleTable, consoleLoaded = newConsoleTable(), true
local function levels(name)
    local t = {}
    for i, e in ipairs(consoleTable.rows[name].m_VerticalRangeLevels.items) do
        local r = e.m_VerticalRange
        t[i] = { r.LowerBound.Value, r.UpperBound.Value, r.LowerBound.Type, r.UpperBound.Type }
    end
    return t
end
local function isGameLevels(name, game)
    local t = levels(name)
    if #t ~= #game then return false end
    for i, g in ipairs(game) do if t[i][1] ~= g[1] or t[i][2] ~= g[2] then return false end end
    return true
end

-- The composed limits table: TotemsTotal holds the consoles' limit per map (a TMap<EDuneMapId, int32> read through
-- ForEach, values with get/set) and per server (an int), as read live 2026-12-06: PolarCap_1 1, DeepDesert 3, HaggaBasin 3; 3.
local COMPOSED_PATH = '/Game/Dune/Systems/Building/Data/DT_BuildableStructureComposedLimitsData.DT_BuildableStructureComposedLimitsData'
local composedTable, composedRow
local function newComposed()
    local vals = { PolarCap_1 = 1, DeepDesert = 3, HaggaBasin = 3 }
    local order = { 'PolarCap_1', 'DeepDesert', 'HaggaBasin' }
    composedRow = { vals = vals, m_LimitNumberOfBuildablesPerMap = { ForEach = function(_, fn)
        for _, name in ipairs(order) do
            fn({ get = function() return { Name = { ToString = function() return name end } } end },
                { get = function() return vals[name] end, set = function(_, v)
                    if math.type(v) ~= 'integer' then error('an IntProperty takes an integer, got ' .. tostring(v)) end
                    vals[name] = v
                end })
        end
    end } }
    local row = setmetatable({}, { __index = function(_, k)
        if k == 'm_LimitNumberOfBuildablesPerServer' then return vals.server end
        return composedRow[k]
    end, __newindex = function(_, k, v)
        if k ~= 'm_LimitNumberOfBuildablesPerServer' or math.type(v) ~= 'integer' then error('unexpected write ' .. tostring(k)) end
        vals.server = v
    end })
    vals.server = 3
    composedTable = { IsValid = function() return true end, FindRow = function(_, name) if name == 'TotemsTotal' then return row end end }
end
newComposed()

function LoadAsset(path)
    if path == COMPOSED_PATH then return composedTable, true end
    if path == LIMITS_PATH and tableLoaded then return limitsTable, true end
    if path == LEVELS_PATH and consoleLoaded then return consoleTable, true end
    return NULL, false
end
local function limits(name)
    local t = {}
    for i, e in ipairs(limitsTable.rows[name].m_BuildableStructureLimitsOnServer.items) do
        if e.m_TargetNumberOfLandclaims ~= i then t[i] = 'claims ' .. e.m_TargetNumberOfLandclaims .. ' at ' .. i
        else t[i] = e.m_MaximumNumberOfBuildables end
    end
    return t
end
local function isGame(name)
    local t = limits(name)
    if #t ~= #GAME_ROWS[name] then return false end
    for i, m in ipairs(GAME_ROWS[name]) do if t[i] ~= m then return false end end
    return true
end
local function allWrites()
    local n = 0
    for _, r in pairs(limitsTable.rows) do n = n + r.m_BuildableStructureLimitsOnServer.writes end
    return n
end

local P_TOP = 69 -- building limits are written up to 49 plots + 20 vertical levels
local fields
local function boot(limit, plots, grow, vertical)
    logs, loops, mapHooks, link, misses = {}, {}, {}, nil, 0
    cdo, fields = newSettings(limit)
    limitsTable = newTable() -- a game start: the game's own table
    consoleTable = newConsoleTable()
    newComposed()
    setIni(plots, grow, vertical)
    realDofile('MorePlots/Scripts/main.lua')
end

-- ---- start: the default setting (12) raises the game's 6 at once -------------------------------------------------
totems = {}
boot(6)
check(fields.m_MaxNumLandclaimSegments == 12 and writes == 1, 'start: the game\'s 6 raised to the default 12, once')
check(logged('the game\'s own limit: 6 plots per base'), 'the game\'s own limit logged')
check(logged('limit set: 12 plots per base (up to a 3x4)'), 'the new limit logged, with its shape')
check(logged('ready (1.2.1): 12 plots per base (up to a 3x4), Polar Cap 1 plots and 2 vertical levels, 10 vertical levels, 3 bases (Polar Cap 1), building limits keep growing'),
    'ready, with the version')
check(#loops == 1 and loops[1].ms == 2000, 'one loop, every 2 s')
check(link and link.id == 'MorePlots' and type(link.onApply) == 'function', 'Mod Settings link started, with an apply')
check(#mapHooks == 1, 'a map-load hook')
tick(5)
check(writes == 1, 'nothing written while the game keeps the limit')
check(misses == 0, 'the settings object is looked up once (a miss costs 35 ms)')

-- ---- something puts the game's value back: written again, logged once ---------------------------------------------
fields.m_MaxNumLandclaimSegments = 6
tick()
check(fields.m_MaxNumLandclaimSegments == 12 and writes == 2, 'the game\'s value put back: 12 again')
check(logged('the plot limit was set back to 6 (1 time); 12 again'), 'the reset logged')
fields.m_MaxNumLandclaimSegments = 6
tick()
check(fields.m_MaxNumLandclaimSegments == 12 and count('was set back') == 1, 'a second reset: fixed, not logged again')

-- ---- Mod Settings changes the setting -----------------------------------------------------------------------------
setIni(9)
local ok, why = link.onApply()
check(ok == true and why == nil, 'apply accepted')
check(fields.m_MaxNumLandclaimSegments == 9, 'lowered to 9 at once')
check(logged('settings read: 9 plots per base (up to a 3x3)') and logged('limit set: 9 plots per base (up to a 3x3)'),
    'the change logged')
setIni(25)
check(link.onApply() == true and fields.m_MaxNumLandclaimSegments == 25, 'raised to 25 at once')
setIni(6)
check(link.onApply() == true and fields.m_MaxNumLandclaimSegments == 6, 'back to the game\'s 6')
setIni(500)
check(link.onApply() == true and fields.m_MaxNumLandclaimSegments == 49, 'a value past the range: 49')
setIni(nil)
check(link.onApply() == true and fields.m_MaxNumLandclaimSegments == 12, 'the default again')

-- ---- the bases, logged when they change --------------------------------------------------------------------------
local home = totem({ entity = 7554225059888689570, x = 128424, y = 50907, plots = 6 })
local second = totem({ entity = -7172321575859589813, x = 254066, y = -183668, plots = 6 })
totems = {
    totem({ entity = 0, x = 0, y = 0, z = -5000, plots = 0 }),         -- the game's hidden copy
    totem({ entity = 0, x = 5000, y = 5000, plots = 0 }),              -- a copy with no entity anywhere else
    home, second,
    totem({ entity = 42, x = 130000, y = 52000, plots = 1, hologram = true }), -- a build preview of a console
    totem({ entity = 77, x = 0, y = 0, plots = 6 }),                   -- a console of a world being left
    NULL,                                                              -- an entry gone null
}
tick()
check(logged('2 bases: 6 plots at (1284, 509) m, 6 plots at (2541, -1837) m (limit 12)'), 'both bases logged, others skipped')
tick(3)
check(count('2 bases:') == 1, 'unchanged bases: logged once')
home:grow()
tick()
check(logged('2 bases: 7 plots at (1284, 509) m, 6 plots at (2541, -1837) m (limit 12)'),
    'a 7th plot claimed: logged, the base in its place (by position, not text)')
mapHooks[1]()
tick()
check(count('7 plots at (1284, 509) m') == 2, 'a world loaded: the bases logged again')
totems = {}
tick()
check(not logged('no bases'), 'no bases (the main menu): nothing logged')

-- ---- a game limit above the setting is never lowered --------------------------------------------------------------
boot(8, 6)
check(fields.m_MaxNumLandclaimSegments == 8 and writes == 0, 'the game\'s 8 kept over a setting of 6')
check(logged('the game\'s own limit: 8 plots per base') and not logged('limit set:'), 'logged as the game\'s own, nothing set')
setIni(12)
check(link.onApply() == true and fields.m_MaxNumLandclaimSegments == 12, 'a setting above it still raises it')
setIni(6)
check(link.onApply() == true and fields.m_MaxNumLandclaimSegments == 8, 'lowering it stops at the game\'s own 8')

-- ---- the settings object not there yet: retried, then applied ----------------------------------------------------
settingsLoaded = false
boot(6, 16)
check(writes == 0 and logged('the game\'s building settings are not loaded yet; trying again'), 'not loaded: said once')
tick(2)
check(count('not loaded yet') == 1 and misses == 3, 'retried every pass (one lookup each), said once')
settingsLoaded = true
tick()
check(fields.m_MaxNumLandclaimSegments == 16 and logged('limit set: 16 plots per base (up to a 4x4)'), 'applied once there')
tick(3)
check(misses == 3 and writes == 1, 'then kept: no more lookups or writes')

-- ---- a write that does not take (the value reads back unchanged) -------------------------------------------------
local stubborn = setmetatable({}, {
    __index = function(_, k) if k == 'IsValid' then return function() return true end end return 6 end,
    __newindex = function() end,
})
logs, loops = {}, {}
setIni(12)
cdo = stubborn
realDofile('MorePlots/Scripts/main.lua')
check(logged('could not write the game\'s plot limit (m_MaxNumLandclaimSegments)'), 'a write that did not take: logged')
check(not logged('limit set:'), 'and not reported as set')
tick(3)
check(count('could not write') == 1, 'not repeated every pass')

-- ---- a failing totem listing: no bases, no error, the limit still kept -------------------------------------------
boot(6, 12)
local listing = FindAllOf
FindAllOf = function() error('listing failed') end
fields.m_MaxNumLandclaimSegments = 6
tick()
check(not logged('listing failed') and not logged('error ('), 'a failing listing is caught (no bases)')
check(fields.m_MaxNumLandclaimSegments == 12, 'the limit is still kept in that pass')
FindAllOf = listing

-- ---- building limits: grown at start, by each row's own step ------------------------------------------------------
totems = {}
boot(6)
local b = limits('BuildingPiece')
check(#b == 69 and b[6] == 5000 and b[7] == 5500 and b[11] == 7500 and b[17] == 10500 and b[21] == 12500 and
    b[69] == 36500, 'building pieces: the game\'s 6 entries, then +500 a claim up to 69 claims (49 plots + 20 levels)')
check(limits('Storage')[11] == 225 and limits('Decoration')[11] == 1050 and limits('Production')[11] == 120 and
    limits('Doors')[11] == 105 and limits('Light')[11] == 90 and limits('Projections')[11] == 30, 'each row by its own step')
check(isGame('Totem') and isGame('Totem_Small') and isGame('Fireplace'), 'one-entry and flat rows left as the game\'s')
check(logged('building limits grow past 6 claims: +500 building pieces, +70 decoration, +15 storage, +8 production, ' ..
    '+7 doors, +6 light, +2 projections per claim (the world\'s multiplier on top)'), 'the growth logged')
local w = allWrites()
tick(5)
check(allWrites() == w, 'grown once: no rewrites while the table holds')
check(count('building limits grow') == 1, 'logged once')

-- ---- off and on again, from Mod Settings -------------------------------------------------------------------------
setIni(nil, false)
check(link.onApply() == true, 'off: accepted')
for name in pairs(GAME_ROWS) do check(isGame(name), 'off: the game\'s own row back: ' .. name) end
check(logged('building limits: the game\'s own (they stop growing at 6 claims)'), 'off: logged')
check(fields.m_MaxNumLandclaimSegments == 12, 'off: the plot limit is not touched')
setIni(nil, true)
check(link.onApply() == true and #limits('BuildingPiece') == P_TOP and limits('Storage')[17] == 315, 'on again: grown again')

-- ---- the game loads its table again: grown again on the next pass ------------------------------------------------
limitsTable = newTable()
check(isGame('BuildingPiece'), 'a reloaded table is the game\'s')
tick()
check(#limits('BuildingPiece') == P_TOP and limits('Decoration')[12] == 1120, 'grown again within a pass')

-- ---- the table not loaded yet: said once, retried, applied when there ---------------------------------------------
tableLoaded = false
boot(6)
check(fields.m_MaxNumLandclaimSegments == 12, 'no table: the plot limit is still set')
check(logged('the game\'s building limits table is not loaded yet; trying again'), 'no table: said')
tick(3)
check(count('limits table is not loaded yet') == 1, 'said once')
tableLoaded = true
tick()
check(#limits('BuildingPiece') == P_TOP and logged('building limits grow past 6 claims'), 'grown once the table is there')

-- ---- a write that does not take: said once, and the plot limit is not hidden by it -------------------------------
logs, loops, mapHooks, link = {}, {}, {}, nil
cdo, fields = newSettings(6)
limitsTable = newTable()
limitsTable.rows.Storage.m_BuildableStructureLimitsOnServer.refuse = true
setIni(9, true)
realDofile('MorePlots/Scripts/main.lua')
check(logged('could not write the building limits of Storage'), 'a refused write is said')
check(fields.m_MaxNumLandclaimSegments == 9 and logged('limit set: 9 plots per base'), 'the plot limit is set all the same')
local refusedWrites = allWrites()
tick(3)
check(count('could not write the building limits') == 1, 'said once, not every pass')
check(allWrites() == refusedWrites, 'no more writes after a failed one')
setIni(10, true)
local ok2, why2 = link.onApply()
check(ok2 == false and why2 == 'could not write the building limits of Storage', 'Mod Settings is told why')
check(fields.m_MaxNumLandclaimSegments == 10, 'and the plot limit still applied')
check(allWrites() > refusedWrites, 'a settings change tries again')

-- ---- a write that goes wrong part way: the game's own row is put back ----------------------------------------------
logs, loops, mapHooks, link = {}, {}, {}, nil
cdo, fields = newSettings(6)
limitsTable = newTable()
limitsTable.rows.Doors.m_BuildableStructureLimitsOnServer.corruptAt = 10
setIni(12, true)
realDofile('MorePlots/Scripts/main.lua')
check(logged('could not write the building limits of Doors'), 'a write that read back wrong is said')
check(isGame('Doors'), 'and the game\'s own row is back, not the wrong one')

-- ---- a table with none of the rows: left alone, said once --------------------------------------------------------
logs, loops, mapHooks, link = {}, {}, {}, nil
cdo, fields = newSettings(6)
limitsTable = newTable(false)
setIni(12, true)
realDofile('MorePlots/Scripts/main.lua')
tick(2)
check(count('the building limits table has none of its known rows: left alone') == 1, 'unknown table: said once')
check(allWrites() == 0, 'unknown table: nothing written')

-- ---- vertical levels: the console's row grown to the setting at start -------------------------------------------
totems = {}
boot(6)
local lv = levels('Totem_Placeable')
check(#lv == 11, 'vertical levels: the console row lists levels 0 to 10 (the default 10)')
check(lv[7][1] == -11520 and lv[7][2] == 15104 and lv[11][1] == -17664 and lv[11][2] == 23296,
    'levels 6 and 10 by the game\'s own step (15.36 m down, 20.48 m up)')
check(lv[11][3] == 0 and lv[11][4] == 0, 'bound types as the game\'s (exclusive)')
check(isGameLevels('Totem_Placeable', { table.unpack(GAME_LEVELS) }) == false and lv[6][1] == -9984 and lv[6][2] == 13056,
    'the game\'s levels kept as they were, up to 5')
check(isGameLevels('Totem_Small_Placeable', { { -1280, 1792 } }) and #levels('TotemTemporary_Placeable') == 0,
    'consoles that can\'t grow are left alone')
check(consoleTable.rows.Totem_Small_Placeable.m_VerticalRangeLevels.writes == 0, 'and never written')
check(logged('vertical levels: up to 10 per base (the game\'s: 5), up to 233 m above the console and 177 m below it'),
    'the vertical levels logged')
local lw = consoleTable.rows.Totem_Placeable.m_VerticalRangeLevels.writes
tick(5)
check(consoleTable.rows.Totem_Placeable.m_VerticalRangeLevels.writes == lw and count('vertical levels: up to') == 1,
    'grown once, logged once')

-- ---- the setting changed from Mod Settings: lower, the game's, higher ---------------------------------------------
setIni(nil, nil, 7)
check(link.onApply() == true and #levels('Totem_Placeable') == 8, 'lowered to 7: levels 0 to 7')
setIni(nil, nil, 5)
check(link.onApply() == true and isGameLevels('Totem_Placeable', GAME_LEVELS), 'back to 5: the game\'s own row')
check(logged('vertical levels: up to 5 per base (the game\'s: 5), up to 131 m above the console and 100 m below it'),
    'the game\'s own logged')
setIni(nil, nil, 20)
check(link.onApply() == true and #levels('Totem_Placeable') == 21 and levels('Totem_Placeable')[21][2] == 43776, 'up to 20')
check(fields.m_MaxNumLandclaimSegments == 12 and #limits('BuildingPiece') == P_TOP, 'plots and limits untouched by it')

-- ---- the console table loaded again: grown again ------------------------------------------------------------------
consoleTable = newConsoleTable()
tick()
check(#levels('Totem_Placeable') == 21, 'a reloaded console table is grown again within a pass')

-- ---- the console table not loaded yet: said once, then applied ---------------------------------------------------
consoleLoaded = false
boot(6)
tick(2)
check(count('the game\'s console table is not loaded yet; trying again') == 1, 'no console table: said once')
check(fields.m_MaxNumLandclaimSegments == 12 and #limits('BuildingPiece') == P_TOP, 'the rest applied all the same')
consoleLoaded = true
tick()
check(#levels('Totem_Placeable') == 11, 'grown once the table is there')

-- ---- a write that does not take, or reads back wrong ---------------------------------------------------------------
logs, loops, mapHooks, link = {}, {}, {}, nil
cdo, fields = newSettings(6)
limitsTable, consoleTable = newTable(), newConsoleTable()
consoleTable.rows.Totem_Placeable.m_VerticalRangeLevels.refuse = true
setIni(12, true, 10)
realDofile('MorePlots/Scripts/main.lua')
check(logged('could not write the vertical levels of Totem_Placeable'), 'a refused write is said')
check(fields.m_MaxNumLandclaimSegments == 12 and #limits('BuildingPiece') == P_TOP, 'plots and limits applied all the same')
local refused = consoleTable.rows.Totem_Placeable.m_VerticalRangeLevels.writes
tick(3)
check(count('could not write the vertical levels') == 1 and
    consoleTable.rows.Totem_Placeable.m_VerticalRangeLevels.writes == refused, 'said once; no more writes after it')
local ok3, why3 = link.onApply()
check(ok3 == false and why3 == 'could not write the vertical levels of Totem_Placeable', 'Mod Settings is told why')

logs, loops, mapHooks, link = {}, {}, {}, nil
cdo, fields = newSettings(6)
limitsTable, consoleTable = newTable(), newConsoleTable()
consoleTable.rows.Totem_Placeable.m_VerticalRangeLevels.corruptAt = 9
setIni(12, true, 10)
realDofile('MorePlots/Scripts/main.lua')
check(logged('could not write the vertical levels of Totem_Placeable'), 'a write that read back wrong is said')
check(isGameLevels('Totem_Placeable', GAME_LEVELS), 'and the game\'s own levels are back, not the wrong ones')

-- ---- a console that can't be extended vertically is never grown, whatever its levels (a what-if: two levels) ------
logs, loops, mapHooks, link = {}, {}, {}, nil
cdo, fields = newSettings(6)
limitsTable, consoleTable = newTable(), newConsoleTable()
consoleTable.rows.Totem_Small_Placeable.m_VerticalRangeLevels = newLevelArray({ { -1280, 1792 }, { -2560, 3584 } })
setIni(12, true, 10)
realDofile('MorePlots/Scripts/main.lua')
check(#levels('Totem_Small_Placeable') == 2 and #levels('Totem_Placeable') == 11, 'only consoles that can be extended grow')

-- ---- the Polar Cap's own limit --------------------------------------------------------------------------------------
cdo, fields = newSettings(6)
check(fields.polar.value == 1, 'the game\'s Polar Cap limit: 1')
setIni(12, true, 10, 4)
realDofile('MorePlots/Scripts/main.lua')
check(fields.polar.value == 4 and fields.polar.sets == 1, 'the Polar Cap limit raised to the setting, once')
check(logged('the game\'s own Polar Cap limit: 1 plot per base') and logged('Polar Cap limit set: 4 plots per base'), 'logged')
check(fields.polarLevels.value == 3 and fields.polarLevels.sets == 0, 'the vertical limit left at the game\'s 3 by default')
tick(5)
check(fields.polar.sets == 1, 'nothing written while the game keeps it')
fields.polar.value = 1
tick(1)
check(fields.polar.value == 4 and fields.polar.sets == 2, 'put back if the game resets it')
setIni(12, true, 10, 1)
check(link.onApply(), 'applying the setting again')
check(fields.polar.value == 1, 'lowered to the game\'s own at once')
setIni(12, true, 10, 1, 6)
check(link.onApply(), 'applying the vertical setting')
check(fields.polarLevels.value == 7 and fields.polarLevels.sets == 1, '6 Vertical Staking Units: the map\'s number is 7')
check(logged('the game\'s own Polar Cap limit: 2 Vertical Staking Units per base') and
    logged('Polar Cap limit set: 6 Vertical Staking Units per base'), 'vertical logged in units')
setIni(12, true, 10, 1, 2)
check(link.onApply() and fields.polarLevels.value == 3, 'lowered to the game\'s own 3 at once')

-- ---- the bases limit: the game's values untouched by default, raised per map by the settings -------------------------
boot(6)
tick()
check(composedRow.vals.HaggaBasin == 3 and composedRow.vals.PolarCap_1 == 1 and composedRow.vals.DeepDesert == 3
    and composedRow.vals.server == 3 and limits('Totem')[1] == 3, 'bases: the game\'s own values by default')
local function setBases(h, p)
    local text = iniText:gsub('MaxBases=%d+', 'MaxBases=' .. h):gsub('MaxBasesPolarCap=%d+', 'MaxBasesPolarCap=' .. p)
    writeFile(iniFile, text)
end
setBases(6, 2)
check(link.onApply() == true, 'bases: apply accepted')
check(composedRow.vals.HaggaBasin == 6 and composedRow.vals.PolarCap_1 == 2, 'bases: raised per map')
check(composedRow.vals.DeepDesert == 3, 'bases: the Deep Desert left alone')
check(composedRow.vals.server == 11 and limits('Totem')[1] == 11, 'bases: the per-server and the Totem category limits are the total over the maps (6 + 2 + the Deep Desert\'s 3)')
check(logged('Hagga Basin limit set: 6 bases') and logged('Polar Cap limit set: 2 bases'), 'bases: logged')
composedRow.vals.HaggaBasin = 3 -- a table reloaded: written again
tick()
check(composedRow.vals.HaggaBasin == 6, 'bases: written again when put back')
setBases(3, 1)
check(link.onApply() == true and composedRow.vals.HaggaBasin == 3 and composedRow.vals.PolarCap_1 == 1
    and composedRow.vals.server == 3 and limits('Totem')[1] == 3, 'bases: back to the game\'s')

check(#violations == 0, 'no array read or written past its end:\n' .. table.concat(violations, '\n'))
check(#touches == 0, 'no null object was used:\n' .. table.concat(touches, '\n'))
os.remove(iniFile)
print = function(...) io.stdout:write(table.concat({ ... }, '\t') .. '\n') end
print(passed .. ' checks passed')

