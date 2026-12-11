-- Is the opening of a portal frame clear? The user's rule (2026-12-11): ANYTHING standing in the opening fails the check, and a portal
-- that was fine shuts when something is put there later (the console asks every second). What does not count: the traveller (any pawn:
-- a player, a vehicle, a creature), this mod's own pillars and arcs (the frame itself), the shield, and the console.
-- The test is a box sweep in the opening (the game's box trace for objects, as main.lua's blockerAt), inset a little from the pillars
-- and the arc and lifted off the floor, so the frame and the floor under it are not in it. Any component that blocks the pawn channel counts,
-- building pieces included (a wall, a floor, a stair put in the opening).
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local placed = dofile(ROOT .. '/Scripts/placed.lua')
local O = {}

local KISMET = '/Script/Engine.Default__KismetSystemLibrary'
local PAWN_CLASS = '/Script/Engine.Pawn'
local PAWN_CHANNEL, BLOCK = 2, 2
local INSET = 10       -- cm: the box stops this far from the pillars, the arc and the floor
local THICK = 45       -- cm: the box reaches this far to each side of the gate's plane
local NO_COLOUR = { R = 0, G = 0, B = 0, A = 0 }
local ALL_TYPES = {}
for i = 0, 31 do ALL_TYPES[#ALL_TYPES + 1] = i end

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

-- The box of gate g (frame.lua gate): its middle, half sizes and yaw (the frame's own line).
function O.box(g)
    local up = (g.height - 2 * INSET) / 2
    return { x = g.x, y = g.y, z = g.z + INSET + up, half = { X = g.half - INSET, Y = THICK, Z = up }, yaw = g.line }
end

-- The class name of the first thing standing in the opening of gate g, or nil when it is clear (or cannot be told: no trace, nothing
-- is claimed). `world` is any valid object of the world (the console); `ignore` are actors to leave out (the console, the shield).
function O.blocker(world, g, ignore)
    local kismet = call(function() return StaticFindObject(KISMET) end)
    local pawnClass = call(function() return StaticFindObject(PAWN_CLASS) end)
    if not (valid(world) and valid(kismet) and valid(pawnClass)) then return nil end
    local b = O.box(g)
    if b.half.X <= 0 or b.half.Z <= 0 then return nil end
    local hits = {}
    call(function()
        return kismet:BoxTraceMultiForObjects(world, { X = b.x, Y = b.y, Z = b.z }, { X = b.x, Y = b.y, Z = b.z + 0.1 }, b.half,
            { Pitch = 0, Yaw = b.yaw, Roll = 0 }, ALL_TYPES, false, ignore or {}, 0, hits, true, NO_COLOUR, NO_COLOUR, 0)
    end)
    for _, e in ipairs(hits) do
        local hit = call(function() return e:get() end) or e
        local part = call(function() return hit.Component:Get() end)
        if valid(part) and call(function() return part:GetCollisionResponseToChannel(PAWN_CHANNEL) end) == BLOCK then
            local actor = call(function() return hit.HitObjectHandle.Actor:Get() end)
            if valid(actor) and call(function() return actor:IsA(pawnClass) end) ~= true and not placed.kindOf(actor) then
                local cls = call(function() return actor:GetClass() end)
                return valid(cls) and call(function() return cls:GetFName():ToString() end) or 'something'
            end
        end
    end
end

return O
