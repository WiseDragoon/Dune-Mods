-- The wall kick: crouch pressed in the air beside a wall plants the character on it for a moment, then sends it straight
-- away and up, turned to face where it goes, with our clip; the top of that flight is a floor tile from the wall, so two
-- walls facing each other can be climbed. Only numbers and decisions are here; wallkicking.lua does them in the game. anim/wallkick_clip.py cuts
-- the clip to this length.
local kick = {
    TILE = 512,           -- cm: a floor tile. The top of a kick is this far from the wall (the character's middle)
    RISE = 250,           -- cm: and this far above where it started
    REACH = 110,          -- cm from the character's middle (its radius is 36) to a wall it can kick off
    LOW = 40, HIGH = 140, -- cm above the feet: the wall has to be there
    UPRIGHT = 0.3,        -- the most the wall's surface may face up or down (its normal's Z)
    THIN = 2,             -- cm: half the width of what feels for the wall (a wide box reads a slanted wall short)
    LEAVING = 100,        -- cm/s: going away from a wall faster than this, the character does not kick it again
    PLANT = 0.3,          -- seconds held on the wall before the push: the clip plants, turns and stretches in them
    PLANT_AT = 50,        -- cm from the character's middle to the wall meanwhile, where the clip's foot is on it
    CLIP = { name = 'A_IM_WallKick_Turn_Back_01', length = 0.9 },
}

-- The flight from `distance` cm off the wall under `gravity` cm/s²: the speed up, the speed away, the seconds to the top.
function kick.flight(distance, gravity)
    local up = math.sqrt(2 * gravity * kick.RISE)
    local top = up / gravity
    return up, (kick.TILE - distance) / top, top
end

-- The wall to kick off, of those the traces met: the nearest upright one in reach that the character is not already
-- leaving. hits = { { distance = cm along the ray, yaw = the ray's, degrees, nx, ny, nz = the surface's normal } };
-- vx, vy = the character's velocity. Returns { distance = cm straight to it, nx, ny = the way off it } or nil, why.
function kick.wall(hits, vx, vy)
    local best, why = nil, 'no wall in reach'
    for _, hit in ipairs(hits) do
        local flat = math.sqrt(hit.nx ^ 2 + hit.ny ^ 2)
        if math.abs(hit.nz) <= kick.UPRIGHT and flat > 0 then
            local nx, ny, ray = hit.nx / flat, hit.ny / flat, math.rad(hit.yaw)
            local straight = -hit.distance * (math.cos(ray) * nx + math.sin(ray) * ny)
            if straight > 0 and straight <= kick.REACH then
                if vx * nx + vy * ny > kick.LEAVING then
                    why = 'already going away from the wall'
                elseif not best or straight < best.distance then
                    best = { distance = straight, nx = nx, ny = ny }
                end
            end
        end
    end
    if best then return best end
    return nil, why
end

return kick
