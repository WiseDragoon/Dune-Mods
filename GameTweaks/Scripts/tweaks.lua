-- Game Tweaks: the rules, kept apart from the game so they can be tested offline (tests/tweaks_test.lua).
local T = {}

-- The vehicle limit: the console variable Vehicle.MaxVehiclesPerPlayer (the game's own value: 10).
T.VEHICLES_MIN, T.VEHICLES_MAX = 10, 50 -- the setting's range: never under the game's own
T.VEHICLES_DEFAULT = 20

-- Learning schematics anywhere: on unless the user turns it off (mod.ini's SchematicsAnywhere).
T.SCHEMATICS_DEFAULT = true

-- Autoloot (mod.ini's AutolootEnemies and AutolootCorpses): both off unless the user turns them on.
T.LOOT_ENEMIES_DEFAULT = false
T.LOOT_CORPSES_DEFAULT = false

-- The Stilltent's water gather rate (mod.ini's StilltentWaterMultiplier): how many times the game's own rate, a whole number.
-- A tent gains water in steps: AMOUNT units (of 200: a unit is 0.005 of its bar) every SECONDS, both fields of the tent's row
-- in the placeable table, CDT_PlaceableData: m_WaterGenerationAmountPerUpdate (1) and m_WaterGenerationRateInSecs (5.0 in a
-- Stilltent, 3.75 in a Double-sealed one). The game copies the row's numbers into the tent when it makes the tent. The mod
-- multiplies the AMOUNT and leaves the interval as the game has it: the rate is then exactly the multiplier times the game's own,
-- whatever the interval is. (The interval is no lever: the game updates water once a second, so a row's interval is rounded up
-- to whole seconds, with 1 as the least; 3.75 s is 4 s in game, and 0.75 s gave one step a second. The amount was seen to work:
-- 3 gave 3 units a second.) All read and seen live 2026-12-12. (The game's own cheat function SetPlaceableWaterGenerationRate
-- is no way either: it acts on whatever the player's camera points at.)
T.TENT_RATE_DEFAULT, T.TENT_RATE_MIN, T.TENT_RATE_MAX = 1, 1, 5 -- 1: the game's own rate, nothing is written
T.TENT_ROWS = { 'Stilltent_Placeable', 'Stilltent_Placeable_Unique_01' } -- the rows of the Stilltent and the Double-sealed Stilltent
T.TENT_FIELD = 'm_WaterGenerationAmountPerUpdate'

-- A whole number from mod.ini's text, rounded and kept within lo..hi; anything that is not a number is the default.
local function whole(text, default, lo, hi)
    local n = tonumber(text)
    if not n or n ~= n or n == math.huge or n == -math.huge then n = default end
    n = math.floor(n + 0.5)
    if n < lo then return lo elseif n > hi then return hi end
    return n
end

-- true/yes/1/on or false/no/0/off from mod.ini's text (any case, spaces around are fine); anything else, or nothing, is
-- the default.
local function flag(text, default)
    local word = tostring(text or ''):match('^%s*(.-)%s*$'):lower()
    if word == 'true' or word == 'yes' or word == '1' or word == 'on' then return true end
    if word == 'false' or word == 'no' or word == '0' or word == 'off' then return false end
    return default
end

-- Dungeon unlocks by clear time: the numbers of the user's rule (2026-12-08, rounding 2026-12-09), each a setting of
-- mod.ini (the test checks the file says the same). A dungeon cleared within FAST minutes unlocks FAST_LEVELS levels above
-- the difficulty that was run; after that each block of STEP minutes costs a level (a block counts as soon as it starts),
-- down to MIN_LEVELS.
T.DUNGEONS_DEFAULT = true
T.GLOBAL_DUNGEONS_DEFAULT = false
T.DUNGEON_NUMBERS = { -- mod.ini key -> { default, min, max }
    DungeonFastMinutes = { 15, 1, 120 },
    DungeonFastLevels = { 10, 1, 100 },
    DungeonStepMinutes = { 2, 1, 60 },
    DungeonMinLevels = { 5, 1, 100 },
}
T.DUNGEON_ENTRY_MAX = 998 -- the game's own highest difficulty is 999 (its asset's Max) and it unlocks the entry + 1

local function dungeonNumber(values, key)
    local n = T.DUNGEON_NUMBERS[key]
    return whole(values[key], n[1], n[2], n[3])
end

-- The settings from mod.ini's values (text).
function T.settings(values)
    values = values or {}
    local s = {
        vehicles = whole(values.VehicleLimit, T.VEHICLES_DEFAULT, T.VEHICLES_MIN, T.VEHICLES_MAX),
        schematics = flag(values.SchematicsAnywhere, T.SCHEMATICS_DEFAULT),
        dungeons = flag(values.DungeonUnlock, T.DUNGEONS_DEFAULT),
        globalDungeons = flag(values.GlobalDungeonUnlocks, T.GLOBAL_DUNGEONS_DEFAULT),
        fastMinutes = dungeonNumber(values, 'DungeonFastMinutes'),
        fastLevels = dungeonNumber(values, 'DungeonFastLevels'),
        stepMinutes = dungeonNumber(values, 'DungeonStepMinutes'),
        minLevels = dungeonNumber(values, 'DungeonMinLevels'),
        lootEnemies = flag(values.AutolootEnemies, T.LOOT_ENEMIES_DEFAULT),
        lootCorpses = flag(values.AutolootCorpses, T.LOOT_CORPSES_DEFAULT),
        tentWater = whole(values.StilltentWaterMultiplier, T.TENT_RATE_DEFAULT, T.TENT_RATE_MIN, T.TENT_RATE_MAX),
    }
    s.minLevels = math.min(s.minLevels, s.fastLevels) -- the floor is never above the best
    return s
end

-- The amount per update to put in a tent's row for a multiplier of the game's own rate: the row's own amount (what it held
-- before this mod wrote it) times the multiplier. With a multiplier of 1 that is the row's own amount, untouched (what puts a
-- row back). nil for an own amount that is not a whole positive number (a field the game changed under us: nothing to scale),
-- or a multiplier that is not a whole number from 1 up.
function T.tentAmount(own, multiplier)
    if type(own) ~= 'number' or not (own >= 1 and own < math.huge) or own ~= math.floor(own) then return nil end
    if type(multiplier) ~= 'number' or multiplier ~= math.floor(multiplier) or multiplier < T.TENT_RATE_MIN or multiplier > T.TENT_RATE_MAX then return nil end
    return math.tointeger(own * multiplier)
