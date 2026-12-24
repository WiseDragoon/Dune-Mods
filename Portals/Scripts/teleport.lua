-- The on-foot teleport: one loop polls the player's position every TICK_MS; the step from the last position to this one is handed to
-- travel.lua, and a trip it finds moves the player (K2_TeleportTo, as the Elevator's; the view turns with SetControlRotation) to the front
-- of the destination portal, walking away from it. MODDING-NOTES "Walk-through gates" is the method (a segment test, so a fast mover cannot
-- skip a thin gate between two polls; a cooldown against bouncing on the plane; time by GetRealTimeSeconds, os.clock is CPU time).
-- The traveller is the player's pawn: the character on foot, or the vehicle being driven (vehicle.lua: a Sandbike, Treadwheel, Buggy, Scout, Assault,
-- Sandcrawler, Regis Tank or Carrier Ornithopter; a Carrier brings what hangs from it). A vehicle is followed by the middle of its body, comes out as far from the plane as
-- it is big, and the sideways speed it had is turned with it (a push, measured after the move: the first rides show whether the game keeps the speed).
-- A trip costs Spice Residue (network.lua: N.trip), taken from the consoles' storages: the fuel is counted afresh at the crossing, the trip is refused when
-- the network holds too little, and the fuel is taken once the traveller has arrived (so a blocked arrival costs nothing).
-- Where the terrain is not loaded yet the traveller is held at the arrival until it is (hold.lua); its speed is given back after that.
-- When something stands at every spot in front of the portal, the traveller comes out at the nearest free place round it (near.lua): the user, 2026-12-24. The
-- terrain there must be loaded to find one, so for a portal far away the traveller waits for it in the air over the portal's front.
--
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes UE4SS; pcall cannot catch it).
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local travel = dofile(ROOT .. '/Scripts/travel.lua')
local N = dofile(ROOT .. '/Scripts/network.lua')
local vehicle = dofile(ROOT .. '/Scripts/vehicle.lua')
local nearby = dofile(ROOT .. '/Scripts/near.lua')
local settings = dofile(ROOT .. '/Scripts/settings.lua').new(ROOT .. '/mod.ini')

local T = {}
local TICK_MS = 50
local CHARACTER = '/Script/Engine.Character'
local STATICS = '/Script/Engine.Default__GameplayStatics'
T.WALKER = 50 -- cm: the half-size of a player on foot, for the ground under him
T.TALL = 100  -- cm: his half-height, with some room
T.ROUND = 2500 -- cm: the ground this far round a spot this far in front of a blocked portal must be loaded before a free place is looked for
T.UP = { 1500, 3000, 6000, 12000 } -- cm over the portal's floor: where the traveller waits for that, the first free one
T.BACK = { 0, 100, 300 } -- cm over the place he crossed at: where he is put back when there is no free place

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local log = function(text) print('[Portals] ' .. text .. '\n') end

-- Moves the pawn to the first of `spots` ({ x, y, z }: its middle) the game takes, turning it and the view by `turn` degrees. A vehicle (`body`: vehicle.lua) is put
-- so that the middle of its body comes out there, a little higher (vehicle.LIFT), its pivot turned with it, and a flying vehicle's own control rotator turned too.
-- Returns the spot, where the traveller's middle is now ({ x, y, z }), and the pivot it was given (a vehicle), or nil.
local function move(pc, pawn, spots, turn, body)
    local r = call(function() return pawn:K2_GetActorRotation() end)
    turn = turn % 360 -- the same turn, at most half a round either way (450 is 90, 270 is -90)
    if turn > 180 then turn = turn - 360 end
    local yaw = (call(function() return r.Yaw end) or 0) + turn
    local view = body and vehicle.view(pawn) -- a flying vehicle's own control rotator, read before anything is turned
    local pitch, roll = 0, 0
    if body then pitch, roll = call(function() return r.Pitch end) or 0, call(function() return r.Roll end) or 0 end
    for _, spot in ipairs(spots) do
        local x, y, z = spot.x, spot.y, spot.z + (body and vehicle.LIFT or 0)
        local rot = { Pitch = pitch, Yaw = yaw, Roll = roll }
        local ok, pivot
        if body then
            local px, py, pz = travel.pivot({ x = x, y = y, z = z, turn = turn }, body.ox, body.oy, body.oz)
            pivot = { X = px, Y = py, Z = pz }
            ok = vehicle.carry(pawn, pivot, rot)
        else
            ok = vehicle.teleport(pawn, { X = x, Y = y, Z = z }, rot)
        end
        if ok then
            local cr = call(function() return pc:GetControlRotation() end)
            if cr then call(function() pc:SetControlRotation({ Pitch = cr.Pitch, Yaw = cr.Yaw + turn, Roll = cr.Roll }) end) end
            if view then vehicle.setView(pawn, { Pitch = view.Pitch, Yaw = view.Yaw + turn, Roll = view.Roll }) end
            return spot, { x = x, y = y, z = z }, pivot
        end
    end
