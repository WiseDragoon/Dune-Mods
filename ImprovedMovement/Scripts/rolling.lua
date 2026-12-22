-- The roll in the game (roll.lua has its numbers): two quick presses of whatever is bound to crouch press the game's
-- dodge; once the dodge is under way the clip for its direction plays, and when it ends the character is pushed on with
-- its braking off. The braking is put back however the roll ends. env = main.lua's helpers.
local DODGE = '/Game/Dune/Input/HumanoidMovement/IA_Dodge.IA_Dodge'
local WALKING, FALLING, CUSTOM, DASHING = 1, 3, 6, 0 -- EMovementMode, and the game's custom mode for a dodge
local MOVING = 100                                   -- cm/s: at less the dodge's direction is not known yet

return function(env)
    local roll, log, call, valid, find = env.roll, env.log, env.call, env.valid, env.find
    local input, taps = env.input, {}
    local current -- the roll asked for or under way: { at, pawn, x, y, yaw, started, dx, dy, ended, rootMode, braking }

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
        env.unslot(pawn, current)
        local at = pawn:K2_GetActorLocation()
        local turned = (pawn:K2_GetActorRotation().Yaw - current.yaw + 180) % 360 - 180
        log(string.format('roll over after %.2f s: %.0f cm on, turned %.0f degrees, movement mode %s', now - current.started,
            math.sqrt((at.X - current.x) ^ 2 + (at.Y - current.y) ^ 2), turned, tostring(move.MovementMode)))
        current = nil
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

    local rolling = {}

    -- One frame of the player on foot, `pressed`: crouch has just gone down; true while a roll is asked for or under way.
    function rolling.frame(now, pressed, pc, pawn, move)
        if current then return follow(pawn, move, now) end
        if move.MovementMode == FALLING then taps.at = nil return false end -- in the air crouch is the wall kick's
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

    function rolling.stop(pawn, move)
        if current and current.started and pawn:GetAddress() == current.pawn then finish(pawn, move, os.clock()) end
        current = nil
    end

    return rolling
end
