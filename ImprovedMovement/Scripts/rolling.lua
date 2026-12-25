-- The roll in the game (roll.lua has its numbers): two quick presses of whatever is bound to crouch press the game's
-- dodge; once the dodge is under way the clip for its direction plays, and when it ends the character is pushed on with
-- its braking off. A hard landing rolls forward the same way from the start, with no dodge: it costs nothing and cannot be
-- refused; the character is held from turning and from rolling off a ledge. While it rolls it cannot shoot, reload or use
-- anything (hands). All of it is put back however the roll ends.
-- env = main.lua's helpers.
local DODGE = '/Game/Dune/Input/HumanoidMovement/IA_Dodge.IA_Dodge'
local CHEATS = '/Script/DuneSandbox.DuneCheatManager'
local WALKING, FALLING, CUSTOM, DASHING = 1, 3, 6, 0 -- EMovementMode, and the game's custom mode for a dodge
local MOVING = 100                                   -- cm/s: at less the dodge's direction is not known yet
local FRESH = 0.25                                   -- s: a fall last seen longer ago than this is not landed from
local SINK = 0.3                                     -- s: the height stood at this long ago still counts
local HIGH = 300                                     -- cm down: from here a landing without a roll is logged, to tune by

return function(env)
    local roll, log, call, valid, find = env.roll, env.log, env.call, env.valid, env.find
    local input, taps = env.input, {}
    -- the roll asked for or under way: { at, pawn, x, y, yaw, started, dx, dy, ended, rootMode, braking }, and for a
    -- landing roll landing = true, orient, ledges
    local current
    local air   -- the fall under way, as of the frame before: { top = its highest cm, speed = cm/s downwards, pawn, at }
    local bound = false -- the game's rules against using the hands are set
    local stood -- the height stood or hung at lately, { z, pawn, at }: a capsule walking off an edge sinks before it falls

    local function press()
        local sub, action = input(), find(DODGE)
        if sub and action then sub:InjectInputVectorForAction(action, { X = 1, Y = 0, Z = 0 }, {}, {}) end
    end

    local function brake(move)
        local b = current.braking
        if not b then return end
        move.GroundFriction, move.BrakingFriction, move.BrakingDecelerationWalking = b[1], b[2], b[3]
        current.braking = nil
    end

    local function finish(pawn, move, now)
        brake(move)
        if current.landing then move.bOrientRotationToMovement, move.bCanWalkOffLedges = current.orient, current.ledges end
        env.unslot(pawn, current)
        local at = pawn:K2_GetActorLocation()
        local turned = (pawn:K2_GetActorRotation().Yaw - current.yaw + 180) % 360 - 180
        log(string.format('roll over after %.2f s: %.0f cm on, turned %.0f degrees, movement mode %s', now - current.started,
            math.sqrt((at.X - current.x) ^ 2 + (at.Y - current.y) ^ 2), turned, tostring(move.MovementMode)))
        current = nil
    end

    -- Sets the game's rules in roll.BLOCKED while `busy`, and lifts them after. They are tags the character carries, counted
    -- and never saved; the game's cheats have the one call that takes such a tag by its name. Until it could be made it is
    -- tried again every frame, but nothing is set twice: that would take lifting twice.
    local function hands(pawn, busy)
        if busy == bound then return end
        local pc, class = pawn.Controller, find(CHEATS)
        local cheats = valid(pc) and class and StaticConstructObject(class, pc) -- (a kept one is garbage collected)
        if not valid(cheats) then return end
        if busy then
            bound = true
            local weapon = pawn.m_WeaponComponent
            if pawn.m_bHasWeaponInHand == true and valid(weapon) then -- a trigger already held would go on firing
                pawn:ClientStopFire()
                weapon:ServerEndWeaponAttack()
            end
        end
        for _, what in ipairs(roll.BLOCKED) do
            local rule = 'Rules.Block.' .. what
            if busy then cheats:AddCharacterLooseGameplayTag(rule) else cheats:RemoveCharacterLooseGameplayTag(rule) end
        end
        bound = busy
    end

    -- the dodge is under way: its direction picks the clip
    local function start(pawn, move, now)
        local v = move.Velocity
        local speed = math.sqrt(v.X * v.X + v.Y * v.Y)
        if speed < MOVING then return end
        current.started, current.dx, current.dy = now, v.X / speed, v.Y / speed
        local way = roll.direction(v.X, v.Y, pawn:K2_GetActorRotation().Yaw)
        log(string.format('roll: %s, dodging at %.0f cm/s', way, speed))
        local asset = env.load(roll.CLIPS[way])
        if asset then env.slot(pawn, current, asset, roll.CLIPS[way].length, roll.TIME, -1.0) end
        if current.rootMode == nil then -- no clip plays: it stays the game's own dodge
            log('no roll clip: the dodge goes on as it is')
            current = nil
        end
    end

    local function follow(pawn, move, now)
        if pawn:GetAddress() ~= current.pawn then current = nil return false end -- another character now
        local mode = move.MovementMode
        local dodging = mode == CUSTOM and move.CustomMovementMode == DASHING
        if not current.started then
            if now - current.at < roll.PRESS then press() end
            if dodging then
                start(pawn, move, now)
            elseif now - current.at >= roll.WAIT then
                log('no roll: the game did not dodge')
                current = nil
                return false
            end
            return true
        end
        if dodging and current.landing then finish(pawn, move, now) return false end -- the player's own dodge takes over
        if dodging then return true end
        local t = now - current.started
        if mode ~= WALKING or t >= roll.TIME then -- over, fallen off a ledge, or something else took over
            finish(pawn, move, now)
            return false
        end
        if t >= roll.DRIVE_UNTIL then
            brake(move)
            return true
        end
        current.ended = current.ended or t
        if not current.braking then
            current.braking = { move.GroundFriction, move.BrakingFriction, move.BrakingDecelerationWalking }
            move.GroundFriction, move.BrakingFriction, move.BrakingDecelerationWalking = 0.0, 0.0, 0.0
        end
        local speed = roll.speed(t, current.ended)
        move.Velocity = { X = current.dx * speed, Y = current.dy * speed, Z = move.Velocity.Z }
        return true
    end

    -- forward = the way the landing was going, or the way the character faces after a straight drop
    local function land(pawn, move, now, drop, fell)
        local v = move.Velocity
        local yaw = pawn:K2_GetActorRotation().Yaw
        if math.sqrt(v.X * v.X + v.Y * v.Y) >= MOVING then yaw = math.deg(math.atan(v.Y, v.X)) end
        local at = pawn:K2_GetActorLocation()
        local c = roll.CLIPS.front
        local skipped = roll.LAND_SKIP * roll.TIME / c.length -- the roll starts as if this long under way
        current = { at = now, pawn = pawn:GetAddress(), x = at.X, y = at.Y, yaw = yaw, started = now - skipped,
            ended = skipped, dx = math.cos(math.rad(yaw)), dy = math.sin(math.rad(yaw)) }
        local asset = env.load(c)
        if asset then env.slot(pawn, current, asset, c.length, roll.TIME, -1.0, nil, roll.LAND_SKIP) end
        if current.rootMode == nil then current = nil return false end -- no clip: sliding on without one looks broken
        log(string.format('landing roll: %.0f cm down, at %.0f cm/s', drop, fell))
        current.landing, current.orient, current.ledges = true, move.bOrientRotationToMovement, move.bCanWalkOffLedges
        move.bOrientRotationToMovement, move.bCanWalkOffLedges = false, false
        pawn:K2_SetActorRotation({ Pitch = 0.0, Yaw = yaw, Roll = 0.0 }, false)
        return follow(pawn, move, now)
    end

    -- Every frame: follows the way through the air. On the frame it ends: how far below its highest point that is, and the
    -- speed last seen.
    local function came(now, pawn, move)
        local me, z = pawn:GetAddress(), pawn:K2_GetActorLocation().Z
        local last = air and air.pawn == me and now - air.at <= FRESH and air or nil
        local lately = stood and stood.pawn == me and now - stood.at <= SINK and stood or nil
        if move.MovementMode == FALLING then
            local top = last and last.top or lately and lately.z or z
            air = { top = math.max(top, z), speed = -move.Velocity.Z, pawn = me, at = now }
            return
        end
        air = nil
        if last or not lately or z >= lately.z then stood = { z = z, pawn = me, at = now } end
        if last then return last.top - z, last.speed end
    end

    local rolling = {}

    local function step(now, pressed, pc, pawn, move)
        local mode = move.MovementMode
        local drop, fell = came(now, pawn, move)
        if current then return follow(pawn, move, now) end
        if mode == FALLING then taps.at = nil return false end -- in the air crouch is the wall kick's
        if drop and drop >= HIGH then
            if mode == WALKING and roll.hard(drop, fell) then return land(pawn, move, now, drop, fell) end
            log(string.format('no landing roll: %.0f cm down, at %.0f cm/s, movement mode %s, custom %s', drop, fell,
                tostring(mode), tostring(move.CustomMovementMode)))
        end
        if not pressed or not roll.tapped(taps, now) then return false end
        -- not from a menu (the cursor shows), climbing or swimming
        local why = (pc.bShowMouseCursor == true and 'a menu is open') or (move.MovementMode ~= WALKING and 'not walking')
        if why then
            log(string.format('no roll: %s (movement mode %s, custom %s)', why, tostring(move.MovementMode),
                tostring(move.CustomMovementMode)))
            return false
        end
        local at = pawn:K2_GetActorLocation()
        current = { at = now, pawn = pawn:GetAddress(), x = at.X, y = at.Y, yaw = pawn:K2_GetActorRotation().Yaw }
        press()
        return true
    end

    -- One frame of the player on foot, `pressed`: crouch has just gone down; true while a roll is asked for or under way.
    function rolling.frame(now, pressed, pc, pawn, move)
        local busy = step(now, pressed, pc, pawn, move)
        hands(pawn, current ~= nil and current.started ~= nil) -- here alone, so that every way a roll ends frees them
        return busy
    end

    function rolling.stop(pawn, move)
        if current and current.started and pawn:GetAddress() == current.pawn then finish(pawn, move, os.clock()) end
        current = nil
        hands(pawn, false)
    end

    return rolling
end
