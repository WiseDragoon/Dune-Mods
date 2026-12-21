-- Where each elevator's car last stopped: parked.txt in the mod's folder, written whenever a car stops and read once at
-- start, so a car comes back there when its world loads (main.lua checks it is still a floor of the car's shaft). The
-- game does not save cars. One line per elevator: "<height> <x> <y> <z>", the car's walk surface and where its platform
-- stands (like tiles.txt; the launcher keeps both when it updates the mod). No UE4SS calls.
local HERE = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local spots = dofile(HERE .. '/spots.lua')
local P = {}

function P.load(path)
    return spots.load(path, function(line)
        local h, x, y, z = line:match('^%s*(%S+)%s+(%S+)%s+(%S+)%s+(%S+)')
        h, x, y, z = tonumber(h), tonumber(x), tonumber(y), tonumber(z)
        if h and x and y and z then return { height = h, x = x, y = y, z = z } end
    end)
end

function P.save(path, list)
    return spots.save(path, {
        '# Elevator: where each car last stopped; it comes back there when the world loads. One line per elevator:',
        '# <height of the car> <x> <y> <z>, where its platform stands. Delete a line: that car starts at its platform.',
    }, list, function(e) return string.format('%.2f %.2f %.2f %.2f', e.height, e.x, e.y, e.z) end)
end

local entry = spots.entry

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
