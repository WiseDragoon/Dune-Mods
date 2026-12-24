-- Keeps what has just arrived at a portal where it came out until the ground there is loaded.
--
-- The game loads the terrain round a player who is suddenly far away in a few moments, and until then it has no collision: a vehicle or a player falls
-- through it (the user, 2026-12-23: the tank fell 50 m under the Garage, whose front is half floor and half terrain). Placed buildings are always
-- there. The game does the same for its own NPCs ("started Falling on unloaded terrain - freezing until streamed in", in the exe).
--
-- How: H.arrived looks straight down at nine spots under and round the arrival. When one has no ground, what arrived is held: a vehicle is teleported to its
-- place every frame (the Elevator's way, still to 0.01 cm: MODDING-NOTES "Vehicles: physics, sleep, moving them"), a character on foot has its movement
-- switched off (ImprovedMovement's way). It is let go once every spot has had ground for SETTLE seconds, or after a time limit.
-- Terrain can lie over terrain: under the Garage there is solid ground 50 m down. The first hold in the game (2026-12-24) saw terrain at every spot after 5 s and
-- let the tank go, and it fell 27 m in the next 2 s. How deep that terrain was is not in its log, so this is the likely reason, not a proven one; with the rule below
-- the same portal was held 8 to 9 s and the user stood on the ground (2026-12-24). So terrain far
-- under the traveller itself is not taken for its ground, and what was let go is watched for a moment: once it is far down with something solid over it, it has
-- fallen through, and it is put back where it came out and held again.
-- Nobody can get into a vehicle while it is held (MODDING-NOTES, "Seats"): interworld.lua waits for H.busy().
--
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes UE4SS; pcall cannot catch it).
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local vehicle = dofile(ROOT .. '/Scripts/vehicle.lua')
local trace = dofile(ROOT .. '/Scripts/trace.lua')

local H = {}
H.WIDER = 500      -- cm: the outer spots are this much further out than the traveller's own size (it drives on when it is let go)
H.OVER = 300       -- cm: the look down starts this far over the traveller's middle...
H.OVER_WIDE = 1500 -- ...and at the outer spots this far (the ground may rise there)
H.DEPTH = 50000    -- cm: how far down the terrain is looked for (a portal may stand on a cliff)
H.NEAR = 300       -- cm: anything solid down to this far under the portal's floor is ground to stand on
H.FAR = 1000       -- cm: terrain further down than this right under the traveller is not the ground it stands on; a traveller this far down has fallen through
H.CHECK = 0.1      -- s: the ground is looked at this often
H.SETTLE = 0.3     -- s: every spot has ground for this long before the traveller is let go...
H.SETTLE_AGAIN = 2 -- ...and this long once it has fallen through
H.WATCH = 3        -- s: how long it is watched after it was let go (up to LONGEST after it arrived when the ground had not come)
H.PUT_BACK = 3     -- it is put back at most this many times
H.LONGEST = 20     -- s: a spot with nothing under it is waited for this long
H.LONGEST_DEEP = 6 -- s: spots with only something deep under them are waited for this long (a cliff or a rock the portal stands over, or what is under terrain that is not loaded yet)
H.TELL = 1         -- s: a hold longer than this is said on the screen
local STATICS = '/Script/Engine.Default__GameplayStatics'
local NONE, FALLING = 0, 3 -- EMovementMode

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function controller() return call(function() return FindFirstOf('PlayerController') end) end
local function seconds()
    local pc = controller()
    local statics = valid(pc) and call(function() return StaticFindObject(STATICS) end)
    return valid(statics) and call(function() return statics:GetRealTimeSeconds(pc) end) or os.clock()
end

local log = function(text) print('[Portals] ' .. text .. '\n') end
local say = function() return false end
-- What came out last, while it is held and then watched: { list = { { actor, pose, vehicle, left } }, actors, place, title, since, checkAt, solidSince, deepSince,
-- refused, told, falls (how often it was put back), watchUntil (it is not held any more, only watched), handle }
local held

-- What is under a place: { none, deep, spots, text (for the log) }, the number of spots with nothing under them and with only something deep, or nil when the
-- game cannot be asked. Deep is anything but terrain more than NEAR under the portal's floor, and terrain more than FAR under it at the five spots under the
-- traveller itself (further out it may be a slope or a cliff). A placed building piece further down is a lower floor of the base once the terrain shows at another
-- spot (the Garage has one 4 m down among five spots of terrain, and was held for nothing, 2026-12-23); with no terrain anywhere it may be under terrain still to
-- come. `place` is { x, y, z (the traveller's middle), radius, floor (the portal's floor, z) }; `ignore` are the actors that arrived.
function H.ground(world, place, ignore)
    local found = { none = 0, deep = 0, spots = 0 }
    local terrain, lowerFloors = 0, 0
    local kinds, order = {}, {}
    local function look(dx, dy, over, under)
        local x, y = place.x + dx, place.y + dy
        local hit = trace.line(world, { x = x, y = y, z = place.z + over }, { x = x, y = y, z = place.floor - H.DEPTH }, ignore)
        if hit == nil then return false end
        local name, down = 'nothing', nil
        if hit then
            local z = call(function() return hit.ImpactPoint.Z end)
            local depth = type(z) == 'number' and place.floor - z or 0
            name = trace.name(hit)
            if depth > H.NEAR then down = depth / 100 end
            if name:find('Landscape', 1, true) then -- LandscapeStreamingProxy
                terrain = terrain + 1
                if under and depth > H.FAR then found.deep = found.deep + 1 end
            elseif down then
                if name:find('DuneBuildingBase', 1, true) then lowerFloors = lowerFloors + 1 else found.deep = found.deep + 1 end
            end
        else
            found.none = found.none + 1
        end
        found.spots = found.spots + 1
        local key = name .. (down and ' down' or '')
        local k = kinds[key]
        if not k then k = { name = name, count = 0, from = down, to = down } kinds[key] = k order[#order + 1] = k end
        k.count = k.count + 1
        if down then k.from, k.to = math.min(k.from, down), math.max(k.to, down) end
        return true
    end
    if not look(0, 0, H.OVER, true) then return nil end
    for _, ring in ipairs({ { place.radius, H.OVER, true }, { place.radius + H.WIDER, H.OVER_WIDE, false } }) do
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            if not look(d[1] * ring[1], d[2] * ring[1], ring[2], ring[3]) then return nil end
        end
    end
    if terrain == 0 then found.deep = found.deep + lowerFloors end
    for i, k in ipairs(order) do
        local from, to = k.from and string.format('%.0f', k.from), k.to and string.format('%.0f', k.to)
        order[i] = k.count .. ' ' .. k.name .. (from and string.format(' %s m down', from == to and from or from .. ' to ' .. to) or '')
    end
    found.text = table.concat(order, ', ')
    return found
end

-- Whether what H.ground found is the ground, loaded at every spot (or the game cannot be asked).
local function solid(g) return not g or (g.none == 0 and g.deep == 0) end

-- Whether the ground round a place (H.ground) is loaded.
function H.loaded(world, place, ignore) return solid(H.ground(world, place, ignore)) end

local function movement(character)
    local move = valid(character) and call(function() return character.CharacterMovement end)
    return valid(move) and move or nil
end

-- The player's own pawn: his vehicle once he sits in one.
local function isPawn(actor)
    local pc = controller()
    local pawn = valid(pc) and call(function() return pc:K2_GetPawn() end)
    return valid(pawn) and valid(actor) and pawn:GetAddress() == actor:GetAddress()
end

local function spot(pose) return { X = pose.x, Y = pose.y, Z = pose.z }, { Pitch = pose.pitch, Yaw = pose.yaw, Roll = pose.roll } end

-- Keeps everything that is held in its place for this frame.
local function keep()
    for _, e in ipairs(held.list) do
        if valid(e.actor) and not e.left then
            if e.vehicle then
                if e.pose and not vehicle.carry(e.actor, spot(e.pose)) then held.refused = held.refused + 1 end
            else
                local move = movement(e.actor)
                if move and call(function() return move.MovementMode end) ~= NONE then call(function() move:SetMovementMode(NONE, 0) end) end
            end
        end
    end
end

-- Forgets what came out: it is neither held nor watched any more. Called when the map is left too: nothing of it is touched again.
function H.forget()
    if held and held.handle then pcall(CancelDelayedAction, held.handle) end
    held = nil
end

-- Lets everything go. A character falls the last bit to the ground (the game lands it), unless the player has left it for a vehicle.
local function release()
    for _, e in ipairs(held.list) do
        local move = not e.vehicle and not e.left and isPawn(e.actor) and movement(e.actor)
        if move then call(function() move:SetMovementMode(FALLING, 0) end) end
    end
end

-- True when something solid lies over a point that is under the portal's floor: whatever is there is inside the ground.
local function covered(world, at)
    local from = { x = at.x, y = at.y, z = held.place.floor + H.OVER }
    return trace.line(world, from, { x = at.x, y = at.y, z = at.z + H.OVER }, held.actors) and true or false
end

-- One look at what was let go: what has fallen through the ground where it came out is put back and held again, with all that is still there.
local function watch(world, now)
    local place, there, fallen = held.place, {}, nil
    for _, e in ipairs(held.list) do
        -- a character that has got into a vehicle is where the vehicle is
        local at = e.pose and valid(e.actor) and (e.vehicle or isPawn(e.actor)) and vehicle.pose(e.actor)
        if at and (at.x - e.pose.x) ^ 2 + (at.y - e.pose.y) ^ 2 <= (place.radius + H.WIDER) ^ 2 then
            there[e] = true
            if at.z < place.floor - H.FAR and covered(world, at) then fallen = math.max(fallen or 0, (place.floor - at.z) / 100) end
        end
    end
    if not fallen then
        if now >= held.watchUntil then H.forget() end
        return
    end
    if held.falls >= H.PUT_BACK then
        log(string.format('%s: fell through the ground again, %.0f m down: put back %d times already, left there', held.title, fallen, held.falls))
        return H.forget()
    end
    log(string.format('%s: fell through the ground, %.0f m down: put back and held again', held.title, fallen))
    say(held.title .. ': put back, waiting for the ground to load')
    held.falls, held.since, held.told, held.watchUntil, held.solidSince, held.deepSince = held.falls + 1, now, true, nil, nil, nil
    for _, e in ipairs(held.list) do
        e.left = not there[e]
        if there[e] and not e.vehicle then call(function() e.actor:K2_TeleportTo(spot(e.pose)) end) end
    end
    keep()
end

-- One frame of the hold, or of the watch after it.
local function step()
    local world
    for _, e in ipairs(held.list) do if valid(e.actor) then world = e.actor break end end
    if not world then return H.forget() end -- the map was left
    if not held.watchUntil then keep() end
    local now = seconds()
    if now < held.checkAt then return end
    held.checkAt = now + H.CHECK
    if held.watchUntil then return watch(world, now) end
    local waited = now - held.since
    local g = H.ground(world, held.place, held.actors)
    local there = solid(g)
    held.solidSince = there and (held.solidSince or now) or nil
    held.deepSince = not there and g.none == 0 and (held.deepSince or now) or nil
    local over = waited >= H.LONGEST or (held.deepSince and held.falls == 0 and now - held.deepSince >= H.LONGEST_DEEP)
    if over or (there and now - held.solidSince >= (held.falls > 0 and H.SETTLE_AGAIN or H.SETTLE)) then
        log(string.format('%s: %s after %.1f s (under it: %s)%s', held.title, there and 'the ground is there, let go' or 'the ground did not load, let go', waited,
            g and g.text or 'the game does not say', held.refused > 0 and string.format('; %d moves refused', held.refused) or ''))
        release()
        held.watchUntil = math.max(now + H.WATCH, there and 0 or held.since + H.LONGEST)
    elseif not held.told and waited >= H.TELL then
        held.told = true
        say(held.title .. ': waiting for the ground to load')
    end
end

-- The travellers `actors` (vehicles, a character on foot) have just come out at `place` (H.ground) of the portal `title`. They are held when the ground is not
-- there yet, and watched for a moment either way. True when they are held.
function H.arrived(actors, place, title)
    if H.busy() then release() end
    H.forget()
    local g = H.ground(actors[1], place, actors)
    if not g then
        log(title .. ': not held, the game does not say what is under it')
        return false
    end
    local there = solid(g)
    local now = seconds()
    held = { list = {}, actors = actors, place = place, title = title, since = now, checkAt = now + H.CHECK, refused = 0, falls = 0, watchUntil = there and now + H.WATCH or nil }
    for _, actor in ipairs(actors) do
        held.list[#held.list + 1] = { actor = actor, pose = vehicle.pose(actor), vehicle = vehicle.is(actor) }
    end
    if there then
        log(string.format('%s: not held, the ground is there (under it: %s)', title, g.text))
    else
        log(string.format('%s: the ground is not loaded yet (under it: %s): held until it is', title, g.text))
        keep()
    end
    held.handle = LoopInGameThreadWithDelay(1, function()
        if not held then return end
        local ok, err = pcall(step)
        if not ok then
            log('error in the hold: ' .. tostring(err))
            if H.busy() then release() end
            H.forget()
        end
    end)
    return not there
end

function H.busy() return held ~= nil and held.watchUntil == nil end

-- o.log(text), o.say(text).
function H.start(o)
    log, say = o.log or log, o.say or say
end

return H