end

-- The vehicle limit to write, and the warning to write with it (nil: leave the warning alone). `own` holds the game's
-- own values, read before this mod first wrote them: { limit = 10, warning = 8 }.
-- The limit is the setting, but never under the game's own (if a patch raises the game's past the setting, the game's
-- stands). The warning is where the game's notice turns from info to warning (the limit itself is the error): it keeps
-- the game's own distance below the limit, 2, so a limit of 50 warns at 48 and not from the 8th vehicle on. A game
-- warning that is not between 1 and its limit (a variable that is gone reads 0) is left alone.
function T.vehicleTargets(setting, own)
    local limit = math.max(setting, own.limit)
    if not own.warning or own.warning < 1 or own.warning > own.limit then return limit end
    return limit, limit - (own.limit - own.warning)
end

-- ---- learning schematics anywhere ---------------------------------------------------------------------------------
-- The game refuses to consume a schematic outside a watersealed shelter (UI/INVENTORY_CANT_CONSUME_SCHEMATIC_IN_LOCATION),
-- unless its console variable AllowConsumeUniqueSchematicsInInvalidLocation is on (it starts off). The rule matters when
-- dying costs you items; when it costs nothing it is only a hassle. So the mod turns the variable on while the world's
-- two death rules, "Dropped on death" (DropEquipmentOnDeath) and "Lost on sandworm death" (SandwormConsequences), both
-- read None. Both are the game's EServerCustomEquipmentLossRule: All, Backpack, Default, None (Default is the game's
-- own choice for the difficulty, not None).

-- Whether a loss rule is None, from the name the game's list gives its value ("EServerCustomEquipmentLossRule::None").
-- The "::" matters: an unknown value's name comes back as a bare "None".
function T.isNone(name) return type(name) == 'string' and name:find('::None$') ~= nil end

-- true when the world loses no item on a death (both rules None), false when something is lost, nil when either rule is
-- not known (nil).
function T.noItemLoss(dropName, sandwormName)
    if dropName == nil or sandwormName == nil then return nil end
    return T.isNone(dropName) and T.isNone(sandwormName)
end

