-- Moving-platform ride test, run inside DevBridge: tools/bridge.sh Elevator/research/ride_test.lua
-- F9  places a test car in front of you: an Observer Floor tile with a CHOAM console on its far edge (spawned
--     StaticMeshActors, Movable, BlockAll collision; never saved). Pressed again, it moves the same car.
-- F10 rides it 4 m up in 4 s, waits 1.5 s, and back down. Stand on it first. Logs how well you follow it.
-- F11 hides it (K2_DestroyActor does nothing on actors spawned this way, so the car is hidden and reused).
-- Re-sending this chunk replaces the functions without registering the keys again.
local FLOOR = '/Game/DLC/MTX/Environment/PlayerBuilt/Choam/TwitchReward/Meshes/SM_MTX_Env_PB_Choam_TwitchReward_Floor.SM_MTX_Env_PB_Choam_TwitchReward_Floor'
local CONSOLE = '/Game/Dune/Environment/Props/Choam/Exchange_Console/Meshes/SM_Env_Prop_Choam_Exchange_Console.SM_Env_Prop_Choam_Exchange_Console'
local TOP = 3.66            -- the floor tile's walk surface above its pivot (mesh bounds)
local RISE, MOVE_S, HOLD_S = 400, 4.0, 1.5

local function asset(path)
    local m = StaticFindObject(path)
    if not valid(m) then m = LoadAsset(path) end
    return m
end
local function pathOf(o) return o:GetFullName():match('^%S+ (.+)$') end
local function find(p)
    if p == nil then return nil end
    local o = StaticFindObject(p)
    if valid(o) then return o end
end
local function player()
    local pc = FindFirstOf('PlayerController')
    local pawn = valid(pc) and pc:K2_GetPawn() or nil
    if valid(pawn) then return pc, pawn end
end
local function part(world, mesh, loc, yaw)
    local a = world:SpawnActor(StaticFindObject('/Script/Engine.StaticMeshActor'), loc, { Pitch = 0, Yaw = yaw, Roll = 0 })
    a.StaticMeshComponent:SetMobility(2) -- Movable
    a.StaticMeshComponent:SetStaticMesh(mesh)
    return a
end
local function ease(x) return x * x * (3 - 2 * x) end

function S.place()
    local pc, pawn = player()
    if not pc then return end
    local l = pawn:K2_GetActorLocation()
    local half = pawn.CapsuleComponent:GetScaledCapsuleHalfHeight()
    local yawDeg = pc:GetControlRotation().Yaw
    local yaw = math.rad(yawDeg)
    local d = 150 + 260 -- near edge 1.5 m in front of you
    local base = { X = l.X + d * math.cos(yaw), Y = l.Y + d * math.sin(yaw), Z = l.Z - half - TOP + 2 }
    local car, con = find(S.carPath), find(S.consolePath)
    if not car then
        local world = pawn:GetWorld()
        car = part(world, asset(FLOOR), base, yawDeg)
        con = part(world, asset(CONSOLE), base, yawDeg + 180)
        S.carPath, S.consolePath = pathOf(car), pathOf(con)
    end
    con:K2_DetachFromActor(1, 1, 1)
    car:K2_SetActorLocationAndRotation(base, { Pitch = 0, Yaw = yawDeg, Roll = 0 }, false, {}, true)
    con:K2_SetActorLocationAndRotation({ X = base.X + 200 * math.cos(yaw), Y = base.Y + 200 * math.sin(yaw), Z = base.Z + TOP },
        { Pitch = 0, Yaw = yawDeg + 180, Roll = 0 }, false, {}, true)
    for _, a in ipairs({ car, con }) do
        a.StaticMeshComponent:SetVisibility(true, true)
        a:SetActorEnableCollision(true)
    end
    con:K2_AttachToActor(car, NAME_None, 1, 1, 1, false) -- keep world transform; the console rides along
    log(string.format('ride test: car placed at %.0f %.0f %.0f (your feet %.0f)', base.X, base.Y, base.Z, l.Z - half))
end

function S.ride()
    local car = find(S.carPath)
    if not car or S.riding then return end
    S.riding = true
    local start = car:K2_GetActorLocation()
    local x0, y0, z0 = start.X, start.Y, start.Z
    local t0, last = os.clock(), os.clock()
    local st = { frames = 0, on = 0, lo = math.huge, hi = -math.huge, worst = 0 }
    local handle, done = nil, false
    handle = LoopInGameThreadWithDelay(1, function()
        if done then return end
        local now = os.clock()
        st.worst = math.max(st.worst, now - last)
        last = now
        local t = now - t0
        local z
        if t < MOVE_S then z = z0 + RISE * ease(t / MOVE_S)
        elseif t < MOVE_S + HOLD_S then z = z0 + RISE
        elseif t < 2 * MOVE_S + HOLD_S then z = z0 + RISE * (1 - ease((t - MOVE_S - HOLD_S) / MOVE_S))
        else z = z0 end
        local c = find(S.carPath)
        if c then c:K2_SetActorLocation({ X = x0, Y = y0, Z = z }, false, {}, false) end
        local _, pawn = player()
        if pawn then
            local p = pawn:K2_GetActorLocation()
            st.frames = st.frames + 1
            if (p.X - x0) ^ 2 + (p.Y - y0) ^ 2 < 250 ^ 2 then
                local rel = p.Z - z
                st.on = st.on + 1
                st.lo, st.hi = math.min(st.lo, rel), math.max(st.hi, rel)
            end
        end
        if t >= 2 * MOVE_S + HOLD_S then
            done = true
            S.riding = false
            pcall(CancelDelayedAction, handle)
            log(string.format('ride test done: %d frames, %d with you on the car, your height above it %.1f .. %.1f cm, worst frame %.0f ms',
                st.frames, st.on, st.on > 0 and st.lo or 0, st.on > 0 and st.hi or 0, st.worst * 1000))
        end
    end)
    log('ride test: riding up ' .. RISE .. ' cm')
end

function S.hide()
    for _, p in ipairs({ S.carPath, S.consolePath }) do
        local a = find(p)
        if a then
            a.StaticMeshComponent:SetVisibility(false, true)
            a:SetActorEnableCollision(false)
        end
    end
    log('ride test: car hidden')
end

if not S.rideKeys then
    S.rideKeys = true
    local function key(code, name)
        RegisterKeyBind(code, function()
            ExecuteInGameThread(function()
                local ok, err = pcall(S[name])
                if not ok then log('ride test ' .. name .. ' failed: ' .. tostring(err)) end
            end)
        end)
    end
    key(Key.F9, 'place')
    key(Key.F10, 'ride')
    key(Key.F11, 'hide')
end
return 'ride test ready: F9 place, F10 ride, F11 hide'
