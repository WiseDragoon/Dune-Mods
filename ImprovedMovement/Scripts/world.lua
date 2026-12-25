-- The game's answers to vault.lua's two questions, for one frame: traces from the player's capsule along its direction of
-- travel, with the "Pawn" collision profile (what would stop a character). A pentashield the player may walk through does
-- not count. Only numbers come back from the traces.
-- front() also gives the way the surface it met faces (its normal's x, y, z), for the wall kick.
local KISMET = '/Script/Engine.Default__KismetSystemLibrary'
local NO_COLOUR = { R = 0, G = 0, B = 0, A = 0 }
local HALF_WIDTH = 18 -- cm: half the width of the forward sweep
local SHIELD = '/Script/DuneSandbox.PentashieldBase'
local MOST_SHIELDS = 8 -- behind one another: no trace is tried more often

local function valid(o) return o ~= nil and o:IsValid() end

-- The shield a trace hit, when the player may walk through it. The game lets those on the shield's list through by its own
-- means: to a trace it is a wall like any other. The list is empty when nobody may pass.
local function open(hit)
    local actor, class = hit.HitObjectHandle.Actor:Get(), StaticFindObject(SHIELD)
    if valid(actor) and valid(class) and actor:IsA(class) and actor.m_PlayersWithAccess:GetArrayNum() > 0 then return actor end
end

-- centre = the capsule's centre { x, y, z }, halfHeight = the capsule's, yaw = the direction of travel in degrees.
return function(pawn, centre, halfHeight, yaw)
    local kismet = StaticFindObject(KISMET)
    local dx, dy = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
    local feet = centre.z - halfHeight
    local profile = FName('Pawn')
    local function at(ahead, height) return { X = centre.x + dx * ahead, Y = centre.y + dy * ahead, Z = feet + height } end
    local through = {} -- the open shields met so far: left out of every later trace of this frame
    -- What `ask(hit)` meets, looking through open shields; nil when nothing.
    local function trace(ask)
        local hit
        for _ = 1, MOST_SHIELDS do
            hit = {}
            if not ask(hit) then return nil end
            local shield = open(hit)
            if not shield then return hit end
            through[#through + 1] = shield
        end
        return hit
    end
    local world = {}
    function world.front(low, high, reach, half)
        local middle = (low + high) / 2
        local hit = trace(function(hit)
            return kismet:BoxTraceSingleByProfile(pawn, at(0, middle), at(reach, middle), { X = 1, Y = half or HALF_WIDTH, Z = (high - low) / 2 },
                { Pitch = 0, Yaw = yaw, Roll = 0 }, profile, false, through, 0, hit, true, NO_COLOUR, NO_COLOUR, 0)
        end)
        if hit then
            local normal = hit.ImpactNormal
            return hit.Distance + 1, normal and normal.X, normal and normal.Y, normal and normal.Z -- + the box's half depth
        end
    end
    function world.top(ahead, from, to)
        local hit = trace(function(hit)
            return kismet:LineTraceSingleByProfile(pawn, at(ahead, from), at(ahead, to), profile, false, through, 0, hit, true, NO_COLOUR,
                NO_COLOUR, 0)
        end)
        if hit then return from - hit.Distance end
    end
    return world
end
