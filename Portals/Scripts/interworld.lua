-- A trip to a portal of ANOTHER map: the game's own map travel, started from a portal, and the arrival at the destination portal.
--
-- How (measured live 2026-12-12, Portals/research/PLAN.md "Map travel", probes 24-33): the game takes a player (and the flying vehicle he drives, which comes
-- out beside him) from one map to another when DuneTravelApi:RequestTravelByDestination(PlayerController, arrival point name, no callbacks, "TravelDestinationVolume",
-- dialog 0, dimension 0, no return info) is called: the game answers with its own "Travel Confirmation" dialog, and on Confirm the world is swapped (the same
-- game process, the mods keep their Lua state) and the player stands at the named arrival point of the other map (the map edge). The call is made through
-- WiseCore's native helper (NativeCall) with a parameter block of the function's exact size; a Lua call of it, with a table for an out struct, killed the game.
--   1. A trip through a portal whose destination is on another map (teleport.lua) comes here: the arrival point nearest to the destination portal (maps.lua),
--      the request. Nothing is refused here: what the game does with a ground vehicle or a Carrier's load is not known, so it is asked and the log says what came
--      (the user, 2026-12-12: "why are you adding this limitation without even trying?"). The trip is a `hop`, kept here (it survives the swap).
--   2. The player's answer to the dialog is hooked (DunePlayerControllerBase:ServerOnRequestTravelDialogClosed): Cancel forgets the hop and costs nothing; Confirm
--      takes the fuel from the consoles of THIS map (once the world has changed they are gone).
--   3. In the other map, once the destination portal is loaded and the player (and his vehicle) have settled at the arrival point, they are moved to the
--      front of the destination portal, as a walk through a portal would (gate.lua arrive). A pilot is then put back in his vehicle (seat.lua: the game's own
--      EnterVehicleInteraction; it seated the player after real map trips in a Scout and a Sandbike); if the game refuses, he stands beside it and the log says why.
--      The terrain round the portal is seldom loaded by then: both are held where they were put until it is (hold.lua), and only then is the pilot seated.
--   4. A Carrier's load is put back under it, but the game lets go of it on a map change: once the pilot sits in the Carrier again, the harness key is pressed for him
--      (vehicle.harnessKey: down, a second, up; the game grabs at the release, probes 44-52) and the load is looked at 2 s later (grabStep).
--
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes UE4SS; pcall cannot catch it).
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local native = dofile(NativeSharedFolder() .. '/native.lua') -- WiseCore's (main.lua has found its folder before this loads)
local maps = dofile(ROOT .. '/Scripts/maps.lua')
local G = dofile(ROOT .. '/Scripts/gate.lua')
local T = dofile(ROOT .. '/Scripts/travel.lua')
local N = dofile(ROOT .. '/Scripts/network.lua')
local vehicle = dofile(ROOT .. '/Scripts/vehicle.lua')
local seat = dofile(ROOT .. '/Scripts/seat.lua')

local I = {}
I.native = native -- the helper's functions (tests replace them)
I.seat = seat     -- the pilot's seat (tests replace its enter)

