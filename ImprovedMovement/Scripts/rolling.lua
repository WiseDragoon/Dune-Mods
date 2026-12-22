-- The roll in the game (roll.lua has its numbers): two quick presses of whatever is bound to crouch press the game's
-- dodge; once the dodge is under way the clip for its direction plays, and when it ends the character is pushed on with
-- its braking off. The braking is put back however the roll ends. env = main.lua's helpers.
local ACTIONS = '/Game/Dune/Input/HumanoidMovement/'
local CROUCH, DODGE = ACTIONS .. 'IA_Crouch.IA_Crouch', ACTIONS .. 'IA_Dodge.IA_Dodge'
local WALKING, CUSTOM, DASHING = 1, 6, 0 -- EMovementMode, and the game's custom mode for a dodge
local KEYS_S, LOAD_S = 5, 5             -- the keys bound to crouch are read, and the clips asked for, this often
local MOVING = 100                      -- cm/s: at less the dodge's direction is not known yet

return function(env)
    local roll, log, call, valid, find = env.roll, env.log, env.call, env.valid, env.find
    local taps, keys, nextKeys, nextLoad = {}, {}, 0, 0
    local listed -- the crouch keys last logged
    local current -- the roll asked for or under way: { at, pawn, x, y, yaw, started, dx, dy, ended, rootMode, braking }

    local function input()
        local sub = call(function() return FindFirstOf('DunePlayerInputSubsystem') end)
        if valid(sub) then return sub end
    end

    -- the keys bound to crouch, rebound ones included, as IsInputKeyDown takes them
    local function bound()
        local sub, action, out, names = input(), find(CROUCH), {}, {}
        if sub and action then
            call(function()
                for _, key in ipairs(sub:QueryKeysMappedToAction(action)) do
                    local name = key:get().KeyName:ToString()
                    out[#out + 1], names[#names + 1] = { KeyName = FName(name) }, name
                end
            end)
        end
        local now = #names > 0 and table.concat(names, ', ') or 'none read, so no roll'
        if now ~= listed then
            listed = now
            log('crouch keys: ' .. now)
        end
        return out
    end

    local function down(pc)
        for _, key in ipairs(keys) do
            if pc:IsInputKeyDown(key) == true then return true end
        end
        return false
    end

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

    -- One frame of the player on foot; true while a roll is asked for or under way.
    function rolling.frame(now, pc, pawn, move)
        if current then return follow(pawn, move, now) end
        if now >= nextKeys then
            nextKeys, keys = now + KEYS_S, bound()
        end
        if now >= nextLoad then
            nextLoad = now + LOAD_S
            for _, way in ipairs(roll.WAYS) do env.load(roll.CLIPS[way]) end
        end
        if not roll.tapped(taps, down(pc), now) then return false end
        -- not from a menu (the cursor shows), in the air, climbing or swimming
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