-- The value to give the game's variable: 1 when the setting is on and the world loses nothing, else the game's own
-- value (the rule stays as the game has it, also when the rules are not known).
function T.schematicTarget(enabled, noLoss, own)
    if enabled and noLoss == true then return 1 end
    return own
end

-- ---- dungeon unlocks by clear time ---------------------------------------------------------------------------------------------
-- The game's unlock is computed on every check: best completed difficulty of the dungeon + 1 (DungeonCoordinatorComponent's
-- list of best completions, one entry per dungeon; the game's GetMaxUnlockedDifficulty). The mod raises an entry, so the
-- unlock is `levels` above the difficulty RUN: entry = difficulty + levels - 1.

-- The whole seconds the HUD clock shows for a run's end, from the two times as the engine's date getters give them, each
-- { year, month, day, hour, minute, second, millisecond }; nil when they are not a real run (a time that was never set reads
-- year 1, an end before the start or under a second after it, a span of over 30 days). The game's timer is the wall clock,
-- from the start to the kill, a pause included; the HUD drops the fraction of a second.
local MAX_RUN_MS = 30 * 86400 * 1000

-- Days since 1970-01-01 of a calendar date (Howard Hinnant's days_from_civil), so a run over midnight, a month or a year
-- subtracts right, with no time zone or daylight saving in it.
local function dayNumber(y, m, d)
    if m <= 2 then y = y - 1 end
    local era = y // 400
    local yoe = y - era * 400
    local doy = (153 * (m + (m > 2 and -3 or 9)) + 2) // 5 + d - 1
    local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
    return era * 146097 + doe - 719468
end

local function timeMs(p)
    if type(p) ~= 'table' then return nil end
    local v = {}
    for i = 1, 7 do
        v[i] = type(p[i]) == 'number' and math.tointeger(p[i])
        if not v[i] then return nil end
    end
    local y, mo, d, h, mi, s, ms = table.unpack(v)
    if y < 2000 or y > 9999 or mo < 1 or mo > 12 or d < 1 or d > 31 or h < 0 or h > 23 or mi < 0 or mi > 59
        or s < 0 or s > 59 or ms < 0 or ms > 999 then return nil end
    return dayNumber(y, mo, d) * 86400000 + ((h * 60 + mi) * 60 + s) * 1000 + ms
end

function T.runSeconds(start, finish)
    local a, b = timeMs(start), timeMs(finish)
    if not a or not b then return nil end
    local span = b - a
    if span < 1000 or span > MAX_RUN_MS then return nil end
    return span // 1000
end

-- The levels a run of that many whole seconds unlocks above the difficulty run: FAST_LEVELS up to the fast time, then one
-- less for each block of STEP minutes that has started after it, never under MIN_LEVELS. With 15, 10, 2 and 5: 15:00 is
-- 10, 15:01 is 9, 17:00 is 9, 17:01 is 8, 19:00 is 8, 19:01 is 7, 23:00 is 6, 23:01 and longer are 5.
function T.dungeonLevels(seconds, cfg)
    local fast, step = cfg.fastMinutes * 60, cfg.stepMinutes * 60
    if seconds <= fast then return cfg.fastLevels end
    local lost = (seconds - fast + step - 1) // step -- the blocks that have started
    return math.max(cfg.minLevels, cfg.fastLevels - lost)
end

-- The list entry that gives that unlock: the difficulty run plus the levels, minus 1 (the game adds its own 1 to the entry).
-- nil when the difficulty or the time is not a whole number in range.
function T.dungeonTarget(difficulty, seconds, cfg)
    if math.type(difficulty) ~= 'integer' or difficulty < 1 or math.type(seconds) ~= 'integer' or seconds < 0 then return nil end
    return math.min(T.DUNGEON_ENTRY_MAX, difficulty + T.dungeonLevels(seconds, cfg) - 1)
end

-- The entry a dungeon should have from the mod's records ({ dungeon name = entry }): its own, or with the global setting the
-- highest of them all; nil when there is none. Never under what the game has: the caller takes the larger.
function T.dungeonWanted(records, name, global)
    local top = records[name]
    if global then
        for _, v in pairs(records) do
            if not top or v > top then top = v end
        end
    end
    return top
end

-- "17:01" for a number of whole seconds (the HUD's clock, minutes past 59 kept as minutes), for the log.
function T.clock(seconds) return string.format('%d:%02d', seconds // 60, seconds % 60) end

return T
