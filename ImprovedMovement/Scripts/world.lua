-- The game's answers to vault.lua's two questions, for one frame: traces from the player's capsule along its direction of
-- travel, with the "Pawn" collision profile (what would stop a character). Only numbers come back from the traces.
-- front() also gives the way the surface it met faces (its normal's x, y, z), for the wall kick.
local KISMET = '/Script/Engine.Default__KismetSystemLibrary'
local NO_COLOUR = { R = 0, G = 0, B = 0, A = 0 }
local HALF_WIDTH = 18 -- cm: half the width of the forward sweep

-- centre = the capsule's centre { x, y, z }, halfHeight = the capsule's, yaw = the direction of travel in degrees.
return function(pawn, centre, halfHeight, yaw)
    local kismet = StaticFindObject(KISMET)
    local dx, dy = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
    local feet = centre.z - halfHeight
    local profile = FName('Pawn')
    local function at(ahead, height) return { X = centre.x + dx * ahead, Y = centre.y + dy * ahead, Z = feet + height } end
    local world = {}
    function world.front(low, high, reach, half)
        local middle, hit = (low + high) / 2, {}
        if kismet:BoxTraceSingleByProfile(pawn, at(0, middle), at(reach, middle), { X = 1, Y = half or HALF_WIDTH, Z = (high - low) / 2 },
            { Pitch = 0, Yaw = yaw, Roll = 0 }, profile, false, {}, 0, hit, true, NO_COLOUR, NO_COLOUR, 0) then
            local normal = hit.ImpactNormal
            return hit.Distance + 1, normal and normal.X, normal and normal.Y, normal and normal.Z -- + the box's half depth
        end
    end
    function world.top(ahead, from, to)
        local hit = {}
        if kismet:LineTraceSingleByProfile(pawn, at(ahead, from), at(ahead, to), profile, false, {}, 0, hit, true, NO_COLOUR, NO_COLOUR, 0) then
            return from - hit.Distance
        end
    end
    return world
end
