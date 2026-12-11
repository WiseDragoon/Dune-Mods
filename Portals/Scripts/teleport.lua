-- The on-foot teleport: one loop polls the player's position every TICK_MS; the step from the last position to this one is handed to
-- travel.lua, and a trip it finds moves the player (K2_TeleportTo, as the Elevator's; the view turns with SetControlRotation) to the front
-- of the destination portal, walking away from it. MODDING-NOTES "Walk-through gates" is the method (a segment test, so a fast mover cannot
-- skip a thin gate between two polls; a cooldown against bouncing on the plane; time by GetRealTimeSeconds, os.clock is CPU time).
-- The traveller is the player's pawn: the character on foot, or the vehicle being driven (vehicle.lua: a Sandbike, Treadwheel, Buggy, Scout, Assault,
-- Sandcrawler or Carrier Ornithopter; a Carrier brings what hangs from it). A vehicle is followed by the middle of its body, comes out as far from the plane as
-- it is big, and the sideways speed it had is turned with it (a push, measured after the move: the first rides show whether the game keeps the speed).
-- A trip costs Spice Residue (network.lua: N.trip), taken from the consoles' storages: the fuel is counted afresh at the crossing, the trip is refused when
-- the network holds too little, and the fuel is taken once the traveller has arrived (so a blocked arrival costs nothing).
--
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes UE4SS; pcall cannot catch it).
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local travel = dofile(ROOT .. '/Scripts/travel.lua')
local N = dofile(ROOT .. '/Scripts/network.lua')
local vehicle = dofile(ROOT .. '/Scripts/vehicle.lua')

local T = {}
local TICK_MS = 50
local CHARACTER = '/Script/Engine.Character'
local STATICS = '/Script/Engine.Default__GameplayStatics'
local EXTRA = { 0, 60, 120, 200 } -- cm further out along the front when the exact spot is refused (something stands there)

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local log = function(text) print('[Portals] ' .. text .. '\n') end

-- Moves the pawn to the arrival (x, y, z, turn), turning it and the view; the spots further out along the front are tried when the first is
-- refused. A vehicle (`body`: vehicle.lua) is put so that the middle of its body comes out at the arrival, a little higher (vehicle.LIFT), its
-- pivot turned with it. Returns true, which spot and where the traveller's middle is now ({ x, y, z }), or false.
local function move(pc, pawn, trip, body)
    local a, g = trip.arrival, trip.to.gate
    local r = call(function() return pawn:K2_GetActorRotation() end)
    local turn = a.turn % 360 -- the same turn, at most half a round either way (450 is 90, 270 is -90)
    if turn > 180 then turn = turn - 360 end
    local yaw = (call(function() return r.Yaw end) or 0) + turn
    local pitch, roll = 0, 0
    if body then pitch, roll = call(function() return r.Pitch end) or 0, call(function() return r.Roll end) or 0 end
    for i, extra in ipairs(EXTRA) do
        local x, y, z = a.x + g.fx * extra, a.y + g.fy * extra, a.z + (body and vehicle.LIFT or 0)
        local rot = { Pitch = pitch, Yaw = yaw, Roll = roll }
        local ok
        if body then
            local px, py, pz = travel.pivot({ x = x, y = y, z = z, turn = a.turn }, body.ox, body.oy, body.oz)
            ok = vehicle.carry(pawn, { X = px, Y = py, Z = pz }, rot)
        else
            ok = call(function() return pawn:K2_TeleportTo({ X = x, Y = y, Z = z }, rot) end) == true
        end
        if ok then
            local cr = call(function() return pc:GetControlRotation() end)
            if cr then call(function() pc:SetControlRotation({ Pitch = cr.Pitch, Yaw = cr.Yaw + turn, Roll = cr.Roll }) end) end
            return true, i, { x = x, y = y, z = z }
        end
    end
    return false
end

