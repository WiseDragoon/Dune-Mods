-- Game Tweaks: the rules, kept apart from the game so they can be tested offline (tests/tweaks_test.lua).
local T = {}

-- The vehicle limit: the console variable Vehicle.MaxVehiclesPerPlayer (the game's own value: 10).
T.VEHICLES_MIN, T.VEHICLES_MAX = 10, 50 -- the setting's range: never under the game's own
T.VEHICLES_DEFAULT = 20

-- Learning schematics anywhere: on unless the user turns it off (mod.ini's SchematicsAnywhere).
T.SCHEMATICS_DEFAULT = true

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

-- The settings from mod.ini's values (text).
function T.settings(values)
    values = values or {}
    return {
        vehicles = whole(values.VehicleLimit, T.VEHICLES_DEFAULT, T.VEHICLES_MIN, T.VEHICLES_MAX),
        schematics = flag(values.SchematicsAnywhere, T.SCHEMATICS_DEFAULT),
    }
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

return T
