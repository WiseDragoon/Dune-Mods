-- The portal network: who can go where, what the shield shows, and where the fuel comes from. No UE4SS calls
-- (tests/network_test.lua).
--
-- A portal is { id (a unique string: the console's place), name (what the player typed, or ''), map ('Survival_1'...),
-- powered (the base has the power and the console is on), built (the frame stands), fuel (Spice Residue the console's
-- storage holds), chosen (the id of the destination picked with next / previous, or nil), reachable (false when the
-- console's storage cannot be read now, for example it is not loaded: default true) }.
-- A portal of ANOTHER map (maps.lua: what that map last published) is a record with remote = true, its own map key, id 'Map:place', label (the
-- map's name in the game), place, gate, built and powered as last published, and no fuel: it can be picked as a destination, and the trip to it is the
-- game's own map travel (interworld.lua).
local N = {}

-- What each kind of traveller costs, in Spice Residue (the user's table, 2026-12-11; the Sandcrawler's 35 added the same day, the Regis Tank's 35 on 2026-12-23).
-- A Carrier Ornithopter's price is its own plus the price of everything it carries: a Cargo or Water Container (40: both are
-- the 'container' kind) or any other vehicle (that vehicle's own price), see N.trip.
N.COST = {
    player = 10, bike = 15, treadwheel = 15, buggy = 20, scout = 20, assault = 30, sandcrawler = 35, tank = 35, carrier = 50,
    container = 40,
}

-- The kind of a vehicle, from its class name and its parents' names (a vehicle's class chain, nearest first): the game's
-- variants (other factions, Mk 2 to 6) share the stem of the base Blueprint. Probe 3 (2026-12-11) listed the classes:
-- BP_Sandbike_CHOAM_C, BP_TreadWheel_C, BP_Buggy_CHOAM_C, BP_LightOrnithopter_Choam_C (Scout), BP_MediumOrnithopter_CHOAM_C
-- (Assault), BP_TransportOrnithopter_CHOAM_C (Carrier), BP_SandCrawler_CHOAM_C, BP_ContainerVehicle_C and
-- BP_WaterContainerVehicle_C. The Regis Tank (our RegisTank mod) is BP_Tank_CHOAM_C; its stem keeps the underscore because the Buggy's parent is
-- BP_TankBase_C. Nil for any other vehicle: the portal does not move it.
local STEMS = {
    { 'TransportOrnithopter', 'carrier' }, { 'MediumOrnithopter', 'assault' }, { 'LightOrnithopter', 'scout' },
    { 'ContainerVehicle', 'container' }, -- also matches BP_WaterContainerVehicle_C
    { 'SandCrawler', 'sandcrawler' }, { 'Sandbike', 'bike' }, { 'TreadWheel', 'treadwheel' }, { 'Buggy', 'buggy' },
    { 'BP_Tank_', 'tank' },
}
function N.kind(classNames)
    if type(classNames) == 'string' then classNames = { classNames } end
    for _, name in ipairs(classNames) do
        for _, stem in ipairs(STEMS) do
            if name:find(stem[1], 1, true) then return stem[2] end
        end
    end
    return nil
end

-- A price after the fuel setting (settings.lua, FuelMultiplier: 0.5 to 5 times the standard price): rounded to a whole number, half up (the
-- 1e-9 keeps 15 x 0.7 = 10.499999999999998 from rounding down), and never under 1. No multiplier, or 1: the price as it is.
function N.scaled(amount, multiplier)
    if not multiplier or multiplier == 1 then return amount end
    return math.max(1, math.floor(amount * multiplier + 0.5 + 1e-9))
end

-- What one traveller of this kind costs on its own, after the fuel setting. Nil when the kind has no price.
function N.cost(kind, multiplier)
    local c = N.COST[kind]
    return c and N.scaled(c, multiplier)
end

-- The price of one trip: the traveller's kind, and the kinds of what it carries (a Carrier's harnessed vehicles; the game
-- keeps them as m_HarnessParent on the carried vehicle, see research/PLAN.md), then the fuel setting once on the whole sum. Nil when a kind
-- has no price.
function N.trip(kind, loads, multiplier)
    local total = N.COST[kind]
    if not total then return nil end
    for _, load in ipairs(loads or {}) do
        local c = N.COST[load]
        if not c then return nil end
        total = total + c
    end
    return N.scaled(total, multiplier)
end

-- The name a portal shows: its own, or its place (the rename field takes only letters, digits, . - ' and spaces: no
-- commas, so the coordinates are shown as "x y z in metres" rather than written as a name).
function N.title(p)
    if p.remote then return (p.label or p.map) .. ': ' .. ((p.name and p.name ~= '') and p.name or p.place or p.id) end
    if p.name and p.name ~= '' then return p.name end
    return p.id
end

-- The id of a console standing at (x, y, z) cm: its place in whole metres, "12 -34 5".
function N.idAt(x, y, z)
    return string.format('%d %d %d', math.floor(x / 100 + 0.5), math.floor(y / 100 + 0.5), math.floor(z / 100 + 0.5))
end

-- The other portals one can go to from `from`: those on its map, then those of the other maps (remote), each group by title (then id). `standing` leaves out
-- the ones whose frame does not stand.
local function others(portals, from, standing)
    local list = {}
    for _, p in ipairs(portals) do
        if p ~= from and (p.map == from.map or p.remote) and (p.built or not standing) then list[#list + 1] = p end
    end
    table.sort(list, function(a, b)
        if (a.remote == true) ~= (b.remote == true) then return b.remote == true end -- this map's portals first: a pick-less console keeps a destination on its own map
        local ta, tb = N.title(a):lower(), N.title(b):lower()
        if ta ~= tb then return ta < tb end
        return a.id < b.id
    end)
    return list
end

-- The portals one can pick to go to from `from`: the others whose frame stands, on its map or another (E and F step through these).
function N.destinations(portals, from) return others(portals, from, true) end

-- The destination a portal goes to, and how it stands: `to, state`. It never moves to another portal by itself (the user, 2026-12-11:
-- a portal whose destination is blocked turns red, it does not go somewhere else without a word).
--   picked: the portal with that id on the map, whatever its state;
--   nothing picked: the first other portal on the map by title, whatever its state;
--   state 'ok' when its frame stands, 'down' when it does not (an arc gone, something in the opening, no frame yet);
--   nil and 'gone' when the picked portal is not there (dismantled or not loaded), nil and 'none' when there is no other portal.
function N.destination(portals, from)
    if from.chosen then
        for _, p in ipairs(portals) do
            if p ~= from and p.id == from.chosen and (p.map == from.map or p.remote) then return p, p.built and 'ok' or 'down' end
        end
        return nil, 'gone'
    end
    local to = others(portals, from, false)[1]
    if not to then return nil, 'none' end
    return to, to.built and 'ok' or 'down'
end

-- The portal after (step = 1) or before (step = -1) the one the console goes to now, among the portals that stand, wrapping round.
-- When it goes to none of them (it goes to one that is down or gone) the step starts at the end of the list it moves toward.
-- Returns its id, or nil when no portal stands to go to.
function N.pick(portals, from, step)
    local list = N.destinations(portals, from)
    if #list == 0 then return nil end
    local to = N.destination(portals, from)
    for i, p in ipairs(list) do
        if p == to then return list[(i - 1 + step) % #list + 1].id end
    end
    return list[step > 0 and 1 or #list].id
end

-- destinations.txt: one "console id | destination id" line per console that has picked one (ids are places in metres, "12 -34 5").
function N.parse(text)
    local chosen = {}
    for line in (text or ''):gmatch('[^\r\n]+') do
        local from, to = line:match('^%s*(.-)%s*|%s*(.-)%s*$')
        if from and to and from ~= '' and to ~= '' and from:sub(1, 1) ~= '#' then chosen[from] = to end
    end
    return chosen
end

function N.serialize(chosen)
    local keys = {}
    for k, v in pairs(chosen) do if v and v ~= '' then keys[#keys + 1] = k end end
    table.sort(keys)
    local lines = { '# Portal Console destinations: console place | destination place (metres). Written by the mod.' }
    for _, k in ipairs(keys) do lines[#lines + 1] = k .. ' | ' .. chosen[k] end
    return table.concat(lines, '\n') .. '\n'
end

-- A console moved from the place `old` to the place `new` (the game keeps its actor): its own pick goes with it, and so does every
-- pick of another console that pointed at it. Returns true when `chosen` changed.
function N.follow(chosen, old, new)
    if old == new then return false end
    local changed = false
    if chosen[old] ~= nil then chosen[new], chosen[old] = chosen[old], nil changed = true end
    for k, v in pairs(chosen) do
        if v == old then chosen[k] = new changed = true end
    end
    return changed
end

-- The fuel the network offers a trip from `from`: every reachable console's storage on its map counts (the user,
-- 2026-12-11: fuel on any console fuels the entire network). A console on another map, or one that is not loaded, holds
-- fuel the game cannot take from here, so it is not counted.
function N.fuel(portals, from)
    local total = 0
    for _, p in ipairs(portals) do
        if p.map == from.map and p.reachable ~= false then total = total + (p.fuel or 0) end
    end
    return total
end

-- The shield and why: `colour, reason`. 'off' (no frame, no power here, console off); 'red' (the reason: 'none' no other portal,
-- 'gone' the picked one is not there, 'down' the one it goes to is shut, 'nopower' it has no power, 'fuel' the network holds less than
-- `cost`); 'green'. `cost` is the cheapest trip (a player on foot), so the colour tells whether the portal works at all.
function N.status(portals, from, cost)
    if not from.built or not from.powered then return 'off' end
    local to, state = N.destination(portals, from)
    if not to then return 'red', state end
    if state ~= 'ok' then return 'red', 'down' end
    if not to.powered then return 'red', 'nopower' end
    if N.fuel(portals, from) < cost then return 'red', 'fuel' end
    return 'green'
end

function N.shield(portals, from, cost) return (N.status(portals, from, cost)) end

-- A sentence for someone who walks into a red shield: why it does not work. `from.reason` is N.status's reason; `from.fuelWhy` says why the
-- fuel could not be read. Nil when the shield is not red.
function N.refusal(portals, from, cost)
    local colour, reason = N.status(portals, from, cost)
    if colour ~= 'red' then return nil end
    local to = N.destination(portals, from)
    local name = N.title(from)
    if reason == 'fuel' then
        if from.fuelWhy then return string.format('%s: the fuel cannot be read (%s)', name, from.fuelWhy) end
        return string.format('%s: not enough Spice Residue (%d needed, %d in the network)', name, cost, N.fuel(portals, from))
    elseif reason == 'down' then
        return string.format('%s: %s is not working', name, N.title(to))
    elseif reason == 'nopower' then
        return string.format('%s: %s has no power', name, N.title(to))
    elseif reason == 'gone' then
        return string.format('%s: the portal it goes to (%s) is not found', name, tostring(from.chosen))
    end
    return string.format('%s: there is no other portal to go to', name)
end

-- Takes `cost` from the network's consoles: the departure console first, then the others by title (then id), as E and F order them. Returns a list of
-- { portal, amount } to remove from each storage, or nil when the network does not hold enough.
function N.charge(portals, from, cost)
    if N.fuel(portals, from) < cost then return nil end
    local order = { from }
    local rest = {}
    for _, p in ipairs(portals) do
        if p ~= from and p.map == from.map and p.reachable ~= false then rest[#rest + 1] = p end
    end
    table.sort(rest, function(a, b)
        local ta, tb = N.title(a):lower(), N.title(b):lower()
        if ta ~= tb then return ta < tb end
        return a.id < b.id
    end)
    for _, p in ipairs(rest) do order[#order + 1] = p end
    local take, left = {}, cost
    for _, p in ipairs(order) do
        local n = math.min(p.fuel or 0, left)
        if n > 0 then take[#take + 1] = { portal = p, amount = n } left = left - n end
        if left == 0 then break end
    end
    return take
end

return N
