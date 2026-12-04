-- Where each elevator's car last stopped: parked.txt in the mod's folder, written whenever a car stops and read once at
-- start, so a car comes back there when its world loads (main.lua checks it is still a floor of the car's shaft). The
-- game does not save cars. One line per elevator: "<height> <x> <y> <z>", the car's walk surface and where its platform
-- stands (like tiles.txt; the launcher keeps both when it updates the mod). No UE4SS calls.
local P = {}

local SAME = 5 -- cm: a platform this close to a saved place is that elevator (placed positions are saved exactly)

function P.load(path)
    local list = {}
    local f = io.open(path, 'r')
    if not f then return list end
    for line in f:lines() do
        local h, x, y, z = line:match('^%s*(%S+)%s+(%S+)%s+(%S+)%s+(%S+)')
        h, x, y, z = tonumber(h), tonumber(x), tonumber(y), tonumber(z)
        if h and x and y and z then list[#list + 1] = { height = h, x = x, y = y, z = z } end
    end
    f:close()
    return list
end

function P.save(path, list)
    local f, err = io.open(path, 'w')
    if not f then return nil, err end
    f:write('# Elevator: where each car last stopped; it comes back there when the world loads. One line per elevator:\n',
        '# <height of the car> <x> <y> <z>, where its platform stands. Delete a line: that car starts at its platform.\n')
    for _, e in ipairs(list) do f:write(string.format('%.2f %.2f %.2f %.2f\n', e.height, e.x, e.y, e.z)) end
    f:close()
    return true
end

local function entry(list, p)
    for _, e in ipairs(list) do
        if math.abs(e.x - p.x) < SAME and math.abs(e.y - p.y) < SAME and math.abs(e.z - p.z) < SAME then return e end
    end
    return nil
end

-- The height the car of the elevator whose platform stands at p last stopped at, or nil.
function P.find(list, p)
    local e = entry(list, p)
    return e and e.height or nil
end

-- Notes height as where that car stopped (in the list; P.save writes it).
function P.remember(list, p, height)
    local e = entry(list, p)
    if e then e.height = height else list[#list + 1] = { height = height, x = p.x, y = p.y, z = p.z } end
end

return P