-- What a trip costs this traveller: the number and what it carries, or nil and a sentence. A player on foot pays N.COST.player; a vehicle its
-- own price, a Carrier also the price of everything hanging from it (found now, at the crossing, not at every poll).
local function price(pawn, info)
    if not info.vehicle then return N.trip('player'), {} end
    local loads, kinds = {}, {}
    if info.kind == 'carrier' then loads = vehicle.loads(pawn) end
    for _, l in ipairs(loads) do
        local k = N.kind(l.names)
        if not k then return nil, string.format('%s cannot be carried through a portal', l.names[1] or 'this vehicle') end
        kinds[#kinds + 1] = k
    end
    return N.trip(info.kind, kinds), loads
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

-- What the player's pawn is: { vehicle = false, kind = 'player' }, or a vehicle with the kind its price is known by (nil: a drone, a harvester...
-- the portal does not move it; said in the log once per class).
local function classify(pawn, character, told)
    if vehicle.is(pawn) then
        local names = vehicle.names(pawn)
        local kind = N.kind(names)
        if kind then
            log(string.format('driving %s: a portal takes it as a %s (%d Spice Residue)', names[1] or '?', kind, N.COST[kind] or 0))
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
-- o.take(portal, amount) -> how many were taken and why not (all), o.say(text) shows the player a line, o.log(text).
function T.start(o)
    if o and o.log then log = o.log end
    local state, prev, said, told = {}, nil, {}, {}
    local who, info, pending -- the pawn being followed (its address), what it is, and the speed still to turn after a vehicle's move
    LoopInGameThreadWithDelay(TICK_MS, function()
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
                if not info.sized then info.sized = true log(string.format('its body: %s, half-size %.0f cm', body.source, body.radius)) end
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
        if pending and now >= pending.at then
            local want = pending
            pending = nil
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
        if not last then return end
        local trip = travel.step(portals, last, cur, state, now, body and travel.out(body.radius) or nil)
        if not trip then
            -- walking or driving into a red shield: say why it does not work
            local red = travel.refused(portals, last, cur, said, now)
            if red then
                local text = N.refusal(portals, red, price(pawn, info) or N.COST[info.kind])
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
        local before = info.vehicle and vehicle.velocity(pawn)
        local ok, which, at = move(pc, pawn, trip, body)
        if ok then
            travel.arrived(state, trip, now)
            local paid = {}
            for _, t in ipairs(take) do
                local removed, why = o.take(t.portal, t.amount)
                paid[#paid + 1] = string.format('%d from %s%s', removed or 0, N.title(t.portal), (removed or 0) < t.amount and (' (' .. tostring(why) .. ')') or '')
            end
            prev = at
            local turn = trip.arrival.turn % 360
            if turn > 180 then turn = turn - 360 end
            log(string.format('%s -> %s: crossed %.0f cm from the middle, %.0f cm up, going %s; came out %.0f, %.0f, %.0f on the front, turned %.0f degrees%s%s',
                N.title(trip.from), N.title(trip.to), trip.cross.across, trip.cross.up, trip.cross.dir > 0 and 'out of the front' or 'in at the front', at.x, at.y, at.z,
                turn, which > 1 and (' (the exact spot was refused: spot ' .. which .. ')') or '',
                info.vehicle and ('; ' .. (info.names[1] or '?') .. ' as a ' .. info.kind) or ''))
            log(string.format('%d Spice Residue for the trip: %s', cost, table.concat(paid, ', ')))
            for _, l in ipairs(info.vehicle and loads or {}) do
                local p = call(function() return l.actor:K2_GetActorLocation() end)
                local x, y, z = p and call(function() return p.X end), p and call(function() return p.Y end), p and call(function() return p.Z end)
                log(string.format('carrying %s: now at %s', l.names[1] or '?', type(x) == 'number' and string.format('%.0f, %.0f, %.0f', x, y, z) or 'a place that cannot be read'))
            end
            if before and before.x ^ 2 + before.y ^ 2 > travel.SPEED ^ 2 then
                local wx, wy = travel.rotate(before.x, before.y, trip.arrival.turn)
                pending = { at = now + 0.1, before = before, want = { x = wx, y = wy, z = before.z } }
            end
        else
            log(string.format('%s -> %s: the way out is blocked, nobody moved', N.title(trip.from), N.title(trip.to)))
            travel.arrived(state, { to = trip.from }, now) -- not again at once
        end
    end)
end

return T