I.API = '/Script/DuneSandbox.Default__DuneTravelApi'
I.FUNCTION = '/Script/DuneSandbox.DuneTravelApi:RequestTravelByDestination'
I.ANSWER = '/Script/DuneSandbox.DunePlayerControllerBase:ServerOnRequestTravelDialogClosed'
I.DIALOG = '/Script/DuneSandbox.DunePlayerControllerBase:ClientRequestTravelDialog'
I.REASON = 'TravelDestinationVolume' -- what the game's own edge volumes say
I.WINDOW = 600      -- s: an answer to the dialog counts this long after the request
I.RETRY = 8         -- s: a request nobody answered is asked again (a crossing after this long): the dialog was closed some other way, and nobody can cross with it open
I.NO_DIALOG = 10    -- s: the game shows its dialog within this long, or the request is forgotten
I.GIVE_UP = 300     -- s: a confirmed trip whose map never comes is forgotten after this
I.SETTLE = 3        -- s: the player is moved this long after the new map is seen (his vehicle is put beside him a moment after he lands)
I.ARRIVE_TIMEOUT = 60 -- s: the destination portal must be loaded this soon after the new map is seen
I.GROUND = 2        -- s: the destination portal is seen this long before anybody is moved to it (so the floor round it is there too)
I.CHARACTER = '/Script/Engine.Character'
I.WALKER = 50       -- cm: the half-size of a player on foot, for the ground under him
I.VEHICLE_WAIT = 25 -- s: the vehicle must be beside the player this soon after the new map is seen (else only the player is moved)
I.VEHICLE_NEAR = 12000 -- cm: the vehicle that came with the player stands at most this far from him
I.TRIES = 10        -- moves of the arrival that may be refused before it is given up
I.EXTRA = { 0, 60, 120, 200 } -- cm further out along the front when the exact spot is refused
I.SEAT_AFTER = 1    -- s: the pilot is seated this long after his vehicle was put in front of the portal (it has settled)
I.SEAT_TRIES = 3    -- the seat is asked for (until the game says yes) and waited for this many seconds before the pilot is left standing beside his vehicle
I.GRAB_AFTER = 1    -- s: a Carrier's load is grabbed this long after the pilot sits in it again (the load was put back a moment before)
I.GRAB_WAIT = 20    -- s: the pilot must sit in the Carrier this soon after its load was put back, or the grab is left to him
I.GRAB_HOLD = 1     -- s: the harness key is held down this long (the game grabs when it comes up: probes 50 and 52)
I.GRAB_LOOK = 2     -- s: after the key came up the load is looked at
I.GRAB_TRIES = 3    -- presses of the harness key before the grab is left to the pilot
I.GRAB_REEL = 8     -- s: a load the Carrier's cable names but the harness flags do not show yet is waited for this long (a second press would let it go)
I.LOAD_DROP = 300   -- cm: a load the game let go of is put at least this far under its Carrier (a free Scout 300 cm under a hovering Carrier was grabbed, probe 49; a load
                    -- that hung snug has its pivot 0 cm from the Carrier's, and two free bodies cannot share a place)
I.LOAD_CLEAR = 100  -- cm: the Carrier comes out high enough that its deepest load is this far above the floor

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

I.log = function(text) print('[Portals] ' .. text .. '\n') end
I.say = function() return false end
I.now = os.time

local hop -- the trip in progress: see I.depart
local dialogOpened = false -- the game's dialog opened since the last request began: it opens INSIDE the request call (probe 33's trail), before the trip below is recorded

function I.pending() return hop end

-- ---- where one comes out (pure) -----------------------------------------------------------------------------------------
-- Where the traveller comes out of the destination portal `to` (a live record with its gate), as a walk through a portal does (gate.lua arrive) and, for a
-- vehicle, where its pilot stands. `hop` has the crossing (hop.cross, hop.fromGate); `radius` is the vehicle's own half-size, or nil for a player on foot.
-- Returns { x, y, z, yaw (the way it faces: away from the portal) } and, for a vehicle, { x, y, z, yaw } of the pilot (beyond its nose, facing it).
function I.arrival(hop, to, radius)
    local g = to.gate
    if not radius then
        local a = G.arrive(hop.fromGate, g, hop.cross, T.OUT)
        return { x = a.x, y = a.y, z = a.z, yaw = g.yaw }
    end
    local out = T.out(radius)
    local a = G.arrive(hop.fromGate, g, hop.cross, out)
    local p = G.arrive(hop.fromGate, g, { across = 0, up = 100, dir = 1 }, out + radius + 200)
    return { x = a.x, y = a.y, z = a.z, yaw = g.yaw }, { x = p.x, y = p.y, z = p.z, yaw = g.yaw + 180 }
end

-- ---- the request ---------------------------------------------------------------------------------------------------
local reasonMemory -- the reason text's characters, in memory from the game's own allocator (an FString points to its characters); kept, not freed

