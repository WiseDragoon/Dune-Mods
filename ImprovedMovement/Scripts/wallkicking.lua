-- The wall kick in the game (wallkick.lua has its numbers): crouch pressed in the air beside a wall. The character is
-- turned away from it and held on it for the plant, then sent off and up; until the top of that flight its speed across
-- the ground is held, with air control off, and until the kick ends it is not turned towards the keys held. Both are put
-- back however it ends. A fall that began on a wall the character was climbing has no kick: crouch there lets go, and
-- whoever does that means to drop.
-- env = main.lua's helpers.
local FALLING = 3
local CLIMBING = 6  -- MOVE_Custom, which the game's climbing is (seen: 6/2)
local RAYS = 8      -- the wall is looked for this many ways round: it need not be where the character faces
local GRAVITY = 980 -- cm/s², times the character's GravityScale

return function(env)
    local kick, log, valid = env.kick, env.log, env.valid
    -- the kick under way: { at, pawn, x, y, z, yaw, dx, dy, slide, up, speed, top, pushed, rose, airControl, orient,
    -- rootMode }; dx, dy point off the wall
    local current
    local climbed = false -- the fall under way began on a wall being climbed

    local function walls(pawn) -- what the rays round the character meet
        local capsule, hits = pawn.CapsuleComponent, {}
        if not valid(capsule) then return hits end
        local at, yaw = pawn:K2_GetActorLocation(), pawn:K2_GetActorRotation().Yaw
        local centre, half = { x = at.X, y = at.Y, z = at.Z }, capsule:GetScaledCapsuleHalfHeight()
        for i = 0, RAYS - 1 do
            local ray = yaw + i * 360 / RAYS
            local distance, nx, ny, nz = env.world(pawn, centre, half, ray).front(kick.LOW, kick.HIGH, kick.REACH + 25,
                kick.THIN)
            if distance and nx then hits[#hits + 1] = { distance = distance, yaw = ray, nx = nx, ny = ny, nz = nz } end
        end
        return hits
    end

    local function belt(move) return move:IsUsingSuspensorBelt() == true or move:IsSuspending() == true end

    -- the top of the flight, or the end before it: the character steers again
    local function level(pawn, move)
        if not current.airControl then return end
        move.AirControl, current.airControl = current.airControl, nil
        local at = pawn:K2_GetActorLocation()
        log(string.format('wall kick: %.0f cm away, %.0f up', math.sqrt((at.X - current.x) ^ 2 + (at.Y - current.y) ^ 2),
            current.rose))
    end

    local function finish(pawn, move, why)
        level(pawn, move)
        move.bOrientRotationToMovement = current.orient
        env.unslot(pawn, current)
        log(string.format('wall kick over: %s, turned %.0f degrees since the wall', why,
            (pawn:K2_GetActorRotation().Yaw - current.yaw + 180) % 360 - 180))
        current = nil
    end

    local function off(speed, z) return { X = current.dx * speed, Y = current.dy * speed, Z = z } end

    local kicking = {}

    -- Every frame, before anything else can start a move: what a fall began from, and the kick under way.
    function kicking.follow(now, pawn, move)
        local mode = move.MovementMode
        if mode == CLIMBING then climbed = true elseif mode ~= FALLING then climbed = false end
        if not current then return end
        if pawn:GetAddress() ~= current.pawn then current = nil return end -- another character now
        if move.MovementMode ~= FALLING then return finish(pawn, move, 'movement mode ' .. tostring(move.MovementMode)) end
        if belt(move) then return finish(pawn, move, 'the suspensor belt is on') end
        local t = now - current.at
        if t < kick.PLANT then -- on the wall: what gravity adds in a frame is taken away again
            move.Velocity = off(current.slide, 0)
            return
        end
        if not current.pushed then
            local at = pawn:K2_GetActorLocation()
            current.pushed, current.x, current.y, current.z = true, at.X, at.Y, at.Z
            move.Velocity = off(current.speed, current.up)
            return
        end
        current.rose = math.max(current.rose, pawn:K2_GetActorLocation().Z - current.z)
        if t < current.top then
            move.Velocity = off(current.speed, move.Velocity.Z)
            return
        end
        level(pawn, move)
        if t >= kick.CLIP.length then finish(pawn, move, 'flown') end
    end

    -- Crouch has just gone down.
    function kicking.press(now, pc, pawn, move)
        if move.MovementMode ~= FALLING or current and not current.pushed then return end
        local wall, why
        if pc.bShowMouseCursor == true then
            why = 'a menu is open'
        elseif belt(move) then
            why = 'the suspensor belt is on'
        elseif climbed then -- the press that lets go is already a fall by the time it is seen here
            why = 'let go of a wall, none until the ground'
        else
            local v = move.Velocity
            wall, why = kick.wall(walls(pawn), v.X, v.Y)
        end
        if not wall then return log('no wall kick: ' .. why) end
        if current then finish(pawn, move, 'kicked again') end -- before its values are saved again
        local up, speed, top = kick.flight(kick.PLANT_AT, GRAVITY * move.GravityScale)
        local at, yaw = pawn:K2_GetActorLocation(), math.deg(math.atan(wall.ny, wall.nx))
        current = { at = now, pawn = pawn:GetAddress(), x = at.X, y = at.Y, z = at.Z, yaw = yaw, dx = wall.nx, dy = wall.ny,
            slide = (kick.PLANT_AT - wall.distance) / kick.PLANT, up = up, speed = speed, top = kick.PLANT + top, rose = 0,
            airControl = move.AirControl, orient = move.bOrientRotationToMovement }
        move.AirControl, move.bOrientRotationToMovement = 0.0, false
        pawn:K2_SetActorRotation({ Pitch = 0.0, Yaw = yaw, Roll = 0.0 }, false)
        move.Velocity = off(current.slide, 0)
        log(string.format('wall kick: %.0f cm off the wall, %.0f cm/s away, %.0f up', wall.distance, speed, up))
        local asset = env.load(kick.CLIP)
        -- no blend-in: the character has just been turned round, and the clip starts facing the wall, a foot on it
        if asset then env.slot(pawn, current, asset, kick.CLIP.length, kick.CLIP.length, -1.0, 0.0) end
    end

    function kicking.stop(pawn, move)
        if current and pawn:GetAddress() == current.pawn then finish(pawn, move, 'stopped') end
        current = nil
    end

    return kicking
end
