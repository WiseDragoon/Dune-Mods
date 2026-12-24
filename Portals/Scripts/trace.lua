-- A straight look from one point to another: the first thing in the way (KismetSystemLibrary:LineTraceSingle on the visibility channel; building
-- pieces, props and the terrain, once its collision is loaded, all stop it).
--
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes UE4SS; pcall cannot catch it).
local L = {}

local KISMET = '/Script/Engine.Default__KismetSystemLibrary'
local VISIBILITY = 0 -- TraceTypeQuery1
local NO_COLOUR = { R = 0, G = 0, B = 0, A = 0 }

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local kismet -- a class default: the engine never frees it, so it is found once and kept

-- The hit of the line from `from` to `to` ({ x, y, z }), false when nothing is in the way, or nil when the game did not take the call. `world` is any
-- valid object of the world; `ignore` are actors to leave out.
function L.line(world, from, to, ignore)
    if not valid(kismet) then kismet = call(function() return StaticFindObject(KISMET) end) end
    if not (valid(kismet) and valid(world)) then return nil end
    local hit = {}
    local struck = call(function()
        return kismet:LineTraceSingle(world, { X = from.x, Y = from.y, Z = from.z }, { X = to.x, Y = to.y, Z = to.z }, VISIBILITY, false, ignore or {}, 0, hit, true,
            NO_COLOUR, NO_COLOUR, 0)
    end)
    if struck == true then return hit end
    if struck == false then return false end
end

-- The actor a line hit, or nil.
function L.actor(hit)
    local actor = call(function() return hit.HitObjectHandle.Actor:Get() end)
    return valid(actor) and actor or nil
end

-- The class name of the actor a line hit, or '?'.
function L.name(hit)
    local actor = L.actor(hit)
    local cls = actor and call(function() return actor:GetClass() end)
    return valid(cls) and call(function() return cls:GetFName():ToString() end) or '?'
end

return L
