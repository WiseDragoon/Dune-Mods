-- Game Tweaks (single-player): small changes to the game's own rules, each a setting. So far: the vehicle limit, learning
-- schematics anywhere, dungeon difficulty unlocks by clear time, the Stilltent's water gather rate, and looting the enemies the
-- player kills (Scripts/autoloot.lua). Each is a pass of its own; one that is not ready, or throws, does not stop the others.
--
-- The vehicle limit (read in the exe, and the variables' values read live through the DevBridge, 2026-12-07; the write
-- seen live the same day: "vehicle limit set: 20 (warning at 18)" in UE4SS.log, logged only once the values read back, and
-- the game's own `Vehicle.MaxVehiclesPerPlayer = "20"` in DuneSandbox.log; 14 vehicles owned under it, the game's own "14/20 vehicles" message, seen by the user 2026-12-09. MODDING-NOTES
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
-- Learning schematics anywhere (read in the exe, 2026-12-07; tested in game and working, the user 2026-12-09. MODDING-NOTES "Schematics: where the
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
-- Dungeon unlocks by clear time (read in the exe and proven in game 2026-12-09, three tests and a seven-dungeon check; the mod
-- itself seen working in game the same day. GameTweaks/research/dungeon_unlock.md has the evidence):
-- - The game unlocks a dungeon's difficulties from a list in memory, DungeonCoordinatorComponent.m_BestCompletionStats
--   .Collection: one entry per dungeon ever cleared, { DungeonName (FName), Difficulty, DurationMs, PlayersNum }, filled
--   from the save. The unlock is the dungeon's entry Difficulty + 1 (a dungeon with no entry: its minimum + 2, 3 for most).
--   The dialog and the check that applies the choice both read that list, so a write to an entry's Difficulty moves both.
-- - A finished run is a DungeonScalingComponent (one per loaded dungeon) with m_State.bIsCompleted, the Difficulty that was
--   run and StartTime / CompletionTime, FDateTimes that only the engine's date getters can take apart. The game's timer is
--   the wall clock between them (a pause does not stop it); the HUD shows it in whole seconds, and the game's own record of
--   the run in the save is that span to the millisecond.
-- - So the mod keeps a record per dungeon (dungeon_unlocks.txt): the entry the rule earned, difficulty run + levels - 1, which
--   only ever goes up. Each time it sees a new value of a dungeon's entry it works the same out from the game's own best run
--   (Difficulty, DurationMs): the runs already in the save count, once. Every pass the list's entries are brought to
--   max(the game's own value, the record) (with the GlobalDungeonUnlocks setting: the highest record of any dungeon, for
--   every dungeon that has an entry), and back to the game's own value when a setting says so. The game's own value is the
--   entry as first seen, or as last changed by something that is not this mod (a better run, a load).
-- - Never written: the entry's DungeonName (an FName), the list's length. A dungeon that was never cleared has no entry and
--   cannot get one from here: it is raised once the game makes it.
--
-- Settings: mod.ini, the launcher's gear, or Mod Settings (the game's Settings page), which applies them at once.
-- Cost: every 2 s a few console variable reads and property reads, two FindAllOf of a few components, and a write only when
-- the game's value differs. No UObject is kept between passes but ones the engine never frees (the Kismet libraries, a
-- class default, an enum).
--
-- RULE (from the Elevator, and DevBridge probes that crashed the game): check valid(o) before using any object from a
-- property, a lookup or a function's return. UE4SS's GetFName, GetClass and GetOuter on a null object crash the game,
-- and pcall cannot catch that.
local TAG = '[GameTweaks] '
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local T = dofile(ROOT .. '/Scripts/tweaks.lua')
local Records = dofile(ROOT .. '/Scripts/dungeon_records.lua')

local LIBRARY = '/Script/Engine.Default__KismetSystemLibrary'
local MATH = '/Script/Engine.Default__KismetMathLibrary'
local RECORDS_FILE = ROOT .. '/dungeon_unlocks.txt'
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

