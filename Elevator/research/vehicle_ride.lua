-- Vehicles on a moving car: the DevBridge harness behind Elevator 0.11.0 (run in game 2026-12-02 on the user's 2x2
-- car, with the user's sandbike on it). It drives a car's tiles itself, so the Elevator mod must not ride that car
-- meanwhile (its own state is untouched: the tiles end where they started), and records every frame.
--   tools/bridge.sh Elevator/research/vehicle_ride.lua                      install (and find the car and vehicle)
--   tools/bridge.sh -e 'return S.ride({ {dz=766,dur=1.532}, {dz=0,dur=2}, {dz=-766,dur=1.532}, {dz=0,dur=2} })'
--   tools/bridge.sh -e 'return S.ride({ ... }, { hooks = S.carry })'      the same, the vehicle carried as 0.11.0 does
--   tools/bridge.sh -e 'return S.dump(4)'                                 every 4th frame of the last ride
-- A segment moves the car dz cm in dur s with the mod's smooth start and stop (766 cm in 1.532 s is Garage to
-- Workshop at 500 cm/s, 2302 in 4.604 Garage to Rooftop). `rel` in the dump is the vehicle's height over the car minus
-- what it was at the start.
--
-- Findings (MODDING-NOTES, "Vehicles"):
-- - No help: a ride up 100 cm in 0.51 s and down again (2.3 g, as a short ride at 500 cm/s): the awake sandbike lagged
--   38 cm on the way down, then hit the floor (-23 cm into its suspension, +7.6 rebound). An asleep one stays put.
-- - S.carry (TeleportTo by the car's step, every frame): within 0.01 cm on full Garage-Rooftop rides, asleep (703
--   teleports, 0 refused), awake (it fell asleep on the way: no effect), driven (983, with the driver's collision off
--   for each call), and with the driver getting out on the way.
-- - Impulses instead (AddImpulse(dv / 0.05, true, true) every frame, the car's speed fed to a driven vehicle): 12 cm
--   off on the short sharp test, 1.8 m off on the full rides. Not used.
-- - S.catch: out of the bike on the way up, the game put the player 111-117 cm under the floor (the exit spot of
--   0.2 s before); caught once and put back on the car.

local function find(path)
    if not path then return nil end
    local o = StaticFindObject(path)
    if valid(o) then return o end
    return nil
end
S.find = find

local function ease(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    return t * t * (3 - 2 * t)
end

-- The car: its moving tile (the one not attached to another; the user's 2x2 wore Observer Floor) and where it rests.
-- The vehicle: the player's pawn when seated in one, else the nearest vehicle to the tile. Set S.car's middle, yaw and
-- half side for S.catch (the Elevator log's "2x2 car at X Y Z" line gives the middle; yaw is its building's).
S.mesh = S.mesh or 'SM_MTX_Env_PB_Choam_TwitchReward_Floor'
S.car = S.car or { x = 128132, y = 53487, yaw = 170, half = 512, surface = 1.914 } -- surface: walk surface over the pivot
for _, a in ipairs(FindAllOf('StaticMeshActor') or {}) do
    local c = valid(a) and a.StaticMeshComponent
    local m = c and valid(c) and c.Mobility == 2 and c.StaticMesh
    if m and valid(m) and m:GetFName():ToString() == S.mesh and not valid(a:GetAttachParentActor()) then
        local l = a:K2_GetActorLocation()
        S.tile, S.tile0 = full(a):match('^%S+ (.+)$'), { X = l.X, Y = l.Y, Z = l.Z }
    end
end
local pawn = FindFirstOf('PlayerController'):K2_GetPawn()
if not (valid(pawn) and pawn:IsA(StaticFindObject('/Script/DuneSandbox.DuneVehicle'))) then
    local best, bestD = nil, math.huge
    for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
        if valid(v) and not v:GetFName():ToString():find('^Default__') and S.tile0 then
            local l = v:K2_GetActorLocation()
            local d = (l.X - S.tile0.X) ^ 2 + (l.Y - S.tile0.Y) ^ 2 + (l.Z - S.tile0.Z) ^ 2
            if d < bestD then best, bestD = v, d end
        end
    end
    pawn = best
end
S.veh = valid(pawn) and full(pawn):match('^%S+ (.+)$') or nil

local function setTileZ(z)
    local t = find(S.tile)
    if t then t:K2_SetActorLocation({ X = S.tile0.X, Y = S.tile0.Y, Z = z }, false, {}, false) end
    return t
end

function S.restore()
    if S.rideHandle then pcall(CancelDelayedAction, S.rideHandle) S.rideHandle = nil end
    setTileZ(S.tile0.Z)
    return 'tile back at ' .. S.tile0.Z
end

local function sample(v)
    local r = {}
    pcall(function()
        local l = v:K2_GetActorLocation()
        r.vz, r.velz = l.Z, v:GetVelocity().Z
        r.awake, r.keep = v.m_bIsImmediatePhysicsAwake, v.m_KeepImmediatePhysicsAwake
    end)
    pcall(function() r.wheels = v:GetNumWheelsOnTheGround() end)
    return r
end

-- segments: { { dz = cm from where the last one ended, dur = s }, ... }; opts.hooks: { start(ctx), frame(ctx, z, dz) }
-- (pcall'ed); opts.vehs: paths sampled every frame (default the vehicle). The tile always ends where it started.
function S.ride(segments, opts)
    opts = opts or {}
    if S.rideHandle then return 'a ride is running' end
    local hooks = opts.hooks or {}
    local ctx = { vehs = opts.vehs or { S.veh }, data = {} }
    S.ctx = ctx
    local plan, z, t0 = {}, S.tile0.Z, 0
    for _, s in ipairs(segments) do
        plan[#plan + 1] = { t0 = t0, t1 = t0 + s.dur, z0 = z, z1 = z + s.dz }
        t0, z = t0 + s.dur, z + s.dz
    end
    ctx.plan, S.rec = plan, {}
    local total, started, lastZ, done = t0, os.clock(), S.tile0.Z, false
    if hooks.start then pcall(hooks.start, ctx) end
    S.rideHandle = LoopInGameThreadWithDelay(1, function()
        if done then return end
        local ok, err = pcall(function()
            local t = os.clock() - started
            ctx.t = t
            local zt = plan[#plan].z1
            for _, p in ipairs(plan) do
                if t < p.t1 then zt = p.z0 + (p.z1 - p.z0) * ease((t - p.t0) / (p.t1 - p.t0)) break end
            end
            setTileZ(zt)
            local dz = zt - lastZ
            lastZ = zt
            if hooks.frame then hooks.frame(ctx, zt, dz) end
            local row = { t = t, tz = zt }
            for i, path in ipairs(ctx.vehs) do local v = find(path) row[i] = v and sample(v) or {} end
            S.rec[#S.rec + 1] = row
            if t >= total then done = true end
        end)
        if not ok then S.rec.err, done = tostring(err), true end
        if done then
            setTileZ(S.tile0.Z)
            pcall(CancelDelayedAction, S.rideHandle)
            S.rideHandle = nil
        end
    end)
    return string.format('ride started: %d segments, %.1f s', #plan, total)
end

function S.dump(step, i)
    step, i = step or 1, i or 1
    local rec = S.rec or {}
    local out = { string.format('%d frames%s', #rec, rec.err and (' ERR ' .. rec.err) or '') }
    local base = rec[1] and rec[1][i] and rec[1][i].vz and (rec[1][i].vz - rec[1].tz) or 0
    for k, row in ipairs(rec) do
        if (k - 1) % step == 0 or k == #rec then
            local r = row[i] or {}
            out[#out + 1] = string.format('%6.3f car %8.2f veh %8.2f rel %+7.2f velz %+8.1f awake %s keep %s wheels %s',
                row.t, row.tz, r.vz or 0, (r.vz or 0) - row.tz - base, r.velz or 0, tostring(r.awake), tostring(r.keep),
                tostring(r.wheels))
        end
    end
    return table.concat(out, '\n')
end

-- 0.11.0's carry: the first sampled vehicle teleported by the car's step, its seated characters' collision off for it.
local function carryFrame(ctx, zt, dz)
    if dz == 0 then return end
    local v = find(ctx.vehs[1])
    if not v then return end
    local seated = {}
    for _, c in ipairs(v:GetSeatedCharacters() or {}) do
        if not valid(c) then c = c:get() end
        if valid(c) and c:GetActorEnableCollision() then seated[#seated + 1] = c end
    end
    for _, c in ipairs(seated) do c:SetActorEnableCollision(false) end
    local ok, moved = pcall(function()
        local l, r = v:K2_GetActorLocation(), v:K2_GetActorRotation()
        return v:K2_TeleportTo({ X = l.X, Y = l.Y, Z = l.Z + dz }, { Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll })
    end)
    for _, c in ipairs(seated) do c:SetActorEnableCollision(true) end
    ctx.data.calls = (ctx.data.calls or 0) + 1
    if not (ok and moved) then ctx.data.refused = (ctx.data.refused or 0) + 1 end
end
S.carry = { frame = carryFrame }

-- 0.11.0's catch, with the carry: a player on foot in the car's square, feet more than 30 cm + two frames of travel
-- (and at most 400 cm) under its floor, is put back on it.
S.catch = { frame = function(ctx, zt, dz)
    carryFrame(ctx, zt, dz)
    local p = FindFirstOf('PlayerController'):K2_GetPawn()
    local cap = valid(p) and p.CapsuleComponent
    if not (cap and valid(cap)) then return end
    local half, l = cap:GetScaledCapsuleHalfHeight(), p:K2_GetActorLocation()
    local r = math.rad(S.car.yaw)
    local dx, dy = l.X - S.car.x, l.Y - S.car.y
    local inside = math.abs(dx * math.cos(r) + dy * math.sin(r)) <= S.car.half
        and math.abs(-dx * math.sin(r) + dy * math.cos(r)) <= S.car.half
    local floor = zt + S.car.surface
    local below = floor - (l.Z - half)
    if inside and below > 30 + 2 * math.abs(dz) and below <= 400 then
        local rot = p:K2_GetActorRotation()
        p:K2_TeleportTo({ X = l.X, Y = l.Y, Z = floor + half + 1 }, { Pitch = rot.Pitch, Yaw = rot.Yaw, Roll = rot.Roll })
        ctx.data.caught = string.format('%s %.2f s: %.0f cm', ctx.data.caught or '', ctx.t, below)
    end
end }

return string.format('installed: car tile %s at %s, vehicle %s', tostring(S.tile), tostring(S.tile0 and S.tile0.Z), tostring(S.veh))
