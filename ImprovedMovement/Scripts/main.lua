-- Improved Movement (single-player), first piece: vaulting. A player running into a thin, chest-high obstacle with
-- floor behind it (vault.lua decides, from world.lua's traces) is carried over it along a short arc that stays close to
-- it, while our side vault clip plays; then the run goes on. Something too deep to go over it gets up onto, to run on
-- top: our second clip plays at its own pace, and the character is let go at the top of the arc and held to the speed
-- the clip shows until it ends. A sprint over a drop is let go the same way and falls. Higher than the chest and up to
-- about half a wall it is climbed, with our climb clip for a run or a sprint, to stand on top. While the mod carries it, the
-- character's movement is switched off and the capsule is placed each frame, without collision: the traces have already
-- found the room. Nothing is saved.
-- Crouch tapped twice rolls, and so does landing from a wall's height or more (roll.lua, rolling.lua); crouch pressed in
-- the air beside a wall kicks off it (wallkick.lua, wallkicking.lua).
--
-- A clip with root motion (the game's climbing one) would drag the character its own way, so the animation instance is
-- told to ignore root motion while a clip plays, and is put back after. No UObject is kept between frames except class objects.
--
-- RULE (from the Elevator): check valid(o) before using any object from a property or a lookup. UE4SS's own methods
-- on a null object crash the game, and pcall cannot catch that.
local TAG = '[ImprovedMovement] '
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local vault = dofile(ROOT .. '/Scripts/vault.lua')
local worldAt = dofile(ROOT .. '/Scripts/world.lua')
local roll = dofile(ROOT .. '/Scripts/roll.lua')
local rollingIn = dofile(ROOT .. '/Scripts/rolling.lua')
local crouchIn = dofile(ROOT .. '/Scripts/crouch.lua')
local wallkick = dofile(ROOT .. '/Scripts/wallkick.lua')
local wallkickingIn = dofile(ROOT .. '/Scripts/wallkicking.lua')

local PLAYER = '/Script/DuneSandbox.DunePlayerCharacter'
-- The clips: for each kind of vault the first that loads (ours: anim/build.py makes them, Paks/ carries them). `kind` =
-- what the clip is for; the game's climbing clip, last, stands in for any. length = the part of the clip a vault shows,
-- whatever time it takes; trigger = how long before the clip's end the fade-out starts (-1: the fade-out's own length, so
-- the run takes over as it ends; the side vault waits for the end, its hand is down that late).
local OURS = '/Game/ImprovedMovement/Animations/VaultClips/'
local CLIPS = {
    { folder = OURS, name = 'A_IM_Vault_Onto_LeftHand01', length = vault.ONTO_TIME, trigger = -1.0, kind = 'onto' },
    { folder = OURS, name = 'A_IM_Vault_Side_LeftHand01', length = 1.4, trigger = 0.0, kind = 'over', also = 'onto' },
    { folder = OURS, name = 'A_IM_Climb_HalfWall_Run_01', length = vault.CLIMBS.run.length, trigger = -1.0, kind = 'run' },
    { folder = OURS, name = 'A_IM_Climb_HalfWall_Spr_01', length = vault.CLIMBS.sprint.length, trigger = -1.0, kind = 'sprint' },
    { folder = '/Game/Dune/Animations/Humans/Common/NoWeapon/', name = 'A_Human_Climb_Mantle_Up_01', length = 0.75, trigger = -1.0 },
}
local SLOT = 'FullBody'
local BLEND_IN, BLEND_OUT = 0.1, 0.2
local NONE, WALKING, FALLING = 0, 1, 3  -- EMovementMode
local IGNORE_ROOT_MOTION = 1            -- ERootMotionMode
local REST_S = 0.3
local SETTLE_S = 0.1                    -- let go just above the top, the character may still be falling this long
local LONG_FRAME_S = 0.05               -- on top, a stutter counts no longer than this against the speed
local LOAD_S = 5                        -- the clips are asked for this often, so a move finds its own loaded
local SLOW_LOAD_S = 0.003               -- a load taking longer than this is logged: it may show as a stutter
local WHY_S = 2                         -- why something ahead is not vaulted is logged at most this often
local LOOK_S = 0.25                     -- the player controller is looked for this often when it is not there
local AHEAD = math.cos(math.rad(45))    -- the character must face, and be pushed, where it is going

local function log(text) print(TAG .. text .. '\n') end
local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function find(path)
    local o = call(function() return StaticFindObject(path) end)
    if valid(o) then return o end
end

local app = { on = true }
local S = { pcPath = nil, nextLook = 0, vault = nil, restUntil = 0, nextLoad = 0, nextMoves = 0, nextWhy = 0 }

local function controller(now)
    if S.pcPath then
        local pc = find(S.pcPath)
        if pc then return pc end
        S.pcPath = nil
    end
    if now < S.nextLook then return nil end
    S.nextLook = now + LOOK_S
    local pc = call(function() return FindFirstOf('DunePlayerController') end)
    if valid(pc) then
        S.pcPath = call(function() return pc:GetFullName():match('^%S+ (.+)$') end)
        return pc
    end
end

-- The player's character on foot: the pawn and its movement component.
local function player(now)
    local pc = controller(now)
    local pawn = pc and call(function() return pc.Pawn end)
    local class = find(PLAYER)
    if not valid(pawn) or not class or call(function() return pawn:IsA(class) end) ~= true then return nil end
    local move = call(function() return pawn.CharacterMovement end)
    if valid(move) then return pawn, move, pc end
end

local function animOf(pawn)
    local mesh = call(function() return pawn.Mesh end)
    local anim = valid(mesh) and call(function() return mesh:GetAnimInstance() end)
    if valid(anim) then return anim end
end

-- The clip's asset, loaded if need be. UE4SS's LoadAsset does not find a package that is not in the game's list, as
-- ours is not; the asset registry's helper does, and hands back a loaded one at little cost. A clip that did not load is
-- not tried again: looking for a missing one stalls the game for a moment.
local function load(c)
    local helpers = find('/Script/AssetRegistry.Default__AssetRegistryHelpers')
    if c.missing or not helpers then return end
    local before = os.clock()
    local asset = call(function()
        return helpers:GetAsset({ PackageName = FName((c.folder or OURS) .. c.name), AssetName = FName(c.name) })
    end)
    local took = os.clock() - before
    if took > SLOW_LOAD_S then log(string.format('clip loaded in %.0f ms', took * 1000)) end
    if valid(asset) then return asset end
    c.missing = true
    log('clip not found: ' .. c.name)
end

-- The clip a vault plays and what goes with it.
local function clip(kind)
    for _, c in ipairs(CLIPS) do
        if not c.kind or c.kind == kind or c.also == kind then
            local asset = load(c)
            if asset then return asset, c end
        end
    end
end

-- Plays `length` seconds of a clip in `duration` seconds (from `from` seconds into it), with root motion ignored. keep.rootMode holds the mode to put
-- back, set before anything can fail.
local function slot(pawn, keep, asset, length, duration, trigger, blendIn, from)
    local anim = animOf(pawn)
    if not anim then return end
    keep.rootMode = anim.RootMotionMode
    anim:SetRootMotionMode(IGNORE_ROOT_MOTION)
    anim:PlaySlotAnimationAsDynamicMontage(asset, FName(SLOT), blendIn or BLEND_IN, BLEND_OUT, length / duration, 1, trigger,
        from or 0.0)
end

-- Stops the clip slot() played for `keep` and puts root motion back.
local function unslot(pawn, keep)
    if keep.rootMode == nil then return end
    local anim = animOf(pawn)
    if anim then
        anim:StopSlotAnimation(BLEND_OUT, FName(SLOT))
        anim:SetRootMotionMode(keep.rootMode)
    end
    keep.rootMode = nil
end

-- The subsystem the game's input actions are read from and pressed through.
local function input()
    local sub = call(function() return FindFirstOf('DunePlayerInputSubsystem') end)
    if valid(sub) then return sub end
end

local env = { log = log, call = call, valid = valid, find = find, load = load, slot = slot, unslot = unslot, input = input,
    world = worldAt, roll = roll, kick = wallkick }
local rolling, kicking, crouched = rollingIn(env), wallkickingIn(env), crouchIn(env)

local function play(pawn, v)
    local asset, c = clip(v.kind)
    if not asset or not animOf(pawn) then log('no animation to play') return end
    log('clip: ' .. c.name)
    slot(pawn, v, asset, c.length, v.plan.duration, c.trigger)
end

local function place(pawn, v, t)
    local ahead, up = vault.at(v.plan, t)
    pawn:K2_SetActorLocation({ X = v.x + v.dx * ahead, Y = v.y + v.dy * ahead, Z = v.z + up }, false, {}, false)
end

-- Gives the character its movement back: running or, over a drop, falling at the speed it came with; up onto something,
-- at the speed the clip arrives with; at the end of a climb, standing.
local function release(move, v)
    move:SetMovementMode(v.plan.falls and FALLING or WALKING, 0)
    local speed = v.plan.climb and 0 or v.plan.onto and vault.pace(0) or v.speed
    move.Velocity = { X = v.dx * speed, Y = v.dy * speed, Z = 0 }
    v.released = true
end

-- Ends the vault: the movement comes back first (nothing after it may leave the character switched off), then the
-- animation.
local function finish(pawn, move, now)
    local v = S.vault
    S.vault, S.restUntil = nil, now + REST_S
    local mode = move.MovementMode
    local taken = not v.released and mode ~= NONE
    log(string.format('vault over after %.2f of %.2f s%s', now - v.at, v.plan.duration,
        taken and ': movement mode ' .. tostring(mode) .. ' had taken over' or ''))
    if v.top then
        local l = pawn:K2_GetActorLocation()
        log(string.format('on top: %.0f cm covered, the clip shows %.0f', math.sqrt((l.X - v.top.x) ^ 2 + (l.Y - v.top.y) ^ 2),
            v.top.shown))
    end
    if not v.released and not taken then release(move, v) end
    unslot(pawn, v)
end

-- Up on top the character is the game's again, only no faster than the clip: it can still steer and stop. Once it is
-- off its feet (run off the edge, or jumped) the clip is over.
local function hold(pawn, move, now, t)
    local v = S.vault
    if move.MovementMode ~= WALKING then
        if t > v.plan.letGo + SETTLE_S then return finish(pawn, move, now) end
        return
    end
    local velocity, pace = move.Velocity, vault.pace(t - v.plan.letGo)
    local passed = t - v.top.at
    v.top.shown, v.top.at = v.top.shown + pace * passed, t
    -- the game still adds this frame's push on top of what is set here, which feet on the ground would show as sliding
    local push = move:GetCurrentAcceleration()
    local cap = math.max(0, pace - math.sqrt(push.X ^ 2 + push.Y ^ 2) * math.min(passed, LONG_FRAME_S))
    local speed = math.sqrt(velocity.X ^ 2 + velocity.Y ^ 2)
    if speed > cap then
        move.Velocity = { X = velocity.X * cap / speed, Y = velocity.Y * cap / speed, Z = velocity.Z }
    end
end

-- A vault under way.
local function follow(pawn, move, now)
    local v = S.vault
    if pawn:GetAddress() ~= v.pawn then S.vault = nil return end -- another character now: nothing of the old one is left
    local t = now - v.at
    if v.released then -- on top or falling: the clip plays out
        if t >= v.plan.duration then return finish(pawn, move, now) end
        if v.plan.onto then hold(pawn, move, now, t) end
        return
    end
    if move.MovementMode ~= NONE then return finish(pawn, move, now) end -- something else took over
    local ending = v.plan.letGo or v.plan.duration
    if t < ending then return place(pawn, v, t) end
    call(function() place(pawn, v, ending) end) -- exactly there, however late the frame is
    if v.plan.letGo then
        release(move, v)
        if v.plan.onto then
            local l = pawn:K2_GetActorLocation()
            v.top = { x = l.X, y = l.Y, shown = 0, at = ending }
        end
        return
    end
    finish(pawn, move, now)
end

local function start(pawn, move, me, found, l, now)
    local w = math.rad(me.yaw)
    S.vault = { at = now, pawn = pawn:GetAddress(), x = l.X, y = l.Y, z = l.Z, dx = math.cos(w), dy = math.sin(w),
        speed = me.speed, kind = found.climb or (found.onto and 'onto' or 'over'), plan = vault.plan(found, me) }
    local shape = found.climb and string.format('climbing it (%s), %.0f cm deep', found.climb, found.depth)
        or found.onto and 'up onto it' or string.format('under %.0f cm deep, %s', found.depth,
            found.drop and 'no floor behind' or string.format('floor behind at %.0f cm', found.floor))
    log(string.format('vault: %.0f cm high, %s; started %.0f cm before it at %.0f cm/s', found.height, shape,
        found.distance, me.speed))
    move:SetMovementMode(NONE, 0)
    play(pawn, S.vault)
end

local function degrees(x, y) return math.deg(math.atan(y, x)) end

-- What vault.decide needs to know about the running player, or nil when it is not running forward.
local function runner(pawn, move)
    if move.MovementMode ~= WALKING or pawn.bIsCrouched == true then return nil end
    local v = move.Velocity
    local speed = math.sqrt(v.X * v.X + v.Y * v.Y)
    if speed < vault.MIN_SPEED then return nil end
    local push = move:GetCurrentAcceleration()
    local pushed = math.sqrt(push.X * push.X + push.Y * push.Y)
    if pushed == 0 or (push.X * v.X + push.Y * v.Y) / (pushed * speed) < AHEAD then return nil end
    local yaw = degrees(v.X, v.Y)
    if math.cos(math.rad(pawn:K2_GetActorRotation().Yaw - yaw)) < AHEAD then return nil end
    local capsule = pawn.CapsuleComponent
    if not valid(capsule) then return nil end
    return { speed = speed, yaw = yaw, radius = capsule:GetScaledCapsuleRadius(), halfHeight = capsule:GetScaledCapsuleHalfHeight() }
end

local function frame()
    local now = os.clock()
    local pawn, move, pc = player(now)
    if not pawn then return end -- (a vault under way is ended on the character that comes back)
    local pressed = crouched(now, pc)
    if S.vault then return follow(pawn, move, now) end
    if now >= S.nextMoves then
        S.nextMoves = now + LOAD_S
        for _, way in ipairs(roll.WAYS) do load(roll.CLIPS[way]) end
        load(wallkick.CLIP)
    end
    kicking.follow(now, pawn, move) -- ended on landing, before a roll could start
    if rolling.frame(now, pressed, pc, pawn, move) then return end -- a roll ends as the character leaves its feet
    if pressed then kicking.press(now, pc, pawn, move) end
    if now < S.restUntil then return end
    local me = runner(pawn, move)
    if not me then return end
    if now >= S.nextLoad then
        S.nextLoad = now + LOAD_S
        for _, kind in ipairs({ 'over', 'onto', 'run', 'sprint' }) do clip(kind) end
    end
    local l = pawn:K2_GetActorLocation()
    local found, why, tall = vault.decide(worldAt(pawn, { x = l.X, y = l.Y, z = l.Z }, me.halfHeight, me.yaw), me)
    if found then return start(pawn, move, me, found, l, now) end
    if why ~= 'nothing ahead' and now >= S.nextWhy then
        S.nextWhy = now + WHY_S
        log('no vault: ' .. why .. (tall and string.format(' (%.0f cm)', tall) or ''))
    end
end

function app.stop()
    app.on = false
    if app.loop then pcall(CancelDelayedAction, app.loop) app.loop = nil end
    local pawn, move = player(os.clock())
    if pawn and S.vault then call(function() finish(pawn, move, os.clock()) end) end
    if pawn then call(function() rolling.stop(pawn, move) end) end
    if pawn then call(function() kicking.stop(pawn, move) end) end
    log('stopped')
end

-- Running this file again in the same Lua state (the offline test does) stops the running copy first. A DevBridge run
-- has a state of its own, so it cannot replace the mod's copy: a changed script needs a restart.
if _G.ImprovedMovementApp then pcall(_G.ImprovedMovementApp.stop) end
_G.ImprovedMovementApp = app

local errors = 0
app.loop = LoopInGameThreadWithDelay(1, function()
    if not app.on then return end
    local ok, err = pcall(frame)
    if not ok then
        errors = errors + 1
        if errors <= 5 or errors % 1000 == 0 then log('error (' .. errors .. '): ' .. tostring(err)) end
    end
end)
log('ready: run at a low railing to vault over it, or at a half wall to climb it; tap crouch twice to roll; press it in'
    .. ' the air beside a wall to kick off it')
