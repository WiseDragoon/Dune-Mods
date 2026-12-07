-- Game Tweaks (single-player): small changes to the game's own rules, each a setting. So far: the vehicle limit, and
-- learning schematics anywhere. Each is a pass of its own below; one that is not ready, or throws, does not stop the other.
--
-- The vehicle limit (read in the exe, and the variables' values read live through the DevBridge, 2026-12-07; the write
-- seen live the same day: "vehicle limit set: 20 (warning at 18)" in UE4SS.log, logged only once the values read back, and
-- the game's own `Vehicle.MaxVehiclesPerPlayer = "20"` in DuneSandbox.log; an 11th vehicle not yet seen. MODDING-NOTES
-- "Vehicles: the limit per player"; addresses in GameTweaks/research/vehicle_limit.md):
-- - The game stops you at 10 vehicles ("Vehicle limit reached 10/10"). The 10 is the console variable
--   Vehicle.MaxVehiclesPerPlayer (its help text: "Limits players to spawn or claim vehicles up to the number set in this
--   variable. If 0: no limit."), a plain int the game registers by reference, starting at 10.
-- - The game reads it with GetInt() through the variable's own object, on every check: the server's check that refuses
--   a vehicle (result 0x12) once the player has that many, the same check where an interaction gives its reason, the
--   "max" of the message, the vehicle count notice and a list cut to it. Nothing in the exe writes it, and nothing
--   deletes or moves a vehicle over it. So a write is seen by the next check, without a restart.
-- - Vehicle.MaxVehiclesWarning (8) is where the count notice turns from info to warning (at the limit it is an error).
--   Left at 8 under a limit of 50, every vehicle from the 8th on would show as a warning, so the mod keeps the game's
--   own distance (2) below the limit.
-- - A console variable lives in memory. The mod writes it with the console command (ExecuteConsoleCommand through a
--   player controller, as DragBuild and WiseCore do for other variables) and reads it back with
--   GetConsoleVariableIntValue. Remove the mod and the game starts with its 10 again, every vehicle where it was.
--
-- Learning schematics anywhere (read in the exe, 2026-12-07; not yet seen in game. MODDING-NOTES "Schematics: where the
-- game lets you learn them"; addresses in GameTweaks/research/schematic_location.md):
-- - The game refuses to consume a schematic outside a watersealed shelter (its message has the text key
--   UI/INVENTORY_CANT_CONSUME_SCHEMATIC_IN_LOCATION): a condition of the item's action fails unless one decision says
--   yes, and its last word is the console variable AllowConsumeUniqueSchematicsInInvalidLocation (help text: "Allow and
--   prohibit consuming unique schematics in an invalid location."), a flag the game registers by reference, starting at
--   0, read through the variable's own object on every check and by nothing else. So a write is seen by the next check.
-- - The rule matters when dying costs you items. The world's settings say that: Default__UserServerCustomSettings (its
--   class default holds the loaded world's settings, as DragBuild reads BuildingCostMultiplier there) has
--   DropEquipmentOnDeath ("Dropped on death") and SandwormConsequences ("Lost on sandworm death"), each an
--   EServerCustomEquipmentLossRule: All, Backpack, Default, None. The mod turns the variable on while both are None, and
--   leaves the game's own value otherwise, also when it can't read them. None is found by its name in the enum's list,
--   not by its number.
--
-- Settings: mod.ini, the launcher's gear, or Mod Settings (the game's Settings page), which applies them at once.
-- Cost: every 2 s a few console variable reads and property reads, and a write only when the game's value differs. No
-- UObject is kept between passes but ones the engine never frees (the Kismet library, a class default, an enum).
--
-- RULE (from the Elevator, and DevBridge probes that crashed the game): check valid(o) before using any object from a
-- property, a lookup or a function's return. UE4SS's GetFName, GetClass and GetOuter on a null object crash the game,
-- and pcall cannot catch that.
local TAG = '[GameTweaks] '
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local T = dofile(ROOT .. '/Scripts/tweaks.lua')

local LIBRARY = '/Script/Engine.Default__KismetSystemLibrary'
local LIMIT, WARNING = 'Vehicle.MaxVehiclesPerPlayer', 'Vehicle.MaxVehiclesWarning'
local SCHEMATICS = 'AllowConsumeUniqueSchematicsInInvalidLocation'
local WORLD = '/Script/DuneSandbox.Default__UserServerCustomSettings'
local LOSS_RULES = '/Script/DuneSandbox.EServerCustomEquipmentLossRule'
local DEATH_RULES = { -- the world's property, and the name the game's settings menu gives it
    { property = 'DropEquipmentOnDeath', label = 'Dropped on death' },
    { property = 'SandwormConsequences', label = 'Lost on sandworm death' },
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
        elseif section == 'GameTweaks' and line ~= '' and not line:match('^[;#]') then
            local k, v = line:match('^(.-)%s*=%s*(.-)$')
            if k then values[k] = v end
        end
    end
    f:close()
    return values
end

local cfg
local function loadSettings() cfg = T.settings(readIni(ROOT .. '/mod.ini')) end

-- ---- the game's objects and console variables ---------------------------------------------------------------------
-- An object that is there for the whole game (the Kismet library, a class default, an enum), found once and kept; a
-- lookup that misses is retried every pass.
local kept = {}
local function find(path)
    local o = kept[path]
    if valid(o) then return o end
    o = call(function() return StaticFindObject(path) end)
    if valid(o) then
        kept[path] = o
        return o
    end
end

-- A variable's integer value: 0 when the game has no such variable (a flag that is off reads 0 too), nil when the
-- library is not there yet.
local function readVar(name)
    local k = find(LIBRARY)
    if not k then return nil end
    local v = call(function() return k:GetConsoleVariableIntValue(name) end)
    return tonumber(v)
end

-- Sets a variable the way the console does, through a player controller (the main menu has one), and reads it back.
-- True when it took, else false and why.
local function writeVar(name, value)
    local k = find(LIBRARY)
    local pc = k and call(function() return FindFirstOf('PlayerController') end)
    if not valid(pc) then return false, 'no player controller yet' end
    call(function() k:ExecuteConsoleCommand(pc, name .. ' ' .. value, pc) end)
    local now = readVar(name)
    if now ~= value then return false, 'the game kept ' .. tostring(now) end
    return true
end

-- A problem reporter: logs a problem once, until it changes or clears. report(text) returns false, text; report() (all
-- good) returns true.
local function reporter()
    local last
    return function(text)
        if text and text ~= last then log(text) end
        last = text
        return text == nil, text
    end
end

-- What a pass tells about its writes. It names what it just wrote (the same text for the same values): a new one is
-- 'set'; the same again means something (the game, or another mod) put the game's value back, which is told at the first
-- time and every 30th after (a game that keeps doing it would fill the log), with the count.
local function writeNotes()
    local last, again = nil, 0
    return function(what)
        if what ~= last then
            last = what
            return 'set'
        end
        again = again + 1
        if again == 1 or again % 30 == 0 then return 'back', again end
    end
end

-- ---- the vehicle limit --------------------------------------------------------------------------------------------
local own             -- the game's own values { limit, warning }: what the variables read before this mod first wrote them
local vehicleNotes = writeNotes()
local vehicleReport = reporter()

local function warningText(w) return w and string.format('warning at %d', w) or 'warning left alone' end

-- Writes the setting into the game when the game's value differs. True when the game's limit is the target.
local function applyVehicles()
    local limit, warning = readVar(LIMIT), readVar(WARNING)
    if limit == nil or warning == nil then return vehicleReport('vehicle limit: the console is not ready yet; trying again') end
    if own == nil then
        -- 0 is also what the game answers for a variable it does not have (renamed in a patch): either way, no limit to raise
        if limit <= 0 then return vehicleReport(string.format('%s reads %d (no such variable, or no limit): left alone', LIMIT, limit)) end
        own = { limit = limit, warning = warning }
        log(string.format('the game\'s own vehicle limit: %d (warning at %d)', limit, warning))
    end
    local wantLimit, wantWarning = T.vehicleTargets(cfg.vehicles, own)
    if limit == wantLimit and (wantWarning == nil or warning == wantWarning) then return vehicleReport() end
    if limit ~= wantLimit then
        local ok, why = writeVar(LIMIT, wantLimit)
        if not ok then return vehicleReport('could not set the vehicle limit (' .. why .. '); trying again') end
    end
    if wantWarning and warning ~= wantWarning then
        local ok, why = writeVar(WARNING, wantWarning)
        if not ok then return vehicleReport('could not set the vehicle warning (' .. why .. '); trying again') end
    end
    local note, times = vehicleNotes(wantLimit .. '/' .. tostring(wantWarning))
    if note == 'set' then
        log(string.format('vehicle limit set: %d (%s)', wantLimit, warningText(wantWarning)))
    elseif note == 'back' then
        log(string.format('the vehicle limit was set back (it read %d, warning at %d; %d time%s): %d again', limit,
            warning, times, times == 1 and '' or 's', wantLimit))
    end
    return vehicleReport()
end

-- ---- learning schematics anywhere ---------------------------------------------------------------------------------
local schematicOwn      -- the game's own value of the variable (0 unless something set it before this mod): what it goes back to
local schematicStatus   -- what was last logged about the rule
local schematicNotes = writeNotes()
local schematicReport = reporter()

-- The names the game's list gives the values of the world's two death rules ("EServerCustomEquipmentLossRule::None"),
-- as { drop, sandworm }; nil and why when they can't be read.
local function deathRules()
    local world, list = find(WORLD), find(LOSS_RULES)
    if not world then return nil, 'the world\'s settings are not loaded yet' end
    if not list then return nil, 'the game\'s list of death rules was not found' end
    local names = {}
    for i, rule in ipairs(DEATH_RULES) do
        local value = call(function() return world[rule.property] end)
        local id = type(value) == 'number' and math.tointeger(value) -- GetNameByValue takes an integer
        if not id then return nil, rule.label .. ' could not be read' end
        local name = call(function() return list:GetNameByValue(id):ToString() end)
        if type(name) ~= 'string' then return nil, rule.label .. ' has no name for ' .. id end
        names[i] = name
    end
    return { drop = names[1], sandworm = names[2] }
end

-- "EServerCustomEquipmentLossRule::Backpack" as the menu words it, for the log: "Dropped on death: Backpack, ...". A name
-- without the enum's prefix is what the engine answers for a value its list does not have: unknown.
local function rulesText(rules)
    local function short(name) return name:match('::([^:]+)$') or 'unknown' end
    return string.format('%s: %s, %s: %s', DEATH_RULES[1].label, short(rules.drop), DEATH_RULES[2].label, short(rules.sandworm))
end

-- Brings the game's variable to the target: on while the setting is on and the world loses nothing on a death, else the
-- game's own value. True when it is there. A rule that can't be read counts as "something is lost": the game's own value.
local function applySchematics()
    local now = readVar(SCHEMATICS)
    if now == nil then return schematicReport('learn schematics anywhere: the console is not ready yet; trying again') end
    if schematicOwn == nil then
        schematicOwn = now
        log(string.format('the game\'s own %s: %d', SCHEMATICS, now))
    end
    local noLoss, status, unknown
    if cfg.schematics then
        local rules, why = deathRules()
        if rules then
            noLoss = T.noItemLoss(rules.drop, rules.sandworm)
            status = noLoss and string.format('learnable anywhere (%s)', rulesText(rules))
                or string.format('the game\'s location rule stays (%s)', rulesText(rules))
        else
            unknown = 'learn schematics anywhere: the world\'s death rules are not known (' .. why .. '); the game\'s rule stays'
        end
    else
        status = 'the game\'s location rule stays (the setting is off)'
    end
    local want = T.schematicTarget(cfg.schematics, noLoss, schematicOwn)
    if now ~= want then
        local ok, why = writeVar(SCHEMATICS, want)
        if not ok then
            return schematicReport(string.format('learn schematics anywhere: could not set %s to %d (%s); trying again', SCHEMATICS, want, why))
        end
        local note, times = schematicNotes(tostring(want))
        if note == 'back' then
            log(string.format('the game put %s back (it read %d; %d time%s): %d again', SCHEMATICS, now, times,
                times == 1 and '' or 's', want))
        end
    end
    if unknown then return schematicReport(unknown) end
    if status ~= schematicStatus then
        schematicStatus = status
        log('schematics: ' .. status)
    end
    return schematicReport()
end

-- ---- the passes ---------------------------------------------------------------------------------------------------
-- Every pass runs, whatever the other did. True when all are on target, else false and the first reason.
local passes = {
    { name = 'vehicle limit', run = applyVehicles },
    { name = 'schematics', run = applySchematics },
}
local failures = {} -- by pass: the last error and how many there were
local function applyAll()
    local allOk, firstWhy = true, nil
    for _, pass in ipairs(passes) do
        local ran, ok, why = pcall(pass.run)
        if not ran then
            local f = failures[pass.name] or { count = 0 }
            failures[pass.name] = f
            f.count = f.count + 1
            if ok ~= f.last or f.count % 100 == 1 then log(string.format('error in %s (%d): %s', pass.name, f.count, tostring(ok))) end
            f.last = ok
            ok, why = false, 'error in ' .. pass.name
        end
        if ok ~= true then
            allOk = false
            firstWhy = firstWhy or why
        end
    end
    return allOk, firstWhy
end

-- The mod's version, from mod.json.
local function version()
    local f = io.open(ROOT .. '/mod.json', 'r')
    local text = f and f:read('a') or ''
    if f then f:close() end
    return text:match('"version"%s*:%s*"([^"]*)"') or '?'
end

-- ---- start --------------------------------------------------------------------------------------------------------
-- A launcher's update keeps the user's mod.ini, so a later version's new settings would show in no menu. The package
-- ships its own as mod.ini.default; mod.ini is rebuilt from it with the user's values, before reading.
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
    return string.format('vehicle limit %d, learn schematics anywhere %s', cfg.vehicles, cfg.schematics and 'on' or 'off')
end
-- mod.ini changed (Mod Settings wrote it): read it again and apply it.
local function applySettings()
    loadSettings()
    log('settings read: ' .. settingsText())
    return applyAll()
end
-- Mod Settings (NckDotCom's menu), when installed.
pcall(function() dofile(ROOT .. '/Scripts/mod_settings_link.lua').start({ id = 'GameTweaks', root = ROOT, log = log,
    onApply = applySettings }) end)

LoopInGameThreadWithDelay(EVERY_MS, function() applyAll() end)

applyAll()
log(string.format('ready (%s): %s', version(), settingsText()))
