-- The shape of each variable platform's car: shapes.txt in the mod's folder, one line per elevator, keyed by where its
-- platform stands (spots.lua). A variable car takes the shape of its shaft when the platform appears (floors.shaftCells,
-- floors.triShaft) and keeps it from then on, whatever happens to the shaft: a floor taken out, a wall built, the world
-- loaded again. The line holds the car's tiles as they were placed. It goes when the platform is demolished, and when it is
-- moved the car takes the shape of the shaft at its new place (main.lua). No UE4SS calls.
--
-- A line: "<square|triangle|mixed> <x> <y> <z> <n> <x1> <y1> <yaw1> ... <xn> <yn> <yawn>": the kind of the tiles, where the
-- platform stands, and the n tiles' middles and yaw, the platform's own tile first (the car's first, the one that moves). A
-- mixed car (squares and triangles, floors.mixedShaft) has a 4th number after each tile's yaw: 1 for a triangle, 0 for a square.
local HERE = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local spots = dofile(HERE .. '/spots.lua')
local M = {}

-- The saved shapes, as { kind, x, y, z, tiles = { { x, y, yaw, tri }... } } each (tri: a triangle of a mixed car); a line with
-- more than `max` tiles, or one that does not read, is left out.
function M.load(path, max)
    return spots.load(path, function(line)
        local kind, rest = line:match('^%s*(%a+)%s+(.*)$')
        if kind ~= 'square' and kind ~= 'triangle' and kind ~= 'mixed' then return nil end
        local per = kind == 'mixed' and 4 or 3 -- the numbers of a tile
        local nums = {}
        for token in rest:gmatch('%S+') do
            local n = tonumber(token)
            if not n then return nil end
            nums[#nums + 1] = n
        end
        local x, y, z, count = nums[1], nums[2], nums[3], nums[4]
        if not (x and y and z and count) or count < 1 or count > max or count ~= math.floor(count) or #nums ~= 4 + per * count then return nil end
        local tiles = {}
        for i = 1, count do
            local at = 4 + per * (i - 1)
            tiles[i] = { x = nums[at + 1], y = nums[at + 2], yaw = nums[at + 3], tri = kind == 'mixed' and nums[at + 4] == 1 or nil }
        end
        return { kind = kind, x = x, y = y, z = z, tiles = tiles }
    end)
end

function M.save(path, list)
    return spots.save(path, {
        '# Elevator: the shape of each variable platform\'s car, kept until the platform is demolished or moved. One line per elevator:',
        '# <square|triangle|mixed> <x> <y> <z> <tiles> then each tile\'s <x> <y> <yaw> (and, for mixed, 1 for a triangle or 0 for a square).',
        '# Delete a line: that car takes the shape of its shaft again.',
    }, list, function(e)
        local parts = { string.format('%s %.2f %.2f %.2f %d', e.kind, e.x, e.y, e.z, #e.tiles) }
        for _, t in ipairs(e.tiles) do
            parts[#parts + 1] = string.format(e.kind == 'mixed' and '%.2f %.2f %.2f %d' or '%.2f %.2f %.2f', t.x, t.y, t.yaw, t.tri and 1 or 0)
        end
        return table.concat(parts, ' ')
    end)
end

-- The shape kept for the platform standing at p, or nil.
function M.find(list, p)
    return (spots.entry(list, p))
end

-- Keeps tiles ({ x, y, yaw, tri } each, tri for a triangle of a mixed car; kind 'square', 'triangle' or 'mixed') as the shape of
-- the platform at p (in the list; M.save writes it).
function M.remember(list, p, kind, tiles)
    local copy = {}
    for i, t in ipairs(tiles) do copy[i] = { x = t.x, y = t.y, yaw = t.yaw, tri = t.tri } end
    local e = spots.entry(list, p)
    if e then
        e.kind, e.tiles = kind, copy
    else
        list[#list + 1] = { kind = kind, x = p.x, y = p.y, z = p.z, tiles = copy }
    end
end

-- Forgets the shape of the platform at p. True when there was one.
function M.forget(list, p)
    local _, at = spots.entry(list, p)
    if at then table.remove(list, at) end
    return at ~= nil
end

return M
