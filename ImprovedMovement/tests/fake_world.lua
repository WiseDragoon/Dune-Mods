-- A world of boxes along the player's direction of travel, for the tests: { x0, x1, z0, z1 } with x from the capsule's
-- centre and z above the feet. Answers vault.lua's two questions the way the game's traces did when probed.
local FLOOR = { -1000, 10000, -20, 0 }
return function(boxes, noFloorFrom)
    local all = { { FLOOR[1], noFloorFrom or FLOOR[2], FLOOR[3], FLOOR[4] } }
    for _, b in ipairs(boxes) do all[#all + 1] = b end
    local world = {}
    function world.front(low, high, reach)
        local best
        for _, b in ipairs(all) do
            if b[4] > low and b[3] < high and b[2] > 0 and (not best or b[1] < best) then best = math.max(b[1], 0) end
        end
        if best and best <= reach then return best end
    end
    function world.top(ahead, from, to)
        local best
        for _, b in ipairs(all) do
            if ahead >= b[1] and ahead <= b[2] then
                if b[3] < from and b[4] >= from then return from end -- the trace starts inside it
                if b[4] <= from and b[4] >= to and (not best or b[4] > best) then best = b[4] end
            end
        end
        return best
    end
    return world
end