-- ---- dungeon unlocks by clear time --------------------------------------------------------------------------------
local records         -- { dungeon = entry } the rule earned, read from RECORDS_FILE at the first pass
local dirty = false   -- records changed and not yet written to the file
local bases = {}      -- by list and dungeon: { own = the game's own Difficulty, ms = its DurationMs, wrote = what this mod last wrote }
local runsSeen = {}   -- finished runs already dealt with (and told), by key
local awaiting = {}   -- dungeons a finished run earned that the game's list has no entry for yet: true, then 'told'
local entryKnown = {} -- dungeons the game's list has had an entry for
local listTold = false
local dungeonNotes = {} -- by dungeon: what its writes tell (writeNotes)
local dungeonReport = reporter()

local function prop(o, name) return call(function() return o[name] end) end
local function int(v) return type(v) == 'number' and math.tointeger(v) or nil end
local function nameText(v) -- an FName's text
    local s = v ~= nil and call(function() return v:ToString() end)
    return type(s) == 'string' and s or nil
end

-- { year, month, day, hour, minute, second, millisecond } of an FDateTime struct through the engine's date getters (the
-- struct has no fields Lua can read), or nil. A time that was never set reads year 1: T.runSeconds refuses it.
local DATE_GETTERS = { 'GetYear', 'GetMonth', 'GetDay', 'GetHour', 'GetMinute', 'GetSecond', 'GetMillisecond' }
local function dateParts(dt)
    local k = find(MATH)
    if not k or (type(dt) ~= 'userdata' and type(dt) ~= 'table') then return nil end
    local p = {}
    for i, getter in ipairs(DATE_GETTERS) do
        local v = call(function() return k[getter](k, dt) end)
        if type(v) ~= 'number' then return nil end
        p[i] = v
    end
    return p
end

-- Calls visit(entry, list) for every entry of the player's list of best completions (the struct points into the game's own
-- array: use it inside the call only), `list` naming the list it is in. A coordinator that lingers from an earlier world has a
-- list of its own, which must not be mistaken for the current one's.
local function eachEntry(visit)
    for _, c in ipairs(FindAllOf('DungeonCoordinatorComponent') or {}) do
        if valid(c) then
            local col = prop(prop(c, 'm_BestCompletionStats'), 'Collection')
            local id = call(function() return c:GetFullName() end) or '?'
            if col ~= nil then call(function() col:ForEach(function(_, e) visit(e:get(), id) end) end) end
        end
    end
end

-- Notes that a dungeon has earned the entry `target` (its unlock is one more), when that is more than it had. True if so.
local function earn(name, target, how)
    if records[name] and records[name] >= target then return false end
    records[name] = target
    dirty = true
    log(string.format('dungeon unlock: %s earned up to difficulty %d (%s)', name, target + 1, how))
    return true
end

local function howText(what, difficulty, seconds)
    return string.format('%s at difficulty %d in %s: %d levels', what, difficulty, T.clock(seconds), T.dungeonLevels(seconds, cfg))
end

-- The finished runs of the dungeons that are loaded: what each one earned.
local function scanRuns()
    for _, comp in ipairs(FindAllOf('DungeonScalingComponent') or {}) do
        local state = valid(comp) and prop(comp, 'm_State')
        local asset = state and prop(comp, 'm_DungeonDataAsset')
        if state and valid(asset) and prop(state, 'bIsCompleted') == true then
            local name = call(function() return asset:GetFName():ToString() end)
            local difficulty = int(prop(state, 'Difficulty'))
            local start, finish = dateParts(prop(state, 'StartTime')), dateParts(prop(state, 'CompletionTime'))
            local seconds = T.runSeconds(start, finish)
            local target = type(name) == 'string' and seconds and T.dungeonTarget(difficulty, seconds, cfg)
            if target then
                local key = name .. '@' .. table.concat(start, ',')
                if not runsSeen[key] then
                    runsSeen[key] = true
                    if earn(name, target, howText('cleared', difficulty, seconds)) then
                        if not entryKnown[name] then awaiting[name] = awaiting[name] or true end
                    else
                        log(string.format('dungeon cleared: %s, difficulty %d in %s: nothing to add (already up to difficulty %d)',
                            name, difficulty, T.clock(seconds), (records[name] or 0) + 1))
                    end
                end
            elseif type(name) == 'string' and not runsSeen[name .. '!'] then
                runsSeen[name .. '!'] = true
                log(string.format('dungeon cleared: %s, but the run could not be timed (difficulty %s, start %s, end %s): no unlock',
                    name, tostring(difficulty), start and table.concat(start, ',') or 'unreadable', finish and table.concat(finish, ',') or 'unreadable'))
            end
        end
    end