end

-- A Carrier's loads are put where they hang from it again: the game's cable would pull a load across afterwards (it was seen to fly, 2026-12-11), so each is
-- teleported to the Carrier's new pivot plus the offset it had (turned with the Carrier), turned the same. `loads` carry the pose they had before
-- the move (l.pose, l.away = cm from the Carrier then); `from` is the Carrier's pose before the move.
local function bringLoads(loads, from, pivot, turn)
    for _, l in ipairs(loads) do
        if l.pose and from and pivot then
            local rx, ry = travel.rotate(l.pose.x - from.x, l.pose.y - from.y, turn)
            local at = { X = pivot.X + rx, Y = pivot.Y + ry, Z = pivot.Z + (l.pose.z - from.z) }
            local ok = vehicle.carry(l.actor, at, { Pitch = l.pose.pitch, Yaw = l.pose.yaw + turn, Roll = l.pose.roll })
            log(string.format('carrying %s: %s', l.names[1] or '?', ok and string.format('teleported with it, to %.0f, %.0f, %.0f', at.X, at.Y, at.Z)
                or 'could not be teleported (refused): the game\'s cable pulls it across'))
        else
            log(string.format('carrying %s: its place cannot be read, it is left to the game\'s cable', l.names[1] or '?'))
        end
    end
end

