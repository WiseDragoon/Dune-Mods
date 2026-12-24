-- A vehicle the player drives, as the teleport needs it: what it is, how big, what it carries, and the move itself. The game calls only
-- (the decisions are travel.lua / network.lua, tests/world_test.lua has a fake vehicle). Vehicles run on the game's own physics, so they
-- are moved the way the Elevator moves them (MODDING-NOTES "Vehicles: physics, sleep, moving them"): K2_TeleportTo moves the body and its
-- simulation, and it refuses a vehicle someone sits in unless the seated characters' collision is off for the call.
--
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes UE4SS; pcall cannot catch it).
local V = {}

V.CLASS = '/Script/DuneSandbox.DuneVehicle'
V.FALLBACK = 300 -- cm: the size taken for a vehicle whose bounds cannot be read
V.LIFT = 15      -- cm: a vehicle comes out this much higher than it went in (its suspension settles it; a body in the floor is refused)
V.ASIDE = 100    -- cm: how far from the asked place the game may put a traveller (a vehicle: more, see V.teleport)
V.PUSH = 20      -- AddImpulse(dv * 20, true, true) changes the velocity by dv (the game's step is 0.05 s: MODDING-NOTES, Elevator research)

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

-- True when the pawn is a vehicle (a DuneVehicle).
function V.is(pawn)
    local class = call(function() return StaticFindObject(V.CLASS) end)
    return valid(class) and valid(pawn) and call(function() return pawn:IsA(class) end) == true
end

-- The class names of an actor, nearest first: BP_Sandbike_CHOAM_C, BP_SandbikeBase_C, DuneSandbikeVehicle...
function V.names(actor)
    local list = {}
    local c = call(function() return actor:GetClass() end)
    for _ = 1, 12 do
        if not valid(c) then break end
        local n = call(function() return c:GetFName():ToString() end)
        if type(n) == 'string' then list[#list + 1] = n end
        c = call(function() return c:GetSuperStruct() end)
    end
    return list
end

local withChildArg -- which form of GetActorBounds the game took (nil until one did): the call is made at every poll
local function number(t, k) local v = t and call(function() return t[k] end) return type(v) == 'number' and v or nil end

-- A vehicle's body: the middle of its colliding parts (cx, cy, cz), its pivot's offset from that middle (ox, oy, oz), its largest horizontal
-- half-extent (radius) and its half-height (ez). `source` is 'bounds' or 'fallback' (the bounds could not be read: the pivot is the middle and the radius V.FALLBACK).
-- Nil when the vehicle's place cannot be read.
function V.body(pawn)
    local l = call(function() return pawn:K2_GetActorLocation() end)
    local px, py, pz = number(l, 'X'), number(l, 'Y'), number(l, 'Z')
    if not (px and py and pz) then return nil end
    for _, withChild in ipairs(withChildArg ~= nil and { withChildArg } or { false, true }) do -- the game's signature has a fourth parameter in some builds
        local origin, extent = {}, {}
        local ok = call(function()
            if withChild then pawn:GetActorBounds(true, origin, extent, false) else pawn:GetActorBounds(true, origin, extent) end
            return true
        end)
        local cx, cy, cz = number(origin, 'X'), number(origin, 'Y'), number(origin, 'Z')
        local ex, ey, ez = number(extent, 'X'), number(extent, 'Y'), number(extent, 'Z')
        if ok and cx and cy and cz and ex and ey and ez then
            withChildArg = withChild
            return { cx = cx, cy = cy, cz = cz, ox = px - cx, oy = py - cy, oz = pz - cz, radius = math.max(ex, ey), ez = ez, source = 'bounds' }
        end
    end
    return { cx = px, cy = py, cz = pz, ox = 0, oy = 0, oz = 0, radius = V.FALLBACK, ez = 0, source = 'fallback' }
end

-- The vehicles a Carrier holds: every vehicle whose harness parent is `pawn` ({ actor, names } each). The harness is a real attachment, so
-- moving the Carrier moves them (PLAN, "Probe 6").
function V.loads(pawn)
    local list = {}
    local me = call(function() return pawn:GetAddress() end)
    for _, v in ipairs(call(function() return FindAllOf('DuneVehicle') end) or {}) do
        if valid(v) and call(function() return v:GetFName():ToString():sub(1, 9) end) ~= 'Default__' then
            local parent = call(function() return v.m_HarnessParent end)
            if valid(parent) and call(function() return parent:GetAddress() end) == me then
                list[#list + 1] = { actor = v, names = V.names(v) }
            end
        end
    end
    return list
end

-- Where an actor's pivot is and how it is turned: { x, y, z, pitch, yaw, roll }, or nil.
function V.pose(actor)
    local l = call(function() return actor:K2_GetActorLocation() end)
    local r = call(function() return actor:K2_GetActorRotation() end)
    local x, y, z = number(l, 'X'), number(l, 'Y'), number(l, 'Z')
    local pitch, yaw, roll = number(r, 'Pitch'), number(r, 'Yaw'), number(r, 'Roll')
    if x and y and z and pitch and yaw and roll then return { x = x, y = y, z = z, pitch = pitch, yaw = yaw, roll = roll } end
end

-- What the game says about a vehicle's harness, as a sentence for the log: whether it is harnessed, to which vehicle, and what it is attached to.
function V.harness(actor)
    local function name(o) return valid(o) and call(function() return o:GetFName():ToString() end) or 'none' end
    local being = valid(actor) and call(function() return actor:IsBeingHarnessed() end)
    local parent = valid(actor) and call(function() return actor.m_HarnessParent end)
    local attach = valid(actor) and call(function() return actor:GetAttachParentActor() end)
    return string.format('being harnessed %s, harness parent %s, attached to %s', tostring(being), name(parent), name(attach))
end

-- The vehicle the Carrier's own cable component still lists as its child (name, or 'none'), or 'no cable component'. After a Carrier trip this was the stale field:
-- the load's own flags said it was free while the cable still named it (2026-12-11, probe 17).
function V.cableChild(carrier)
    if not valid(carrier) then return 'no cable component' end
    local cable = call(function() return carrier.BP_HarnessCableComponent end)
    if not valid(cable) then return 'no cable component' end
    local child = call(function() return cable.AttachedChildVehicle end)
    return valid(child) and call(function() return child:GetFName():ToString() end) or 'none'
end

V.ABILITIES = '/Script/DuneSandbox.Default__VehicleAbilitiesUtil'

-- The Carrier's harness key, the way the game's own input presses it (probe 44, 2026-12-12): SetWantsHarnessing(carrier, true) is the key going down,
-- (carrier, false) the key coming up, and the game grabs the vehicle under the Carrier when the key comes up (probe 50: UpdateHarness ->
-- TryAttachHarnessCables -> OnBeginAttachHarness; probe 52: a press, a second, a release, and the Scout was held 0.7 s later). A press alone does nothing.
-- True when the game took the call.
function V.harnessKey(carrier, down)
    local lib = call(function() return StaticFindObject(V.ABILITIES) end)
    if not (valid(lib) and valid(carrier)) then return false end
    return call(function() lib:SetWantsHarnessing(carrier, down == true) return true end) == true
end

-- True when `load` hangs from `carrier` now by the game's own flags: it is harnessed and its harness parent is the carrier.
function V.holds(carrier, load)
    if not (valid(carrier) and valid(load)) then return false end
    if call(function() return load:IsBeingHarnessed() end) ~= true then return false end
    local parent = call(function() return load.m_HarnessParent end)
    return valid(parent) and call(function() return parent:GetAddress() end) == call(function() return carrier:GetAddress() end)
end

-- { x, y, z } cm/s, or nil.
function V.velocity(pawn)
    local v = call(function() return pawn:GetVelocity() end)
    local x, y, z = number(v, 'X'), number(v, 'Y'), number(v, 'Z')
    if x and y and z then return { x = x, y = y, z = z } end
end

-- Whether an actor that was asked to `at` and is at `now` (V.pose) is there: at most ASIDE away, less than a player is wide and high, so never past a wall or a floor.
-- A vehicle may also be put up to its own half-height away, up or aside but not down: one that went in low, on a slope, is asked into the floor and the game lifts
-- it out (a tank by 1.9 m; it was called "no room" in 1.0.6). It is still on the same side of every floor then.
local function there(actor, at, now)
    local off = math.sqrt((now.x - at.X) ^ 2 + (now.y - at.Y) ^ 2 + (now.z - at.Z) ^ 2)
    if off <= V.ASIDE then return true end
    if now.z < at.Z - V.ASIDE or not V.is(actor) then return false end
    local body = V.body(actor)
    return body ~= nil and off <= body.ez
end

-- Moves an actor (a vehicle, a player on foot) to `at` ({ X, Y, Z }) turned to `rot` ({ Pitch, Yaw, Roll }). True when it is there. K2_TeleportTo is not enough to
-- know: where something stands it pushes the actor out by itself, to wherever that leads, and answers true. Walls the user had built in a portal's exit put his tank
-- 8 m under the floor (2026-12-24). An actor that ended up somewhere else goes back to where it was, the answer is false, and V.pushed says how far off it was.
function V.teleport(actor, at, rot)
    V.pushed = nil
    local before = V.pose(actor)
    if call(function() return actor:K2_TeleportTo(at, rot) end) ~= true then return false end
    local now = V.pose(actor)
    if not before or not now or there(actor, at, now) then return true end
    V.pushed = string.format('the game put it %.0f cm higher and %.0f cm aside', now.z - at.Z, math.sqrt((now.x - at.X) ^ 2 + (now.y - at.Y) ^ 2))
    call(function() actor:K2_TeleportTo({ X = before.x, Y = before.y, Z = before.z }, { Pitch = before.pitch, Yaw = before.yaw, Roll = before.roll }) end)
    return false
end

-- Moves the vehicle's pivot to `at` ({ X, Y, Z }) turned to `rot` ({ Pitch, Yaw, Roll }), body and simulation. The seated characters' collision is
-- off for the call and back on after, even when it is refused. True when it is there (V.teleport).
function V.carry(pawn, at, rot)
    local seated = {}
    for _, c in ipairs(call(function() return pawn:GetSeatedCharacters() end) or {}) do
        if not valid(c) then c = call(function() return c:get() end) end -- array elements may come wrapped
        if valid(c) and call(function() return c:GetActorEnableCollision() end) == true then seated[#seated + 1] = c end
    end
    for _, c in ipairs(seated) do call(function() c:SetActorEnableCollision(false) end) end
    local moved = V.teleport(pawn, at, rot)
    for _, c in ipairs(seated) do call(function() c:SetActorEnableCollision(true) end) end
    return moved
end

-- A flying vehicle (an Ornithopter) keeps its own control rotator, apart from the player controller's: it flies toward it, so a view turned only on the
-- controller turns back (probe 15, 2026-12-11: DuneFlyingVehicle:GetControlRotator / SetControlRotator). The rotator { Pitch, Yaw, Roll } or nil
-- (a vehicle with no such function, a bike).
function V.view(pawn)
    local r = call(function() return pawn:GetControlRotator() end)
    local pitch, yaw, roll = number(r, 'Pitch'), number(r, 'Yaw'), number(r, 'Roll')
    if pitch and yaw and roll then return { Pitch = pitch, Yaw = yaw, Roll = roll } end
end

-- Gives a flying vehicle a control rotator. True when the game took the call.
function V.setView(pawn, r)
    return call(function() pawn:SetControlRotator({ Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll }) return true end) == true
end

-- Changes the vehicle's velocity by dv ({ x, y, z } cm/s). True when the game took the call.
function V.push(pawn, dv)
    return call(function() pawn:AddImpulse({ X = dv.x * V.PUSH, Y = dv.y * V.PUSH, Z = dv.z * V.PUSH }, true, true) return true end) == true
end

return V
