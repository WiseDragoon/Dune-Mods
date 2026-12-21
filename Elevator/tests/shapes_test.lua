-- Tests for Scripts/spots.lua (the files that keep something per elevator, keyed by where its platform stands) and
-- Scripts/shapes.lua (shapes.txt: the tiles of each variable platform's car). No game involved.
-- Run from the repository root: lua5.4 Elevator/tests/shapes_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function readAll(path) local f = assert(io.open(path, 'rb')) local t = f:read('a') f:close() return t end
local function write(path, text) local f = assert(io.open(path, 'wb')) f:write(text) f:close() end

local spots = dofile('Elevator/Scripts/spots.lua')
local shapes = dofile('Elevator/Scripts/shapes.lua')
local file = os.tmpname()

-- ---- spots.lua ---------------------------------------------------------------------------------------------------
os.remove(file)
check(#spots.load(file, function() return {} end) == 0, 'a file that is not there: an empty list')
write(file, '# a comment\n  # another, indented\n1 2 3\nnot a line\n4000 5000 6000\n\n')
local list = spots.load(file, function(line)
    local a, b, c = line:match('^(%d+) (%d+) (%d+)$')
    return a and { x = tonumber(a), y = tonumber(b), z = tonumber(c) } or nil
end)
check(#list == 2 and list[1].x == 1 and list[2].z == 6000, 'comment lines and lines the parser refuses are left out, the others kept in order')

check(spots.save(file, { '# header one', '# header two' }, list, function(e) return e.x .. ' ' .. e.y .. ' ' .. e.z end),
    'save answers true')
check(readAll(file) == '# header one\n# header two\n1 2 3\n4000 5000 6000\n', 'the header, then one line per entry')
local bad, why = spots.save('/no/such/folder/x.txt', {}, {}, tostring)
check(bad == nil and type(why) == 'string', 'a file that cannot be written: nil and the reason')

local found, at = spots.entry(list, { x = 1.0 + 4.9, y = 2, z = 3 })
check(found == list[1] and at == 1, 'a platform 4.9 cm off a saved place is that elevator')
check(spots.entry(list, { x = 1.0 + 5, y = 2, z = 3 }) == nil, '5 cm off is another one')
check(spots.entry(list, { x = 1, y = 2, z = 3 + 5.1 }) == nil, 'the height counts as well')
check(select(2, spots.entry(list, { x = 4000, y = 5000, z = 6000 })) == 2, 'the place in the list is given')

-- ---- shapes.lua --------------------------------------------------------------------------------------------------
local tiles = { { x = 100.5, y = 200, yaw = 0 }, { x = 612.5, y = 200, yaw = 0 }, { x = 612.5, y = 712, yaw = 30 } }
local kept = {}
shapes.remember(kept, { x = 1000, y = 2000, z = 300 }, 'square', tiles)
check(#kept == 1 and kept[1].kind == 'square' and #kept[1].tiles == 3 and kept[1].x == 1000 and kept[1].z == 300, 'remember adds the platform with its tiles')
tiles[1].x = -1
check(kept[1].tiles[1].x == 100.5, 'the tiles are copied: changing the source later changes nothing')
check(shapes.find(kept, { x = 1003, y = 1998, z = 301 }) == kept[1], 'find: a platform within 5 cm')
check(shapes.find(kept, { x = 1010, y = 2000, z = 300 }) == nil, 'find: another place, nothing')

shapes.remember(kept, { x = 1002, y = 2000, z = 300 }, 'triangle', { { x = 5, y = 6, yaw = 7 } })
check(#kept == 1 and kept[1].kind == 'triangle' and #kept[1].tiles == 1, 'remembering a platform again replaces its shape, not a second line')
shapes.remember(kept, { x = 1, y = 2, z = 3 }, 'square', { { x = 10, y = 20, yaw = 0 } })
check(#kept == 2, 'another platform: a second entry')

check(shapes.save(file, kept), 'save answers true')
local text = readAll(file)
check(text:match('^# ') and text:find('\ntriangle 1000.00 2000.00 300.00 1 5.00 6.00 7.00\n', 1, true)
    and text:find('\nsquare 1.00 2.00 3.00 1 10.00 20.00 0.00\n', 1, true), 'the file: comments, then one line per platform with its tiles')
local again = shapes.load(file, 60)
check(#again == 2 and again[1].kind == 'triangle' and again[1].tiles[1].yaw == 7 and again[2].x == 1 and again[2].tiles[1].y == 20,
    'what is saved is read back')

-- 60 tiles are the most a shaft gives: a line may hold that many, and no more
local many = {}
for i = 1, 60 do many[i] = { x = i * 512, y = 0, yaw = 0 } end
local big = {}
shapes.remember(big, { x = 0, y = 0, z = 0 }, 'square', many)
shapes.save(file, big)
check(#shapes.load(file, 60) == 1 and #shapes.load(file, 60)[1].tiles == 60, 'a line of 60 tiles reads back')
check(#shapes.load(file, 59) == 0, 'a line with more tiles than the most allowed is left out')

-- lines that do not read are left out, the good ones around them kept
write(file, table.concat({
    '# comment',
    'square 0 0 0 1 10 10 0',                 -- good
    'hexagon 0 0 0 1 10 10 0',                -- unknown kind
    'square 0 0 0 2 10 10 0',                 -- two tiles said, one given
    'square 0 0 0 1 10 10 0 5 5 5',           -- one tile said, two given
    'square 0 0 0 0',                         -- no tiles
    'square 0 0 0 1.5 10 10 0',               -- a count that is not whole
    'square 0 0 x 1 10 10 0',                 -- not a number
    'square 0 0',                             -- cut short
    '',
    'triangle 1 2 3 2 1 1 0 2 2 180',         -- good
}, '\n') .. '\n')
local rest = shapes.load(file, 60)
check(#rest == 2 and rest[1].kind == 'square' and rest[2].kind == 'triangle' and #rest[2].tiles == 2 and rest[2].tiles[2].yaw == 180,
    'only the lines that read are kept')

-- a mixed car (squares and triangles): 4 numbers per tile, the last 1 for a triangle; the old kinds still read as before
local mixed = {}
shapes.remember(mixed, { x = 7, y = 8, z = 9 }, 'mixed', {
    { x = 1, y = 2, yaw = 30 }, { x = 3, y = 4, yaw = 0, tri = true }, { x = 5, y = 6, yaw = 180, tri = true } })
shapes.remember(mixed, { x = 70, y = 80, z = 90 }, 'square', { { x = 1, y = 2, yaw = 0, tri = true } }) -- (tri means nothing to a square car)
check(mixed[1].tiles[2].tri == true and mixed[1].tiles[1].tri == nil, 'remember keeps which tiles of a mixed car are triangles')
check(shapes.save(file, mixed), 'save with a mixed car answers true')
check(readAll(file):find('\nmixed 7.00 8.00 9.00 3 1.00 2.00 30.00 0 3.00 4.00 0.00 1 5.00 6.00 180.00 1\n', 1, true)
    and readAll(file):find('\nsquare 70.00 80.00 90.00 1 1.00 2.00 0.00\n', 1, true), 'the file: a mixed line has 4 numbers a tile, a square line 3')
local back = shapes.load(file, 60)
check(#back == 2 and back[1].kind == 'mixed' and #back[1].tiles == 3 and not back[1].tiles[1].tri and back[1].tiles[2].tri == true
    and back[1].tiles[3].tri == true and back[1].tiles[3].yaw == 180 and back[2].tiles[1].tri == nil, 'a mixed car is read back, each tile\'s kind with it')
write(file, 'mixed 0 0 0 1 10 10 0\nmixed 0 0 0 2 10 10 0 1\nmixed 0 0 0 1 10 10 0 1\nsquare 0 0 0 1 10 10 0 1\n')
local partial = shapes.load(file, 60)
check(#partial == 1 and partial[1].kind == 'mixed' and partial[1].tiles[1].tri == true, 'a mixed line with a number missing, or a square line with a number more, is left out')

-- forget
local forgotten = {}
shapes.remember(forgotten, { x = 0, y = 0, z = 0 }, 'square', many)
shapes.remember(forgotten, { x = 9000, y = 0, z = 0 }, 'square', { many[1] })
check(shapes.forget(forgotten, { x = 2, y = -1, z = 0 }) == true and #forgotten == 1 and forgotten[1].x == 9000, 'forget takes the platform out, within 5 cm')
check(shapes.forget(forgotten, { x = 2, y = -1, z = 0 }) == false and #forgotten == 1, 'forgetting a platform that has no shape: false, nothing changes')

os.remove(file)
print(string.format('shapes_test: %d checks passed', passed))