-- What a trip costs this traveller: the number and what it carries, or nil and a sentence. A player on foot pays N.COST.player; a vehicle its
-- own price, a Carrier also the price of everything hanging from it (found now, at the crossing, not at every poll); all of it after the fuel
-- setting (settings.lua).
local function price(pawn, info)
    local multiplier = settings.fuelMultiplier()
    if not info.vehicle then return N.trip('player', nil, multiplier), {} end
    local loads, kinds = {}, {}
    if info.kind == 'carrier' then loads = vehicle.loads(pawn) end
    for _, l in ipairs(loads) do
        local k = N.kind(l.names)
        if not k then return nil, string.format('%s cannot be carried through a portal', l.names[1] or 'this vehicle') end
        kinds[#kinds + 1] = k
    end
    return N.trip(info.kind, kinds, multiplier), loads
end

-- The fuel of one trip: counts every console of the map afresh (the shield's colour is up to a second old), and answers the list of
-- { portal, amount } to take, or nil and the Spice Residue the network holds.
local function charge(o, portals, trip, cost)
    for _, p in ipairs(portals) do
        if p.map == trip.from.map then
            local n = o.fuelOf(p)
            p.fuel = n or 0
        end
    end
    local take = N.charge(portals, trip.from, cost)
    return take, N.fuel(portals, trip.from)
end

-- What the player's pawn is: { vehicle = false, kind = 'player' }, or a vehicle with the kind its price is known by (nil: not one of the priced vehicles,
-- the portal does not move it; said in the log once per class).
local function classify(pawn, character, told)
    if vehicle.is(pawn) then
        local names = vehicle.names(pawn)
        local kind = N.kind(names)
        if kind then
            log(string.format('driving %s: a portal takes it as a %s (%d Spice Residue)', names[1] or '?', kind, N.cost(kind, settings.fuelMultiplier()) or 0))
        elseif not told[names[1] or '?'] then
            told[names[1] or '?'] = true
            log(string.format('driving %s: a portal does not move this kind of vehicle', names[1] or '?'))
        end
        return { vehicle = true, kind = kind, names = names }
    end
    if valid(character) and call(function() return pawn:IsA(character) end) == true then return { vehicle = false, kind = 'player' } end
    return {}
end

-- Starts the watcher. o.portals() -> the latest portal records (consoles.lua), o.fuelOf(portal) -> Spice Residue in its storage (or nil),
-- o.take(portal, amount) -> how many were taken and why not (all), o.say(text) shows the player a line, o.log(text), o.depart(trip) -> true, or false and a
-- sentence: starts a trip to a portal of another map (interworld.lua), o.hold keeps an arrival in place until its ground is loaded (hold.lua).
function T.start(o)
    if o and o.log then log = o.log end
    local state, prev, said, told = {}, nil, {}, {}
    local who, info, pending -- the pawn being followed (its address), what it is, and the speed still to turn after a vehicle's move
    local later -- a Carrier's loads, looked at again two seconds after the move: the log shows whether the harness held
    local waiting = false -- the traveller was held at the last poll
    local seeking -- a crossing whose way out is blocked, the traveller waiting in the air over the portal until the ground there is loaded

    local function tell(text)
        log(text)
        if o.say and not o.say(text) then log('(the on-screen message could not be shown)') end
    end

    -- What a crossing `c` carries is put where it hangs again, for the traveller's new pivot.
    local function follow(c, pivot, turn)
        if c.pose then bringLoads(c.loads, c.pose, pivot, turn) end
    end

    -- The traveller of the crossing `c` ({ trip, pawn, info, body, loads, cost, take, before (its speed), pose (a Carrier's with loads), at (its middle when it crossed) })
    -- has come out at `spot`, its middle at `at`: the fuel is taken, its loads follow, and the ground is waited for.
    local function arrived(c, spot, at, pivot, now)
        local trip, g, name = c.trip, c.trip.to.gate, c.info.names and c.info.names[1] or '?'
        travel.arrived(state, trip, now)
        local paid = {}
        for _, t in ipairs(c.take) do
            local removed, why = o.take(t.portal, t.amount)
            paid[#paid + 1] = string.format('%d from %s%s', removed or 0, N.title(t.portal), (removed or 0) < t.amount and (' (' .. tostring(why) .. ')') or '')
        end
        prev = at
        local turn = trip.arrival.turn % 360
        if turn > 180 then turn = turn - 360 end
        log(string.format('%s -> %s: crossed %.0f cm from the middle, %.0f cm up, going %s; came out %.0f, %.0f, %.0f on the front, turned %.0f degrees%s%s',
            N.title(trip.from), N.title(trip.to), trip.cross.across, trip.cross.up, trip.cross.dir > 0 and 'out of the front' or 'in at the front', at.x, at.y, at.z,
            turn, spot.how and (' (the exact spot was refused: ' .. spot.how .. ')') or '',
            c.info.vehicle and ('; ' .. name .. ' as a ' .. c.info.kind) or ''))
        log(string.format('%d Spice Residue for the trip: %s', c.cost, table.concat(paid, ', ')))
        follow(c, pivot, trip.arrival.turn)
        if c.info.vehicle then
            pending = { at = now + 0.1, loads = c.pose and c.loads or nil }
            later = c.pose and { at = now + 2, loads = c.loads, carrier = c.pawn } or nil
            -- at a free place somewhere round the portal (spot.floor) it stands still: it could drive into whatever is there
            if c.before and not spot.floor and c.before.x ^ 2 + c.before.y ^ 2 > travel.SPEED ^ 2 then
                local wx, wy = travel.rotate(c.before.x, c.before.y, trip.arrival.turn)
                pending.before, pending.want = c.before, { x = wx, y = wy, z = c.before.z }
            end
        end
        -- what hangs from a Carrier hangs still while the Carrier is held
        if o.hold then
            o.hold.arrived({ c.pawn }, { x = at.x, y = at.y, z = at.z, radius = c.body and c.body.radius or T.WALKER, floor = spot.floor or g.z }, N.title(trip.to))
        end
    end

    -- The ground round the blocked portal is loaded: the traveller goes to the nearest free place, or back to where it crossed when there is none (`c.up`: it is in the
    -- air over the portal's front, turned already).
    local function seek(c, pc, now)
        local trip, g = c.trip, c.trip.to.gate
        local turn, ignore = c.up and 0 or trip.arrival.turn, { c.pawn }
        for _, l in ipairs(c.loads) do ignore[#ignore + 1] = l.actor end
        local body = c.up and c.body and vehicle.body(c.pawn) or c.body
        local size = body and { radius = body.radius, half = body.ez } or { radius = T.WALKER, half = T.TALL }
        local step = 1
        local places = nearby.places(c.pawn, g, size, nil, step, ignore)
        while places do
            for _, p in ipairs(places) do p.z = p.z + travel.loadLift(c.pose and c.loads, p.z, p.floor) end
            local spot, at, pivot = move(pc, c.pawn, places, turn, body)
            if spot then
                tell(string.format('%s: the way out is blocked: you are %.0f m from the portal, %s', N.title(trip.to), math.sqrt((at.x - g.x) ^ 2 + (at.y - g.y) ^ 2) / 100, spot.how))
                return arrived(c, spot, at, pivot, now)
            end
            step = step + 1
            places = nearby.places(c.pawn, g, size, nil, step, ignore)
        end
        if c.up then
            local spots = {}
            for i, up in ipairs(T.BACK) do spots[i] = { x = c.at.x, y = c.at.y, z = c.at.z + up } end
            local spot, at, pivot = move(pc, c.pawn, spots, -trip.arrival.turn, body)
            if spot then
                prev = at
                follow(c, pivot, 0)
                o.hold.arrived({ c.pawn }, { x = at.x, y = at.y, z = at.z, radius = body and body.radius or T.WALKER, floor = trip.from.gate.z }, N.title(trip.from))
            else
                log(string.format('%s -> %s: the traveller could not be put back where it crossed', N.title(trip.from), N.title(trip.to)))
            end
        end
        travel.arrived(state, { to = trip.from }, now) -- not again at once
        tell(string.format('%s: the way out is blocked and there is no free place within %.0f m: you stay at %s', N.title(trip.to), nearby.RINGS * nearby.RING / 100, N.title(trip.from)))
    end

    -- Something stands at every spot in front of the portal. The free places are looked for at once when the ground there is loaded; else the traveller is taken up over
    -- the portal's front, so that the game loads it, and held there meanwhile.
    local function blocked(c, pc, now)
        local trip, g = c.trip, c.trip.to.gate
        travel.arrived(state, { to = trip.from }, now) -- not again at once
        local front = { x = g.x + g.fx * T.ROUND, y = g.y + g.fy * T.ROUND, z = g.z + T.ROUND, radius = T.ROUND, floor = g.z }
        if o.hold and not o.hold.loaded(c.pawn, front, { c.pawn }) then
            local spots = {}
            for i, up in ipairs(T.UP) do spots[i] = { x = front.x, y = front.y, z = g.z + up } end
            local spot, _, pivot = move(pc, c.pawn, spots, trip.arrival.turn, c.body)
            if spot then
                log(string.format('%s -> %s: the way out is blocked: held %.0f m over the front of the portal until the ground is loaded, then a free place is looked for',
                    N.title(trip.from), N.title(trip.to), (spot.z - g.z) / 100))
                c.up, seeking, prev = true, c, nil
                follow(c, pivot, trip.arrival.turn)
                o.hold.arrived({ c.pawn }, front, N.title(trip.to))
                return
            end
        end
        seek(c, pc, now)
    end

    LoopInGameThreadWithDelay(TICK_MS, function()
        if o.hold and o.hold.busy() then waiting, prev = true, nil return end
        if seeking then
            local c, pc = seeking, call(function() return FindFirstOf('PlayerController') end)
            seeking, prev = nil, nil
            local statics = call(function() return StaticFindObject(STATICS) end)
            if valid(pc) and valid(c.pawn) then seek(c, pc, valid(statics) and call(function() return statics:GetRealTimeSeconds(pc) end) or os.clock()) end
            return
        end
        local portals = o.portals()
        local live = false
        for _, p in ipairs(portals or {}) do if p.gate and (p.colour == 'green' or p.colour == 'red') then live = true end end
        if not live then prev, pending = nil, nil return end
        local pc = call(function() return FindFirstOf('PlayerController') end)
        if not valid(pc) then prev, pending = nil, nil return end
        local pawn = call(function() return pc:K2_GetPawn() end)
        if not valid(pawn) then prev, pending = nil, nil return end
        -- a new pawn (mounting, dismounting, a respawn) starts a new track: the step from a character to a vehicle's middle is no walk through a gate
        local id = call(function() return pawn:GetAddress() end) or call(function() return pawn:GetFullName() end)
        if id == nil then prev, pending = nil, nil return end
        if id ~= who or not info then
            who, prev, pending = id, nil, nil
            info = classify(pawn, call(function() return StaticFindObject(CHARACTER) end), told)
        end
        if not info.kind then prev, pending = nil, nil return end
        local cur, body
        if info.vehicle then
            body = vehicle.body(pawn)
            if body then
                cur = { x = body.cx, y = body.cy, z = body.cz }
                if not info.sized then
                    info.sized = true
                    log(string.format('its body: %s, half-size %.0f cm, half-height %.0f cm, the pivot is %.0f, %.0f, %.0f from the middle', body.source, body.radius, body.ez,
                        body.ox, body.oy, body.oz))
                end
            end
        else
            local l = call(function() return pawn:K2_GetActorLocation() end)
            local x, y, z = l and call(function() return l.X end), l and call(function() return l.Y end), l and call(function() return l.Z end)
            if type(x) == 'number' and type(y) == 'number' and type(z) == 'number' then cur = { x = x, y = y, z = z } end
        end
        if not cur then prev, pending = nil, nil return end
        local last = prev
        prev = cur
        local statics = call(function() return StaticFindObject(STATICS) end)
        local now = valid(statics) and call(function() return statics:GetRealTimeSeconds(pc) end) or os.clock()
        if waiting then -- let go a moment ago: what was to follow the move follows now
            waiting = false
            if pending then pending.at = now + 0.1 end
            if later then later.at = now + 2 end
        end
        if pending and now >= pending.at then
            local want = pending
            pending = nil
            if want.want then
                local v = now <= want.at + 0.5 and vehicle.velocity(pawn) -- a late poll (the game paused) leaves the speed alone
                if v then
                    -- only the sideways speed is turned: the fall after the lift (gravity) is the game's own
                    local dv = { x = want.want.x - v.x, y = want.want.y - v.y, z = 0 }
                    local pushed = math.sqrt(dv.x ^ 2 + dv.y ^ 2) > 50 and vehicle.push(pawn, dv)
                    log(string.format('speed before the move %.0f, %.0f, %.0f; 0.1 s after %.0f, %.0f, %.0f; wanted (turned) %.0f, %.0f, %.0f%s',
                        want.before.x, want.before.y, want.before.z, v.x, v.y, v.z, want.want.x, want.want.y, want.want.z,
                        pushed and string.format('; pushed by %.0f, %.0f, %.0f', dv.x, dv.y, dv.z) or ''))
                end
            end
            local here = want.loads and vehicle.pose(pawn)
            for _, l in ipairs(want.loads or {}) do
                local p = here and vehicle.pose(l.actor)
                log(string.format('carrying %s 0.1 s after: %s', l.names[1] or '?', p and string.format('%.0f cm from the Carrier (%s cm before the move)',
                    math.sqrt((p.x - here.x) ^ 2 + (p.y - here.y) ^ 2 + (p.z - here.z) ^ 2), l.away and string.format('%.0f', l.away) or '?') or 'its place cannot be read'))
                log(string.format('carrying %s 0.1 s after: %s', l.names[1] or '?', vehicle.harness(l.actor)))
            end
            local own = vehicle.view(pawn)
            local cr = call(function() return pc:GetControlRotation() end)
            local ar = call(function() return pawn:K2_GetActorRotation() end)
            if own or cr then
                log(string.format('view 0.1 s after the move: control rotation yaw %s, the vehicle\'s control rotator yaw %s, the vehicle\'s yaw %s',
                    cr and call(function() return string.format('%.0f', cr.Yaw) end) or '?', own and string.format('%.0f', own.Yaw) or 'none',
                    ar and call(function() return string.format('%.0f', ar.Yaw) end) or '?'))
            end
        end
        if later and now >= later.at then
            local look = later
            later = nil
            if now <= look.at + 3 and valid(look.carrier) then
                local here = vehicle.pose(look.carrier)
                log(string.format('the Carrier 2 s after the move: %s; its cable component lists %s as its child', vehicle.harness(look.carrier), vehicle.cableChild(look.carrier)))
                for _, l in ipairs(look.loads) do
                    local p = valid(l.actor) and here and vehicle.pose(l.actor)
                    log(string.format('carrying %s 2 s after: %s; %s', l.names[1] or '?', vehicle.harness(l.actor), p and string.format('%.0f cm from the Carrier',
                        math.sqrt((p.x - here.x) ^ 2 + (p.y - here.y) ^ 2 + (p.z - here.z) ^ 2)) or 'its place cannot be read'))
                end
            end
        end
        if not last then return end
        local slack = body and body.ez or nil -- the middle of a tall vehicle may be this far outside the opening: its body reaches into it
        local trip = travel.step(portals, last, cur, state, now, body and travel.out(body.radius) or nil, slack)
        if not trip then
            -- driving past the opening's edge: for the log, so a vehicle that was not taken shows where it went through
            local missed, plane = false, nil
            if info.vehicle then missed, plane = travel.missed(portals, last, cur, said, now, slack) end
            if missed then
                log(string.format('%s: the middle of the vehicle passed the plane %.0f cm from the middle of the opening (it reaches %.0f each way) and %.0f cm up (it is %.0f high, '
                    .. 'and %.0f cm of leeway for this vehicle): not taken; shield %s', N.title(missed), plane.across, missed.gate.half, plane.up, missed.gate.height, slack or 0,
                    tostring(missed.colour)))
            end
            -- walking or driving into a red shield: say why it does not work
            local red = travel.refused(portals, last, cur, said, now, slack)
            if red then
                local text = N.refusal(portals, red, price(pawn, info) or N.cost(info.kind, settings.fuelMultiplier()))
                if text then
                    log((info.vehicle and 'drove into a red shield: ' or 'walked into a red shield: ') .. text)
                    if o.say and not o.say(text) then log('(the on-screen message could not be shown)') end
                end
            end
            return
        end
        local cost, loads = price(pawn, info)
        if not cost then
            local text = string.format('%s: %s', N.title(trip.from), loads)
            log(text .. ', nobody moved')
            if o.say and not o.say(text) then log('(the on-screen message could not be shown)') end
            travel.arrived(state, { to = trip.from }, now)
            return
        end
        local take, held = charge(o, portals, trip, cost)
        if not take then
            local text = string.format('%s: not enough Spice Residue (%d needed, %d in the network)', N.title(trip.from), cost, held)
            log(text .. ', nobody moved')
            if o.say and not o.say(text) then log('(the on-screen message could not be shown)') end
            travel.arrived(state, { to = trip.from }, now) -- said once, not at every step
            return
        end
        if trip.to.remote then
            -- a portal of another map: the game's own map travel (interworld.lua). Nobody is moved here; the fuel is taken when the player confirms the game's dialog
            local started, why = false, 'trips to another map are not available'
            if o.depart then started, why = o.depart({ trip = trip, pawn = pawn, info = info, loads = loads, body = body, cost = cost, take = take }) end
            if not started then
                local text = string.format('%s: %s', N.title(trip.from), tostring(why))
                log(text .. ', nobody moved')
                if o.say and not o.say(text) then log('(the on-screen message could not be shown)') end
            end
            travel.arrived(state, { to = trip.from }, now) -- not again at once, whatever the answer
            return
        end
        local before = info.vehicle and vehicle.velocity(pawn)
        local carrierPose = info.vehicle and #loads > 0 and vehicle.pose(pawn) or nil
        for _, l in ipairs(carrierPose and loads or {}) do
            l.pose = vehicle.pose(l.actor)
            l.dz = l.pose and l.pose.z - carrierPose.z
            l.away = l.pose and math.sqrt((l.pose.x - carrierPose.x) ^ 2 + (l.pose.y - carrierPose.y) ^ 2 + (l.pose.z - carrierPose.z) ^ 2) or nil
        end
        local c = { trip = trip, pawn = pawn, info = info, body = body, loads = loads, cost = cost, take = take, before = before, pose = carrierPose, at = cur }
        local spot, at, pivot = move(pc, pawn, travel.spots(trip.arrival, trip.to.gate, body and body.ez), trip.arrival.turn, body)
        if spot then arrived(c, spot, at, pivot, now) else blocked(c, pc, now) end
    end)
end

return T
