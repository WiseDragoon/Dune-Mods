-- The floor under a point (a line trace straight down, the call every mod that stands something on the ground makes) and the component along a line.
-- WiseCore carries this file (Scripts/shared/floor.lua) and a mod loads it with dofile(NativeSharedFolder() .. '/floor.lua'); the Dropship uses it for its
-- landing gear (floor.under) and for the torch's aim (floor.along).
--
-- TO DO (the user's note, 2026-12-16): these mods still carry a local copy of the same LineTraceSingle call and should read this file at their
-- next change instead (no release just for this): DragBuild (Scripts/game.lua, two places), Elevator (Scripts/preview.lua and Scripts/game.lua),
-- PlacementSnap (Scripts/main.lua), Portals (Scripts/main.lua) and WiseCore's own debug build (debug/debug.lua). shared/building_grid.lua has a
-- variant of it that keeps only a building's surface (floorAt); the traces there stay.
-- RULE: check valid(o) before using any object from a property or a lookup (the world context and the engine's library included).
local M = {}

local KISMET = '/Script/Engine.Default__KismetSystemLibrary'
local NO_COLOUR = { R = 0, G = 0, B = 0, A = 0 }

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function call(f) local ok, v = pcall(f) if ok then return v end return nil end

local kismet

-- The first thing a line trace from `from` to `to` (points as { X, Y, Z }) hits, on the visibility channel, past the actors in `ignore` (the world context
-- `ctx` itself when not given): the hit table of LineTraceSingle, or nil when nothing is hit. `ctx` is any actor of the world.
local function trace(ctx, from, to, ignore)
    if not valid(ctx) then return nil end
    if not valid(kismet) then kismet = StaticFindObject(KISMET) end
    if not valid(kismet) then return nil end
    local hit = {}
    local struck = call(function()
        return kismet:LineTraceSingle(ctx, from, to, 0, false, ignore or { ctx }, 0, hit, true, NO_COLOUR, NO_COLOUR, 0)
    end)
    if struck ~= true then return nil end
    return hit
end

-- The height (cm) of the first surface under (x, y, z): the trace runs from `above` over the point down to `below` under it (300 and 900 cm when not
-- given), past the actors in `ignore`. Returns nil when nothing is hit.
function M.under(ctx, x, y, z, ignore, above, below)
    local hit = trace(ctx, { X = x, Y = y, Z = z + (above or 300) }, { X = x, Y = y, Z = z - (below or 900) }, ignore)
    local at = hit and call(function() return hit.ImpactPoint.Z end)
    return type(at) == 'number' and at or nil
end

-- The component the first hit of the trace from `from` to `to` struck (a live object), or nil when nothing is hit or the component is gone. The hit table
-- holds it as a weak pointer: it is read here, once, the way the game wants it.
function M.along(ctx, from, to, ignore)
    local hit = trace(ctx, from, to, ignore)
    local c = hit and call(function() return hit.Component:Get() end)
    return valid(c) and c or nil
end

return M