local function reasonBlock()
    if not reasonMemory then
        local units = {}
        for i = 1, #I.REASON do units[#units + 1] = string.char(I.REASON:byte(i), 0) end
        units[#units + 1] = string.char(0, 0)
        local chars = table.concat(units)
        local memory = NativeRealloc(0, #chars)
        if type(memory) ~= 'number' or memory < 0x10000 then return nil end
        if not NativeWrite(memory, native.hex(chars)) then return nil end
        reasonMemory = memory
    end
    return native.pack(reasonMemory, 8) .. native.pack(#I.REASON + 1, 4) .. native.pack(#I.REASON + 1, 4)
end

-- The layout of RequestTravelByDestination that was measured (probe 31): its parameters by name, offset and size.
local EXPECT = { PlayerController = { 0, 8 }, TravelDestinationName = { 8, 8 }, TravelQueueUpdatedCallback = { 16, 16 }, TravelRequestResultCallback = { 32, 16 },
    Reason = { 48, 16 }, TravelDialogType = { 64, 1 }, TargetDimension = { 68, 4 }, bRecordReturnInfo = { 72, 1 } }

-- Asks the game to travel to the arrival point `name`. True, or false and a sentence. The game answers with its own dialog; nothing moves until the player
-- confirms it.
function I.request(name)
    if not native.available() then return false, 'the native helper of WiseCore is missing' end
    local pc = call(function() return FindFirstOf('PlayerController') end)
    local api = call(function() return StaticFindObject(I.API) end)
    local fn = call(function() return StaticFindObject(I.FUNCTION) end)
    if not (valid(pc) and valid(api) and valid(fn)) then return false, 'the game\'s travel function is not there' end
    local params = native.params(fn)
    if not params or native.size(fn, 'params') ~= 73 then return false, 'the game\'s travel function has another layout (a game update?)' end
    for key, e in pairs(EXPECT) do
        local p = params[key]
        if not p or p.offset ~= e[1] or p.size ~= e[2] or not p.input then return false, 'the game\'s travel function has another layout: ' .. key end
    end
    local fname = call(function() return FName(name) end)
    local index = fname ~= nil and call(function() return fname:GetComparisonIndex() end)
    if type(index) ~= 'number' or NativeName(index, 0) ~= name then return false, 'the arrival point name ' .. name .. ' does not round-trip' end
    local reason = reasonBlock()
    if not reason then return false, 'no memory for the reason text' end
    local raw, why = native.call(api, fn, {
        PlayerController = native.ptr(pc),
        TravelDestinationName = native.pack(index, 4) .. native.pack(0, 4),
        TravelQueueUpdatedCallback = string.rep('\0', 16), -- unbound: the game calls nothing back
        TravelRequestResultCallback = string.rep('\0', 16),
        Reason = reason,
        TravelDialogType = '\0',
        TargetDimension = native.pack(0, 4),
        bRecordReturnInfo = '\0',
    })
    if not raw then return false, tostring(why) end
    return true
end

-- ---- leaving ---------------------------------------------------------------------------------------------------------
-- A trip through a portal to another map. `c`: trip (travel.lua: from, to, cross), info (teleport.lua classify), loads (a Carrier's), body (vehicle.lua
-- body, nil on foot), cost, take (network.lua charge: { portal, amount }). Starts the game's travel and keeps the trip. True, or false and a sentence.
function I.depart(c)
    local to = c.trip.to
    local now = I.now()
    if hop and hop.confirmed and now - hop.confirmedAt < I.GIVE_UP then return false, 'a trip to another map is already on its way' end
    if hop and not hop.confirmed then
        if now - hop.askedAt < I.RETRY then return false, 'the game is waiting for your answer to the travel dialog' end
        I.log(string.format('%s -> %s: the earlier request got no answer (the dialog was closed some other way?): asking again', hop.fromTitle, hop.toTitle))
        hop = nil
    end
    local point = maps.nearest(to.arrivals, to.gate.x, to.gate.y)
    if not point then return false, string.format('no arrival point of %s is known', to.label or to.map) end
    dialogOpened = false
    local asked, error = I.request(point.name)
    if not asked then return false, 'the game did not take the request: ' .. tostring(error) end
    -- what hangs from a Carrier: where each load hangs, in the Carrier's own frame (so it can be put back the same way after the game has moved both)
    local carrier = c.pawn and #(c.loads or {}) > 0 and vehicle.pose(c.pawn) or nil
    local loads = {}
    for _, l in ipairs(carrier and c.loads or {}) do
        local pose = vehicle.pose(l.actor)
        if pose then
            loads[#loads + 1] = { class = l.names[1], dx = pose.x - carrier.x, dy = pose.y - carrier.y, dz = pose.z - carrier.z, dyaw = pose.yaw - carrier.yaw, pitch = pose.pitch, roll = pose.roll }
        else
            loads[#loads + 1] = { class = l.names[1] } -- its place cannot be read: it is looked for on arrival, not moved
        end
    end
    hop = { askedAt = now, carrierYaw = carrier and carrier.yaw, loads = loads, toMap = to.map, toPlace = to.place, toTitle = N.title(to), fromTitle = N.title(c.trip.from), fromGate = c.trip.from.gate, cross = c.trip.cross, toGate = to.gate,
        info = c.info, cost = c.cost, take = c.take, point = point.name, dialogSeen = dialogOpened }
    I.log(string.format('%s -> %s: asked the game to travel to %s (arrival point %s, %.0f m from the portal, %d Spice Residue when you confirm)', hop.fromTitle, hop.toTitle,
        to.label or to.map, point.name, math.sqrt((point.x - to.gate.x) ^ 2 + (point.y - to.gate.y) ^ 2) / 100, c.cost))
    return true
end

-- The player's answer to the game's travel dialog (true: Confirm). Cancel forgets the trip; Confirm takes the fuel from this map's consoles now.
function I.answer(confirmed, take)
    if not hop or hop.confirmed then return end
    local now = I.now()
    if now - hop.askedAt >= I.WINDOW then hop = nil return end
    if I.needDialog and not hop.dialogSeen then return end -- the answer to some other dialog
    if not confirmed then
        I.log(string.format('%s -> %s: the travel was cancelled, nothing was taken', hop.fromTitle, hop.toTitle))
        hop = nil
        return
    end
    hop.confirmed, hop.confirmedAt = true, now
    local paid = {}
    for _, t in ipairs(hop.take or {}) do
        local removed, why = take(t.portal, t.amount)
        paid[#paid + 1] = string.format('%d from %s%s', removed or 0, N.title(t.portal), (removed or 0) < t.amount and (' (' .. tostring(why) .. ')') or '')
    end
    I.log(string.format('%s -> %s: confirmed; %d Spice Residue for the trip: %s', hop.fromTitle, hop.toTitle, hop.cost or 0, table.concat(paid, ', ')))
end

-- ---- arriving ----------------------------------------------------------------------------------------------------------
local function turnOf(from, to) -- the turn from one yaw to another, at most half a round either way
    local d = (to - from) % 360
    if d > 180 then d = d - 360 end
    return d
end

-- The vehicle that came with the player: of the class the player drove, free (not harnessed), nearest to him within I.VEHICLE_NEAR.
local function findVehicle(pawn, className)
    local at = call(function() return pawn:K2_GetActorLocation() end)
    local best, bestD
    for _, v in ipairs(call(function() return FindAllOf('DuneVehicle') end) or {}) do
        if valid(v) and call(function() return v:GetFName():ToString():sub(1, 9) end) ~= 'Default__' and vehicle.names(v)[1] == className
            and call(function() return v:IsBeingHarnessed() end) ~= true then
            local l = call(function() return v:K2_GetActorLocation() end)
            if at and l then
                local d = math.sqrt((l.X - at.X) ^ 2 + (l.Y - at.Y) ^ 2 + (l.Z - at.Z) ^ 2)
                if d <= I.VEHICLE_NEAR and (not bestD or d < bestD) then best, bestD = v, d end
            end
        end
    end
    return best
end

-- How much higher than the plain arrival a Carrier with loads comes out: its loads hang I.LOAD_DROP or more under it and must not be in the floor.
local function loadLift(hop, a, g)
    local drop = 0
    for _, l in ipairs(hop.loads or {}) do drop = math.max(drop, -math.min(l.dz or 0, -I.LOAD_DROP)) end
    if drop == 0 then return 0 end
    return math.max(0, drop + I.LOAD_CLEAR - (a.z - g.z))
end

-- Moves the vehicle so that the middle of its body comes out at `a` ({ x, y, z, yaw }), as teleport.lua's move does: its pivot turned with it, a flying
-- vehicle's own control rotator turned too, further out along the front when a spot is refused. True, which spot.
local function placeVehicle(v, a, g, body)
    local r = call(function() return v:K2_GetActorRotation() end)
    local turn = turnOf(call(function() return r.Yaw end) or 0, a.yaw)
    local view = vehicle.view(v)
    for i, extra in ipairs(I.EXTRA) do
        local px, py, pz = T.pivot({ x = a.x + g.fx * extra, y = a.y + g.fy * extra, z = a.z + vehicle.LIFT, turn = turn }, body.ox, body.oy, body.oz)
        if vehicle.carry(v, { X = px, Y = py, Z = pz }, { Pitch = 0, Yaw = a.yaw, Roll = 0 }) then
            if view then vehicle.setView(v, { Pitch = 0, Yaw = a.yaw, Roll = 0 }) end
            return true, i
        end
    end
    return false
end

-- The load of a Carrier that came with it: a vehicle of the class `class` near the Carrier (hanging from it or free), not the Carrier, not one already taken.
local function findLoad(carrier, class, taken)
    local at = call(function() return carrier:K2_GetActorLocation() end)
    local best, bestD
    for _, v in ipairs(call(function() return FindAllOf('DuneVehicle') end) or {}) do
        if valid(v) and v ~= carrier and not taken[v] and call(function() return v:GetFName():ToString():sub(1, 9) end) ~= 'Default__' and vehicle.names(v)[1] == class then
            local l = call(function() return v:K2_GetActorLocation() end)
            if at and l then
                local d = math.sqrt((l.X - at.X) ^ 2 + (l.Y - at.Y) ^ 2 + (l.Z - at.Z) ^ 2)
                if d <= I.VEHICLE_NEAR and (not bestD or d < bestD) then best, bestD = v, d end
            end
        end
    end
    return best
end

local after -- a Carrier's loads, looked at again two seconds after they were put back: the log shows whether the harness held
local sitting -- a pilot to be put back in his vehicle: { vehicle, title (the trip), name (the vehicle's), at (when), tries }
local grab -- a Carrier's load to be grabbed again once the pilot sits in it: { carrier, loads, classes, title, name, since, at, stage ('seat' | 'press' | 'release' | 'look'), tries }

-- Drops everything a trip left pending (the tests start each trip from nothing).
function I.forget() hop, sitting, after, grab = nil, nil, nil, nil end

-- Puts each load back where it hung from the Carrier (the way teleport.lua does inside a map): the Carrier's new pose, the load's recorded offset turned with it.
-- Returns the loads that were moved.
local function bringLoads(carrier, hop, found)
    local pose = vehicle.pose(carrier)
    local moved = {}
    local placed = {} -- the loads the harness key may be pressed for: under the Carrier, or where the game put them when their place cannot be read
    for i, l in ipairs(hop.loads) do
        local load = found[i]
        if not load then
            I.log(string.format('carrying %s: it did not come with the Carrier', l.class or '?'))
        elseif not (l.dx and pose and hop.carrierYaw) then
            placed[i] = load
            I.log(string.format('carrying %s: its place cannot be read, it is left where the game put it (%s)', l.class or '?', vehicle.harness(load)))
        else
            -- a snug load has its pivot where the Carrier's is: free, it goes at least I.LOAD_DROP under it (the Carrier came out higher for that, loadLift)
            local rx, ry = T.rotate(l.dx, l.dy, turnOf(hop.carrierYaw, pose.yaw))
            local at = { X = pose.x + rx, Y = pose.y + ry, Z = pose.z + math.min(l.dz, -I.LOAD_DROP) }
            local before = vehicle.harness(load)
            local ok = vehicle.carry(load, at, { Pitch = l.pitch, Yaw = pose.yaw + l.dyaw, Roll = l.roll })
            if ok then placed[i], moved[#moved + 1] = load, load end
            I.log(string.format('carrying %s: %s (before: %s)', l.class or '?', ok and string.format('put back under the Carrier at %.0f, %.0f, %.0f', at.X, at.Y, at.Z)
                or 'the move was refused (the spot under the Carrier is taken?): it stays where the game put it and the harness key is not pressed for it', before))
            if not ok then I.say(string.format('%s: %s could not be put under the Carrier: grab it yourself', hop.toTitle, l.class or 'the load')) end
        end
    end
    after = { at = I.now() + 2, carrier = carrier, loads = found, classes = hop.loads }
    -- the game lets go of a load on a map change: the pilot's harness key takes it up again once he sits in the Carrier (see grabStep)
    local came = false
    for i = 1, #hop.loads do if valid(placed[i]) then came = true end end
    if came then
        grab = { carrier = carrier, loads = placed, classes = hop.loads, title = hop.toTitle, name = hop.info.names[1] or 'the Carrier', since = I.now(),
            at = I.now() + I.GRAB_AFTER, stage = 'seat', tries = 0 }
    end
    return moved
end

-- One step of the grab: wait until the pilot sits in the Carrier, press the harness key, hold it a second, let it go, look at the load; again up to I.GRAB_TRIES times.
local function grabStep(now, pawn)
    local g = grab
    if not valid(g.carrier) then
        I.log(string.format('%s: the Carrier is gone, nothing was grabbed', g.title))
        grab = nil
        return
    end
    if g.stage == 'release' then -- whatever happened since, the key that went down comes up
        local ok = vehicle.harnessKey(g.carrier, false)
        I.log(string.format('%s: harness key up%s', g.title, ok and '' or ' (the game did not take the call)'))
        g.stage, g.at = 'look', now + I.GRAB_LOOK
        return
    end
    local pending -- the first load the Carrier does not hold (a Carrier holds one vehicle)
    for i, l in ipairs(g.classes) do
        if valid(g.loads[i]) and not vehicle.holds(g.carrier, g.loads[i]) then pending = { actor = g.loads[i], class = l.class or '?' } break end
    end
    if g.stage == 'look' then
        if not pending then
            for i, l in ipairs(g.classes) do
                if valid(g.loads[i]) then I.log(string.format('%s: carrying %s: it hangs from the Carrier again (%s)', g.title, l.class or '?', vehicle.harness(g.loads[i]))) break end
            end
            grab = nil
        elseif vehicle.cableChild(g.carrier) ~= 'none' and vehicle.cableChild(g.carrier) ~= 'no cable component' then
            -- the cable names a load: the game took the key and is reeling it up. A second press now would let it go, so it is waited for.
            g.reeled = (g.reeled or 0) + 1
            if g.reeled == 1 then I.log(string.format('%s: carrying %s: the cable names %s but it is not held yet (%s): waited for, the key is not pressed again', g.title, pending.class, vehicle.cableChild(g.carrier), vehicle.harness(pending.actor))) end
            if g.reeled <= I.GRAB_REEL then
                g.at = now + 1
            else
                I.log(string.format('%s: carrying %s: still not held after %d s of waiting (%s)', g.title, pending.class, I.GRAB_REEL, vehicle.harness(pending.actor)))
                I.say(string.format('%s: %s is not on the cable: grab it yourself with the harness key', g.title, pending.class))
                grab = nil
            end
        elseif g.tries >= I.GRAB_TRIES then
            I.log(string.format('%s: carrying %s: not held after %d tries (%s; the cable lists %s)', g.title, pending.class, g.tries, vehicle.harness(pending.actor), vehicle.cableChild(g.carrier)))
            I.say(string.format('%s: %s is not on the cable: grab it yourself with the harness key', g.title, pending.class))
            grab = nil
        else
            I.log(string.format('%s: carrying %s: not held (%s), again', g.title, pending.class, vehicle.harness(pending.actor)))
            g.stage, g.at = 'press', now + 1
        end
        return
    end
    if not pending then
        I.log(string.format('%s: nothing to grab: the Carrier holds its load', g.title))
        grab = nil
        return
    end
    -- 'seat' and 'press': the pilot must sit in the Carrier (the harness key is his)
    if not (valid(pawn) and pawn:GetAddress() == g.carrier:GetAddress()) then
        g.stage = 'seat'
        if now - g.since >= I.GRAB_WAIT then
            I.log(string.format('%s: you are not in %s: its load is left for you to grab', g.title, g.name))
            I.say(string.format('%s: get in %s and grab %s with the harness key', g.title, g.name, pending.class))
            grab = nil
        else
            g.at = now + 1
        end
        return
    end
    if g.stage == 'seat' then g.stage, g.at = 'press', now + I.GRAB_AFTER return end
    g.tries = g.tries + 1
    local c, l = vehicle.pose(g.carrier), vehicle.pose(pending.actor)
    local where = c and l and string.format('%.0f cm below it, %.0f cm to the side', c.z - l.z, math.sqrt((l.x - c.x) ^ 2 + (l.y - c.y) ^ 2)) or 'its place cannot be read'
    local ok = vehicle.harnessKey(g.carrier, true)
    I.log(string.format('%s: grabbing %s again, try %d: harness key down%s; the load is %s', g.title, pending.class, g.tries, ok and '' or ' (the game did not take the call)', where))
    g.stage, g.at = 'release', now + I.GRAB_HOLD
end

local function placePlayer(pc, pawn, a, g)
    for i, extra in ipairs(I.EXTRA) do
        local rot = { Pitch = 0, Yaw = a.yaw, Roll = 0 }
        if call(function() return pawn:K2_TeleportTo({ X = a.x + g.fx * extra, Y = a.y + g.fy * extra, Z = a.z }, rot) end) == true then
            call(function() pc:SetControlRotation(rot) end)
            return true, i
        end
    end
    return false
end

-- One look (every half second): the trip has been confirmed, the new map is there, the player has landed, the destination portal is loaded: move him.
-- o.mapKey() the map the player is in now, o.portals() this map's portals (live records).
function I.tick(o)
    local now = I.now()
    if I.hold and I.hold.busy() then -- the ground at the portal is not loaded yet: what follows the arrival starts when the vehicle is let go
        if sitting then sitting.at = now + I.SEAT_AFTER end
        if grab then grab.since, grab.at = now, now + I.GRAB_AFTER end
        if after then after.at = now + 2 end
        return
    end
    if sitting and now >= sitting.at then
        local s = sitting
        local pc = call(function() return FindFirstOf('PlayerController') end)
        local pawn = valid(pc) and call(function() return pc:K2_GetPawn() end)
        if not valid(s.vehicle) then
            I.log(string.format('%s: the vehicle is gone, nobody was seated', s.title))
            sitting = nil
        elseif valid(pawn) and pawn:GetAddress() == s.vehicle:GetAddress() then
            I.log(string.format('%s: you are back in %s', s.title, s.name))
            sitting = nil
        elseif valid(pawn) and vehicle.is(pawn) then
            I.log(string.format('%s: you sit in another vehicle already, nobody is seated', s.title))
            sitting = nil
        elseif s.tries >= I.SEAT_TRIES then
            I.log(string.format('%s: %s: you stand beside it', s.title, s.asked and string.format('the game said yes to the seat in %s but you are not in it', s.name)
                or string.format('the game did not seat you in %s after %d tries', s.name, s.tries)))
            I.say(string.format('%s: the game would not seat you in %s: get in yourself', s.title, s.name))
            sitting = nil
        elseif valid(pawn) then
            s.tries = s.tries + 1
            if not s.asked then -- once the game said yes it is only waited for: a second ask would find the vehicle taken
                local ok, why = I.seat.enter(pawn, s.vehicle)
                s.asked = ok == true
                I.log(string.format('%s: seating you in %s, try %d: %s', s.title, s.name, s.tries, ok and 'asked, the game said yes' or tostring(why)))
            end
            s.at = now + 1
        else
            s.at = now + 1
        end
    end
    if grab and now >= grab.at then
        local pc = call(function() return FindFirstOf('PlayerController') end)
        grabStep(now, valid(pc) and call(function() return pc:K2_GetPawn() end) or nil)
    end
    if after and now >= after.at then
        local look = after
        after = nil
        if valid(look.carrier) then
            I.log(string.format('the Carrier 2 s after: %s; its cable component lists %s as its child', vehicle.harness(look.carrier), vehicle.cableChild(look.carrier)))
            for i, l in ipairs(look.classes) do
                if valid(look.loads[i]) then I.log(string.format('carrying %s 2 s after: %s', l.class or '?', vehicle.harness(look.loads[i]))) end
            end
        end
    end
    if not hop then return end
    if not hop.confirmed then
        if I.needDialog and not hop.dialogSeen and now - hop.askedAt >= I.NO_DIALOG then
            local text = string.format('%s: the game showed no travel dialog (is the destination map available?)', hop.fromTitle)
            I.log(string.format('%s -> %s: the game showed no travel dialog within %d s: the trip is forgotten, nothing was taken', hop.fromTitle, hop.toTitle, I.NO_DIALOG))
            I.say(text)
            hop = nil
        end
        return
    end
    if o.mapKey() ~= hop.toMap then
        if now - hop.confirmedAt > I.GIVE_UP then
            I.log(string.format('%s -> %s: the new map never came, the trip is forgotten', hop.fromTitle, hop.toTitle))
            hop = nil
        end
        return
    end
    hop.arrivedAt = hop.arrivedAt or now
    if now - hop.arrivedAt < I.SETTLE then return end
    local pc = call(function() return FindFirstOf('PlayerController') end)
    local pawn = valid(pc) and call(function() return pc:K2_GetPawn() end)
    if not valid(pawn) then return end
    local class = call(function() return StaticFindObject(I.CHARACTER) end)
    if not (vehicle.is(pawn) or (valid(class) and call(function() return pawn:IsA(class) end) == true)) then return end -- not the player's character yet
    local to
    for _, p in ipairs(o.portals() or {}) do
        if not p.remote and p.id == hop.toPlace and p.gate then to = p end
    end
    if not to then
        if now - hop.arrivedAt >= I.ARRIVE_TIMEOUT then
            local here = call(function() return pawn:K2_GetActorLocation() end)
            local g = hop.toGate
            local away = here and g and call(function() return math.sqrt((here.X - g.x) ^ 2 + (here.Y - g.y) ^ 2) end)
            I.log(string.format('%s -> %s: the portal was not found in the new map after %d s (the player is %s from where it was published: not loaded yet, or taken down)',
                hop.fromTitle, hop.toTitle, I.ARRIVE_TIMEOUT, away and string.format('%.0f m', away / 100) or 'an unknown distance'))
            I.say(string.format('%s is not there (not loaded, or taken down?): you stay where the game put you', hop.toTitle))
            hop = nil
        end
        return
    end
    hop.foundAt = hop.foundAt or now
    if now - hop.foundAt < I.GROUND then return end
    -- the vehicle that came with him (he may have got in already: then he is the pawn)
    local v, body
    if hop.info.vehicle then
        v = vehicle.is(pawn) and pawn or findVehicle(pawn, hop.info.names[1])
        if not v then
            if now - hop.arrivedAt < I.VEHICLE_WAIT then return end
            I.log(string.format('%s did not come with you: only you are moved', hop.info.names[1] or 'the vehicle'))
        else
            body = vehicle.body(v)
        end
    end
    local found = {}
    if v and body and #(hop.loads or {}) > 0 then
        local taken, missing = {}, false
        for i, l in ipairs(hop.loads) do
            found[i] = findLoad(v, l.class, taken)
            if found[i] then taken[found[i]] = true else missing = true end
        end
        if missing and now - hop.arrivedAt < I.VEHICLE_WAIT then return end -- the game brings them a moment after the Carrier
    end
    hop.tries = (hop.tries or 0) + 1
    local g = to.gate
    local okVehicle, whichVehicle, okPlayer, whichPlayer = false, nil, true, nil
    local a, p
    if v and body then
        a, p = I.arrival(hop, to, body.radius)
        a.z = a.z + loadLift(hop, a, g)
        okVehicle, whichVehicle = placeVehicle(v, a, g, body)
        if pawn ~= v then okPlayer, whichPlayer = placePlayer(pc, pawn, p, g) end
        if not okVehicle then okPlayer = false end -- the pilot is moved with his vehicle: both are tried again
    else
        a = I.arrival(hop, to, nil)
        okPlayer, whichPlayer = placePlayer(pc, pawn, a, g)
    end
    if not okPlayer then
        if hop.tries >= I.TRIES then
            I.log(string.format('%s -> %s: the way out is blocked, nobody was moved', hop.fromTitle, hop.toTitle))
            I.say(string.format('%s: the way out is blocked, you stay where the game put you', hop.toTitle))
            hop = nil
        end
        return
    end
    local came = okVehicle and { v } or {}
    if pawn ~= v then came[#came + 1] = pawn end
    if okVehicle and #(hop.loads or {}) > 0 then
        for _, load in ipairs(bringLoads(v, hop, found)) do came[#came + 1] = load end
    end
    if I.hold then
        I.hold.arrived(came, { x = a.x, y = a.y, z = a.z, radius = okVehicle and body.radius or I.WALKER, floor = g.z }, hop.toTitle)
    end
    local note = ''
    if v then
        local name = hop.info.names[1] or 'the vehicle'
        if pawn ~= v then sitting = { vehicle = v, title = hop.toTitle, name = name, at = now + I.SEAT_AFTER, tries = 0 } end
        note = string.format('; %s put in front of it, %s', name, pawn == v and 'you in it' or 'you are put back in it a moment later')
    end
    if (whichVehicle or 1) > 1 or (whichPlayer or 1) > 1 then note = note .. ' (the exact spot was refused: a spot further out)' end
    I.log(string.format('%s -> %s: you came out of %s%s', hop.fromTitle, hop.toTitle, hop.toTitle, note))
    hop = nil
end

-- ---- start ------------------------------------------------------------------------------------------------------------
-- o.mapKey() the map the player is in, o.portals() the live portal records, o.take(portal, amount) the delete of the fuel, o.log(text), o.say(text), o.hold (hold.lua).
function I.start(o)
    if o.log then I.log = o.log end
    if o.say then I.say = o.say end
    I.hold = o.hold -- hold.lua: keeps what arrived in place until its ground is loaded
    local okAnswer = pcall(RegisterHook, I.ANSWER, function(_, confirmed)
        local ok, yes = pcall(function() return confirmed:get() end)
        if not ok then return end
        ExecuteInGameThread(function() local fine, err = pcall(I.answer, yes == true, o.take) if not fine then I.log('error: ' .. tostring(err)) end end)
    end)
    -- the game's dialog opens once per leg (ClientRequestTravelDialog): an answer counts only after one did for this request
    local okDialog = pcall(RegisterHook, I.DIALOG, function()
        dialogOpened = true -- it fires inside the request, before the trip is recorded (2026-12-12: the first Cancel was ignored because it was only noted on a recorded trip)
        if hop and not hop.confirmed then hop.dialogSeen = true end
    end)
    I.needDialog = okAnswer and okDialog
    LoopInGameThreadWithDelay(500, function()
        local ok, err = pcall(I.tick, o)
        if not ok then
            I.log('error in the arrival: ' .. tostring(err))
            hop = nil
        end
    end)
end

return I