end

-- The entries of the game's lists as plain values: { name, diff, ms, list }.
local function readList()
    local list = {}
    eachEntry(function(st, id)
        local name, diff = nameText(prop(st, 'DungeonName')), int(prop(st, 'Difficulty'))
        if name and diff then list[#list + 1] = { name = name, diff = diff, ms = int(prop(st, 'DurationMs')), list = id } end
    end)
    return list
end

-- What the game's own value of each entry is: the entry as first seen, or as last changed by something that is not this mod.
-- Each time that is a new value, a dungeon's best saved run earns what the rule gives it (a raise only: the record never
-- goes down), so the runs already in the save count, and so does one the live scan missed (the game closed right after the
-- kill). Keeps the bases by list .. '|' .. name.
local function trackList(list)
    if not listTold and #list > 0 then
        listTold = true
        local parts = {}
        for _, e in ipairs(list) do parts[#parts + 1] = string.format('%s %d', e.name, e.diff) end
        log('the game\'s list of best completions: ' .. table.concat(parts, ', '))
    end
    local present = {}
    for _, e in ipairs(list) do
        local key = e.list .. '|' .. e.name
        local b = bases[key]
        if b and e.diff ~= b.wrote and (e.diff ~= b.own or e.ms ~= b.ms) then
            -- not ours: a better run, or a load of another save
            log(string.format('the game changed the list entry of %s: difficulty %d (%s ms) -> %d (%s ms)', e.name, b.own,
                tostring(b.ms), e.diff, tostring(e.ms)))
            b = nil
        end
        if not b then
            b = { own = e.diff, ms = e.ms }
            bases[key] = b
        end
        present[e.name], entryKnown[e.name] = true, true
        if cfg.dungeons and not b.tried then
            b.tried = true
            local seconds = b.ms and b.ms >= 1000 and b.ms // 1000 -- a duration under a second is not a real clear
            local target = seconds and T.dungeonTarget(b.own, seconds, cfg)
            if target then earn(e.name, target, howText('best saved run', b.own, seconds)) end
        end
    end
    for name, state in pairs(awaiting) do
        if present[name] then
            awaiting[name] = nil
            log(string.format('the game made the list entry of %s', name))
        elseif state == true and #list > 0 then
            awaiting[name] = 'told'
            log(string.format('dungeon unlock: %s has no entry in the game\'s list yet (a first clear); it is raised once the game makes one', name))
        end
    end
end

-- Brings every entry to max(the game's own value, what the records and the settings want), and back to the game's own value
-- when they want nothing (a setting turned off). Returns the first problem, as text.
local function writeList()
    local problem
    eachEntry(function(st, id)
        local name, diff = nameText(prop(st, 'DungeonName')), int(prop(st, 'Difficulty'))
        local b = name and bases[id .. '|' .. name]
        if not b or not diff then return end
        local want = cfg.dungeons and T.dungeonWanted(records, name, cfg.globalDungeons) or nil
        local v = math.max(b.own, want or 0)
        if diff == v then return end
        local wrote = call(function() st.Difficulty = v return true end)
        local now = wrote and int(prop(st, 'Difficulty'))
        if now ~= v then
            problem = problem or string.format('dungeon unlocks: could not set the entry of %s to %d (the game kept %s); trying again',
                name, v, tostring(now))
            return
        end
        b.wrote = v
        dungeonNotes[name] = dungeonNotes[name] or writeNotes()
        local note, times = dungeonNotes[name](tostring(v))
        if note == 'set' then
            if v == b.own then
                log(string.format('dungeon unlock: %s is back to the game\'s own difficulty %d', name, v + 1))
            else
                log(string.format('dungeon unlock: %s now unlocks up to difficulty %d (the game\'s own: %d)', name, v + 1, b.own + 1))
            end
        elseif note == 'back' then
            log(string.format('the list entry of %s was set back (%d time%s): difficulty %d again', name, times,
                times == 1 and '' or 's', v + 1))
        end
    end)
    return problem
end

local function applyDungeons()
    records = records or Records.load(RECORDS_FILE)
    trackList(readList()) -- first: which dungeons the game's list already has, for the run scan below
    if cfg.dungeons then scanRuns() end
    local problem
    if dirty then
        local ok, why = Records.save(RECORDS_FILE, records)
        if ok then dirty = false else problem = 'could not save dungeon_unlocks.txt (' .. tostring(why) .. '); trying again' end
    end
    problem = writeList() or problem
    return dungeonReport(problem)
end

-- ---- the Stilltent's water gather rate ----------------------------------------------------------------------------
-- A tent gains water in steps: AMOUNT units (of 200: a unit is 0.005 of its bar) every SECONDS. Both are fields of the tent's
-- row in the game's placeable table, CDT_PlaceableData: m_WaterGenerationAmountPerUpdate (1) and m_WaterGenerationRateInSecs
-- (5.0 in Stilltent_Placeable, 3.75 in Stilltent_Placeable_Unique_01, the Double-sealed Stilltent). All read live 2026-12-12.
-- The mod multiplies the AMOUNT and leaves the interval alone, so the rate is exactly the setting times the game's own.
-- Seen live the same day:
--   - the Double-sealed row at amount 3: its bar rose 0.015 a second, 3 units a second;
--   - a tent has the row's numbers from the moment the game makes it, when it is placed and when the world loads: with the
--     setting changed while playing, a tent placed again had the new rate, a tent left standing kept the old one, and after
--     the world was loaded again both had the new rate. The table is not freed by that load (nothing set our rows back);
--   - the interval is no lever: the game updates water once a second, so it rounds an interval up to whole seconds with 1 as
--     the least (rows at 1.0 s and 0.75 s both gave one unit a second, and the 3.75 s of the Double-sealed row is 4 s in game).
-- Nothing else is needed: no hook, no call into a tent, no other mod. (Not the game's own cheat function
-- SetPlaceableWaterGenerationRate: it acts on whatever the player's camera points at, within 5000 units, so it only hit a tent
-- when the camera happened to; and not the game's tables of water per storm level, which change nothing about this rate.)
-- The field is written like WiseCore writes the fields of the rows it adds (row[field] = value, a row found by its plain-string
-- name), each pass: the pass reads it first, so a table the game frees and loads again (back to the game's own amount) is
-- written again, and an amount someone else put there is taken as the game's own.
local PLACEABLES = '/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData'
local tentTable                -- the table, kept while it is valid
local tentRows = {}            -- by row: { own = the game's own amount, wrote = what this mod last wrote (nil: nothing) }
local tentNotes = {}           -- by row: what its writes tell (writeNotes)
local tentReport = reporter()

-- The placeable table, found by listing the data tables: a lookup by path that misses is slow, and until the game has loaded
-- the table it would miss every pass. nil while it is not there.
local function placeableTable()
    if valid(tentTable) then return tentTable end
    for _, t in ipairs(FindAllOf('DataTable') or {}) do
        if valid(t) and (call(function() return t:GetFullName() end) or ''):match('^%S+ (.+)$') == PLACEABLES then
            tentTable = t
            return t
        end
    end
end

local function unitsText(n) return string.format('%g unit%s per update', n, n == 1 and '' or 's') end

-- Brings each tent row's amount to the game's own times the setting, and back to the game's own for 1. True when every row is
-- on target.
local function applyTentWater()
    -- the setting is 1 and nothing was ever written: the game's own rate, and the table is not even looked at
    if cfg.tentWater <= 1 and next(tentRows) == nil then return tentReport() end
    local tbl = placeableTable()
    if not tbl then return tentReport('stilltent water gather rate: the game\'s placeable table is not loaded yet; trying again') end
    local problem
    for _, name in ipairs(T.TENT_ROWS) do
        local row = call(function() return tbl:FindRow(name) end)
        local now = row and prop(row, T.TENT_FIELD)
        if type(now) ~= 'number' then
            problem = problem or string.format('stilltent water gather rate: no %s field in the %s row yet; trying again', T.TENT_FIELD, name)
        else
            local state = tentRows[name]
            if state and now ~= state.own and now ~= state.wrote then
                -- neither ours nor what it had: the game (or another mod) set a new amount
                log(string.format('stilltent water gather rate: the game changed %s: %s -> %s', name, unitsText(state.own), unitsText(now)))
                state = nil
            end
            if not state then
                state = { own = now }
                tentRows[name] = state
                if not T.tentAmount(now, 1) then
                    problem = problem or string.format('stilltent water gather rate: %s reads %s: left alone', name, unitsText(now))
                else
                    log(string.format('the game\'s own water gathering of %s: %s', name, unitsText(now)))
                end
            end
            local want = T.tentAmount(state.own, cfg.tentWater)
            if want and now ~= want then
                local wrote = call(function() row[T.TENT_FIELD] = want return true end)
                local after = wrote and prop(row, T.TENT_FIELD)
                if after ~= want then
                    problem = problem or string.format('stilltent water gather rate: could not set %s to %s (the game kept %s); trying again',
                        name, unitsText(want), type(after) == 'number' and unitsText(after) or 'nothing readable')
                else
                    state.wrote = want ~= state.own and want or nil
                    tentNotes[name] = tentNotes[name] or writeNotes()
                    local note, times = tentNotes[name](tostring(want))
                    if note == 'set' then
                        if state.wrote then
                            log(string.format('stilltent water gather rate: %s now gains %s (the game\'s own: %s, x%g); tents made from now on have it',
                                name, unitsText(want), unitsText(state.own), cfg.tentWater))
                        else
                            log(string.format('stilltent water gather rate: %s is back to the game\'s own %s', name, unitsText(want)))
                        end
                    elseif note == 'back' then
                        log(string.format('the water gathering of %s was set back (it read %s; %d time%s): %s again', name, unitsText(now),
                            times, times == 1 and '' or 's', unitsText(want)))
                    end
                end
            end
        end
    end
    return tentReport(problem)
end

local autoloot = dofile(ROOT .. '/Scripts/autoloot.lua').new({ log = log, call = call, valid = valid })

-- ---- the passes ---------------------------------------------------------------------------------------------------
-- Every pass runs, whatever the other did. True when all are on target, else false and the first reason.
local passes = {
    { name = 'vehicle limit', run = applyVehicles },
    { name = 'schematics', run = applySchematics },
    { name = 'dungeon unlocks', run = applyDungeons },
    { name = 'stilltent water', run = applyTentWater },
    { name = 'autoloot', run = function() return autoloot(cfg) end },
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
    local dungeons = 'off'
    if cfg.dungeons then
        dungeons = string.format('on (%d levels up to %d min, one less per %d min, at least %d; all dungeons %s)', cfg.fastLevels,
            cfg.fastMinutes, cfg.stepMinutes, cfg.minLevels, cfg.globalDungeons and 'on' or 'off')
    end
    return string.format('vehicle limit %d, learn schematics anywhere %s, dungeon unlocks %s, stilltent water gather rate x%g, autoloot enemies %s, autoloot corpses %s',
        cfg.vehicles, cfg.schematics and 'on' or 'off', dungeons, cfg.tentWater, cfg.lootEnemies and 'on' or 'off', cfg.lootCorpses and 'on' or 'off')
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
