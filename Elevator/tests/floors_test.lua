-- Tests for Scripts/floors.lua. Pure Lua 5.4: run with `lua floors_test.lua`, or in the game through DevBridge:
--   tools/bridge.sh -e "return dofile('<absolute path>/Elevator/tests/floors_test.lua')"
local here = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local floors = dofile(here .. '/../Scripts/floors.lua')

local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b) return math.abs(a - b) < 1e-6 end
local function stop(x, y, z, yaw) return { x = x, y = y, z = z, yaw = yaw or 0 } end

local R, GAP = 800, 200

-- A shaft at (0,0): floor 1 at z=0, floor 2 at z=400 with two consoles, floor 3 at z=800.
-- A second elevator at (5000,0) must never be mixed in.
local f1 = stop(0, 0, 0)
local f2a = stop(10, 0, 400)
local f2b = stop(600, 0, 450)       -- same floor as f2a (50 cm higher), further away sideways
local f3 = stop(0, 20, 800)
local other = stop(5000, 0, 400)
local all = { f3, other, f2b, f1, f2a } -- unsorted on purpose

-- nearest
check(floors.nearest(all, { x = 100, y = 0, z = 90 }, 300) == f1, 'nearest finds the console in reach')
check(floors.nearest(all, { x = 2000, y = 0, z = 90 }, 300) == nil, 'nearest finds nothing out of reach')
check(floors.nearest(all, { x = 0, y = 0, z = 390 }, 300) == f2a, 'nearest picks the closest of several')

-- floors
local list, at = floors.floors(all, f1, R, GAP)
check(#list == 3, 'three floors in the shaft (other elevator excluded)')
check(at == 1, 'f1 is on floor 1')
check(#list[2].stops == 2, 'floor 2 holds both of its consoles')
local _, at2b = floors.floors(all, f2b, R, GAP)
check(at2b == 2, 'f2b is on floor 2')

-- target
local dest, to, count, from = floors.target(all, f1, 1, R, GAP)
check(dest == f2a and to == 2 and count == 3 and from == 1, 'up from floor 1 goes to the aligned console on floor 2')
dest, to = floors.target(all, f2b, 1, R, GAP)
check(dest == f3 and to == 3, 'up from floor 2 goes to floor 3')
dest, to = floors.target(all, f3, -1, R, GAP)
check(dest == f2a and to == 2, 'down from floor 3 goes to floor 2')
dest, to, count, from = floors.target(all, f3, 1, R, GAP)
check(dest == nil and to == nil and count == 3 and from == 3, 'nothing above the top floor')
dest = floors.target(all, f1, -1, R, GAP)
check(dest == nil, 'nothing below the bottom floor')
dest, to, count = floors.target({ f1 }, f1, 1, R, GAP)
check(dest == nil and count == 1, 'a lone console has no other floor')

-- gap boundary: exactly GAP higher starts a new floor; just under it does not
local a, b, c = stop(0, 0, 0), stop(0, 0, GAP), stop(0, 0, GAP - 1)
list = floors.floors({ a, b }, a, R, GAP)
check(#list == 2, 'a console exactly one gap higher is the next floor')
list = floors.floors({ a, c }, a, R, GAP)
check(#list == 1, 'a console less than one gap higher is the same floor')

-- relocate: same facing -> straight up, keeping the offset
local p, yaw, turn = floors.relocate({ x = 120, y = -30, z = 95 }, 45, stop(0, 0, 0, 90), stop(0, 0, 400, 90))
check(near(p.x, 120) and near(p.y, -30) and near(p.z, 495) and near(yaw, 45) and near(turn, 0), 'aligned consoles move straight up')
-- relocate: destination turned 90 degrees -> offset (100,0) becomes (0,100), facing turns 90
p, yaw, turn = floors.relocate({ x = 100, y = 0, z = 90 }, 10, stop(0, 0, 0, 0), stop(1000, 1000, -400, 90))
check(near(p.x, 1000) and near(p.y, 1100) and near(p.z, -310) and near(yaw, 100) and near(turn, 90), 'a turned console turns the player')

-- column / levelAt: floors around any point, not only around a stop
list = floors.column(all, { x = 300, y = 0 }, R, GAP)
check(#list == 3 and list[1].z == 0 and list[2].z == 400 and list[3].z == 800, 'column groups the floors around a point')
check(floors.levelAt(list, 395) == 2 and floors.levelAt(list, -50) == 1 and floors.levelAt(list, 9000) == 3,
    'levelAt picks the nearest floor')
check(floors.levelAt({}, 0) == nil, 'levelAt of no floors is nil')

-- snap: real numbers from the game (2026-11-26). Building BP_DuneBuildingBase_C_2147479014 at (121929.76, 55044.95),
-- yaw 180; its Observer floors are centred at local (-512, 512) = world (122441.76, 54532.95). A console standing on
-- one of them at (122552.5, 54651.1) is in that cell.
local origin = { x = 121929.76, y = 55044.95 }
local cell = floors.snap({ x = 122552.5, y = 54651.1 }, origin, 180, 512)
check(near(math.floor(cell.x * 100 + 0.5) / 100, 122441.76) and near(math.floor(cell.y * 100 + 0.5) / 100, 54532.95),
    'snap finds the cell of a console on a real Observer floor')
cell = floors.snap({ x = 10, y = -10 }, { x = 0, y = 0 }, 0, 512)
check(near(cell.x, 0) and near(cell.y, 0), 'snap keeps the origin cell')
cell = floors.snap({ x = 300, y = 0 }, { x = 0, y = 0 }, 0, 512)
check(near(cell.x, 512) and near(cell.y, 0), 'snap moves past the half-cell line')
cell = floors.snap({ x = 0, y = 300 }, { x = 0, y = 0 }, 90, 512)
check(near(cell.x, 0) and near(cell.y, 512), 'snap follows the building turn')

-- ease
check(floors.ease(0) == 0 and floors.ease(1) == 1 and near(floors.ease(0.5), 0.5) and floors.ease(2) == 1,
    'ease starts at 0, ends at 1, passes 0.5 halfway')

-- names: Base, 1st Floor... above, Basement 1... below; Floor N without an elevator
check(floors.ordinal(1) == '1st' and floors.ordinal(2) == '2nd' and floors.ordinal(3) == '3rd' and floors.ordinal(4) == '4th',
    'ordinals 1-4')
check(floors.ordinal(11) == '11th' and floors.ordinal(12) == '12th' and floors.ordinal(13) == '13th' and floors.ordinal(21) == '21st'
    and floors.ordinal(112) == '112th', 'ordinals 11-13, 21, 112')
check(floors.floorName(2, 2) == 'Base' and floors.floorName(3, 2) == '1st Floor' and floors.floorName(5, 2) == '3rd Floor',
    'the platform floor is Base, then 1st Floor, 3rd Floor')
check(floors.floorName(1, 2) == 'Basement 1' and floors.floorName(1, 3) == 'Basement 2', 'below the platform: Basement 1, 2')
check(floors.floorName(4, nil) == 'Floor 4', 'no elevator: Floor N')

-- mount: a cell's 8 spots, numbered by direction (45-degree steps from the grid's X: even a side, odd a corner)
local spot, at = floors.mount({ x = 200, y = 0 }, { x = 0, y = 0 }, 0, 256)
check(near(spot.x, 214) and near(spot.y, 0) and at == 0, "a side's middle, 42 cm in: spot 0 (+X)")
spot, at = floors.mount({ x = -190, y = -190 }, { x = 0, y = 0 }, 0, 256)
check(near(spot.x, -146) and near(spot.y, -146) and at == 5, 'a corner, 110 cm in from both sides: spot 5 (-X -Y)')

-- facing: the console's panel (its +Y) in the same steps; the user's two car consoles (2026-12-02) face their cars
check(floors.facing(-55, 170) == 5 and floors.facing(80, 170) == 0 and floors.facing(170, 170) == 2 and floors.facing(-10, 170) == 6,
    "facing: the user's 2x2 console (-55 on a grid at 170) faces 5, its 1x1 one (80) faces 0; turned with the grid, 2")

-- places: every place of a car that includes a cell, a long car both ways round
local all3x5 = floors.places(4, 7, 3, 5)
local holds = true
for _, p in ipairs(all3x5) do
    holds = holds and p.i0 <= 4 and 4 < p.i0 + p.a and p.j0 <= 7 and 7 < p.j0 + p.b and p.a * p.b == 15
end
check(#all3x5 == 30 and holds and #floors.places(0, 0, 3, 3) == 9 and #floors.places(0, 0, 1, 1) == 1,
    'a 3x5 car has 30 places holding a cell (15 each way round), a 3x3 9, a 1x1 1')

local function is(b, i0, j0, a, bb) return b and b.i0 == i0 and b.j0 == j0 and b.a == a and b.b == bb end

-- consoleRule, the user's drawing (2026-12-02), in grid directions (UE: +Y is to the right of +X): the car spreads from
-- the console's cell the way the console faces; at a corner of its cell, that cell is a corner cell of the car, at a
-- side of its cell, the middle cell of a car side. A 3x3 from cell (0, 0):
check(is(floors.consoleRule(0, 0, 3, 3, 3, 7), 0, -2, 3, 3), 'corner -X+Y facing into its cell (+X-Y): the car spreads to +X -Y')
check(is(floors.consoleRule(0, 0, 3, 3, 3, 6), 0, -2, 3, 3), 'the same corner facing straight (-Y): the same 3x3')
check(is(floors.consoleRule(0, 0, 3, 3, 4, 0), 0, -1, 3, 3), "side -X facing +X: the cell is the middle of the car's -X side")
check(is(floors.consoleRule(0, 0, 3, 3, 1, 5), -2, -2, 3, 3), 'corner +X+Y facing -X-Y: the car spreads to -X -Y')
-- a long car runs lengthwise the way a corner console faces; facing diagonally, the way 45 degrees to its right (UE
-- turns yaw to the right: clockwise seen from above); a side console is on a short side
check(is(floors.consoleRule(0, 0, 3, 5, 3, 6), 0, -4, 3, 5), 'a 3x5 from corner -X+Y facing -Y: 5 long along Y')
check(is(floors.consoleRule(0, 0, 3, 5, 3, 0), 0, -2, 5, 3), 'facing +X: 5 long along X')
check(is(floors.consoleRule(0, 0, 3, 5, 3, 7), 0, -2, 5, 3), 'facing +X-Y (diagonal): 45 degrees to its right is +X, so along X')
check(is(floors.consoleRule(0, 0, 3, 5, 3, 5), -2, -4, 3, 5), 'facing -X-Y: 45 degrees to its right is -Y, so along Y; spreading -X -Y')
check(is(floors.consoleRule(0, 0, 3, 5, 4, 0), 0, -1, 5, 3), 'a 3x5 from a -X side facing +X: its 3-tile side, 5 long along +X')
check(is(floors.consoleRule(0, 0, 3, 5, 4, 2), -1, 0, 3, 5), 'the same console facing +Y: 5 long along +Y, its cell the middle of the -Y side')
check(is(floors.consoleRule(0, 0, 3, 5, 4, 1), 0, -1, 5, 3), 'facing diagonally (+X+Y): along the axis across its side (X), the way it faces')
check(is(floors.consoleRule(0, 0, 5, 9, 6, 2), -2, 0, 5, 9), 'a 5x9 from a -Y side: its cell the middle of the 5-tile side')
check(is(floors.consoleRule(0, 0, 3, 4, 2, 6), -1, -3, 3, 4), 'a 3x4 from a +Y side: 4 long along -Y')
-- the drawing's 3rd and 5th squares: the console at the far side or corner of its cell, facing into the car
check(is(floors.consoleRule(0, 0, 3, 3, 0, 0), 0, -1, 3, 3), "drawing 3: at the +X side of its cell facing +X: the car as in drawing 2")
check(is(floors.consoleRule(0, 0, 3, 3, 7, 7), 0, -2, 3, 3), 'drawing 5: at the +X-Y corner of its cell facing +X-Y: its cell is the car\'s -X+Y corner cell')
-- the user's 3x3 on the rooftop (2026-12-02): at the -X side of its cell, facing +X (left on the screen): the car +X
check(is(floors.consoleRule(0, 0, 3, 3, 4, 0), 0, -1, 3, 3), "the user's rooftop 3x3: facing +X, the car goes +X")
-- a 2x2 side has no middle tile: the console's cell and the one on its right, looking into the car
check(is(floors.consoleRule(0, 0, 2, 2, 4, 0), 0, 0, 2, 2) and is(floors.consoleRule(0, 0, 2, 2, 0, 4), -1, -1, 2, 2),
    'a 2x2 from a -X side: the cell and the one at +Y (right of +X); from a +X side, the one at -Y')
check(is(floors.consoleRule(0, 0, 1, 1, 5, 3), 0, 0, 1, 1), 'a 1x1 is its cell')

-- fit: the building's pieces (by grid key) tell the shaft. A 3x5 shaft at cells (0..2, 0..4): floors cut above it in
-- a floor that covers (-2..4, -2..6) around it.
local function floorAbove(skip)
    local above = {}
    for i = -2, 4 do for j = -2, 6 do if not skip(i, j) then above[i .. ',' .. j] = true end end end
    return above
end
local shaft = floorAbove(function(i, j) return i >= 0 and i <= 2 and j >= 0 and j <= 4 end)
check(is(floors.fit(floors.places(1, 2, 3, 5), { above = shaft }), 0, 0, 3, 5),
    'floors cut above in a 3x5: that is the car, from any cell in it (here its middle)')
check(is(floors.fit(floors.places(0, 4, 3, 5), { above = shaft }), 0, 0, 3, 5), '...and from its corner')
check(floors.fit(floors.places(1, 2, 3, 5), {}) == nil, 'nothing around: no shaft (the console rule places the car)')
-- at ground level: pillars on the four corners of a 3x3 (nothing above yet)
local pillars = { points = { ['-1,-1'] = true, ['2,-1'] = true, ['-1,2'] = true, ['2,2'] = true } }
check(is(floors.fit(floors.places(1, 1, 3, 3), pillars), 0, 0, 3, 3), 'pillars at the 4 corners of a 3x3 at ground level: that is the car')
-- railings on three sides of a 3x5 (the fourth left open to drive in)
local railings = { sides = {} }
for j = 0, 4 do railings.sides['x-1,' .. j] = true railings.sides['x2,' .. j] = true end
for i = 0, 2 do railings.sides['y' .. i .. ',4'] = true end
check(is(floors.fit(floors.places(1, 0, 3, 5), railings), 0, 0, 3, 5), 'railings on 3 sides of a 3x5: that is the car')
-- a wall inside a place puts it out: a 2x2 opening fits, the same with a wall across it does not
local opening = floorAbove(function(i, j) return i >= 0 and i <= 1 and j >= 0 and j <= 1 end)
check(is(floors.fit(floors.places(0, 0, 2, 2), { above = opening }), 0, 0, 2, 2), 'a 2x2 opening: that is the car')
check(floors.fit(floors.places(0, 0, 2, 2), { above = opening, sides = { ['x0,0'] = true } }) == nil,
    'with a wall between two of its cells at ground level: no car across it')
-- the user's rooftop (2026-12-02): an open floor beside a raised section (floors above the cells j <= -2, with walls and
-- pillars along its edge at the platform's level). Beside it, a place is closed on one side only: no shaft.
local rooftop = { above = {}, sides = {}, points = {} }
for i = -4, 4 do
    rooftop.above[i .. ',-2'] = true rooftop.above[i .. ',-3'] = true
end
for _, i in ipairs({ -2, 0, 2, 3, 4 }) do rooftop.sides['y' .. i .. ',-2'] = true end
for _, i in ipairs({ -4, -3, -2, 1, 3 }) do rooftop.points[i .. ',-2'] = true end
check(floors.fit(floors.places(0, 0, 3, 3), rooftop) == nil, "an open floor beside a raised section's walls: no shaft (the user's rooftop)")
-- three sides are enough: a slot 3 wide cut in the floor above, closed at one end (open to the drive-in side)
local slot = floorAbove(function(i, j) return i >= 0 and i <= 2 and j >= 0 end)
check(is(floors.fit(floors.places(1, 1, 3, 3), { above = slot }), 0, 0, 3, 3),
    'a slot closed at one end: the car at that end (closed on 3 sides)')
-- an opening as wide as the car but longer, closed at both ends: the car could go at either end, no single place
local bay = floorAbove(function(i, j) return i >= 0 and i <= 2 and j >= 0 and j <= 4 end)
check(floors.fit(floors.places(1, 2, 3, 3), { above = bay }) == nil, 'an opening longer than the car, closed at both ends: no shaft')
-- two places just as likely (an opening wider than the car): no shaft
check(floors.fit(floors.places(0, 0, 1, 2), { above = floorAbove(function(i, j) return i >= -1 and i <= 1 and j >= 0 and j <= 1 end) }) == nil,
    'an opening wider than the car: no single shaft')
check(is(floors.fit(floors.places(0, 0, 3, 5), { above = floorAbove(function(i, j) return i >= 0 and i <= 4 and j >= 0 and j <= 2 end) }), 0, 0, 5, 3),
    'a 3x5 opening lying the other way round: the car turns to fit it')

-- tiles and middle of a block on a turned grid
local grid = { x = 1000, y = 2000, yaw = 90 }
local block = { i0 = 0, j0 = 0, a = 3, b = 5 }
local tl = floors.tiles(block, grid, 512)
local mid = floors.blockMiddle(block, grid, 512)
check(#tl == 15 and near(tl[1].x, 1000) and near(tl[1].y, 2000) and near(mid.x, 1000 - 2 * 512) and near(mid.y, 2000 + 512),
    "a 3x5 block's 15 tiles from its first cell, its middle 1 cell along X and 2 along Y (the grid turned 90)")
local i, j = floors.cellOf({ x = 1000 - 1024 + 30, y = 2000 + 512 - 40 }, grid, 512)
check(i == 1 and j == 2, 'cellOf: the grid cell a point is in, on a turned grid')

-- rectDistance / inRect: a car's footprint (riders, the player put back on it) and its shaft's reach (call consoles)
local car = { x = 1000, y = 2000 }
check(floors.inRect({ x = 1250, y = 2250 }, car, 0, 256, 256) and not floors.inRect({ x = 1260, y = 2000 }, car, 0, 256, 256),
    "a 1x1 car: 256 cm each way from its middle, no further")
check(floors.inRect({ x = 1000 + 340, y = 2000 }, car, 45, 256, 256) and not floors.inRect({ x = 1000 + 250, y = 2000 + 250 }, car, 45, 256, 256),
    'turned 45: its corner reaches 362 cm along X, while (250, 250) is past its side')
check(near(floors.rectDistance({ x = 1000 + 768 + 100, y = 2000 }, car, 0, 768, 1280), 100)
    and near(floors.rectDistance({ x = 1000 + 768 + 30, y = 2000 + 1280 + 40 }, car, 0, 768, 1280), 50)
    and floors.rectDistance({ x = 1000, y = 2000 + 1000 }, car, 0, 768, 1280) == 0,
    'a 3x5 car: 100 cm beside a long side, 50 from a corner (30, 40), 0 inside')

-- consoleSpot: the spot and angle a console ends at (call consoles and platforms alike), for the scan and the preview
local frame = { x = 0, y = 0, yaw = 0 }
local c = floors.consoleSpot({ x = 200, y = 30 }, 33, frame, 512, 256)
local m = floors.mount({ x = 200, y = 30 }, { x = 0, y = 0 }, 0, 256)
check(near(c.x, m.x) and near(c.y, m.y) and near(c.yaw, 45), "its cell's nearest spot, turned to 45")
local again = floors.consoleSpot({ x = c.x, y = c.y }, c.yaw, frame, 512, 256)
check(near(again.x, c.x) and near(again.y, c.y) and near(again.yaw, c.yaw), 'built at its spot, it stays there (the scan moves nothing)')
local turned = { x = 1000, y = -300, yaw = 170 }
for _, p in ipairs({ { x = 1100, y = -250 }, { x = 760, y = 80 }, { x = 1500, y = -900 } }) do
    local first = floors.consoleSpot(p, 12, turned, 512, 256)
    local second = floors.consoleSpot(first, first.yaw, turned, 512, 256)
    check(math.abs(second.x - first.x) < 1e-6 and math.abs(second.y - first.y) < 1e-6 and near(second.yaw, first.yaw),
        'on a turned grid: built at its spot, it stays there')
end

-- ---- triangle cars -----------------------------------------------------------------------------------------------
-- Four real wedge foundations of the user's base (2026-12-09): one and the three across its edges, which make a big triangle
local SIDE = 512
local centre = { x = 123480.82, y = 47435.53, yaw = 160 }
local real = { { 123771.93, 47486.86, -140 }, { 123379.72, 47157.75, -20 }, { 123290.81, 47661.97, -140 } }
local found = 0
for k = 0, 2 do
    local n = floors.triNeighbour(centre, k, SIDE)
    for _, r in ipairs(real) do
        if math.abs(n.x - r[1]) < 0.05 and math.abs(n.y - r[2]) < 0.05 and math.abs((n.yaw - r[3] + 60) % 120 - 60) < 0.01 then -- yaws agree modulo 120: a triangle looks the same turned a third
            found = found + 1
        end
    end
end
check(found == 3, "the triangles across a triangle's 3 edges are the real ones: 295.6 cm away, turned half a turn")
local tc = { x = 0, y = 0, yaw = 0 }
local v = floors.triVertices(tc, SIDE)
check(math.abs(v[1].x) < 1e-6 and math.abs(v[1].y + 295.6) < 0.1, 'the apex points to -Y: 295.6 cm from the middle')
check(floors.triContains(tc, { x = 0, y = 0 }, SIDE) and not floors.triContains(tc, { x = 0, y = 160 }, SIDE)
    and floors.triContains(tc, { x = 0, y = 140 }, SIDE) and not floors.triContains(tc, { x = 0, y = -300 }, SIDE),
    'a triangle holds its middle and 147.8 cm toward its base, not beyond')
check(floors.triDistance(tc, { x = 0, y = 0 }, SIDE) == 0, 'inside a triangle the distance is 0')
check(math.abs(floors.triDistance(tc, { x = 0, y = 247.8 }, SIDE) - 100) < 0.1, 'beside the base: the distance to the edge')
check(math.abs(floors.triDistance(tc, { x = 0, y = -395.6 }, SIDE) - 100) < 0.1, 'past the apex: the distance to the corner')

-- a triangle has 3 console spots, its corners (not the middles of its edges); each is its own nearest spot, inside the
-- triangle, as far from its corner as in a square cell (inset x sqrt 2) on the way to the middle
floors.EDGE_IN, floors.CORNER_IN = 42, 110
for _, yaw in ipairs({ 0, 160, -50 }) do
    local t = { x = 1000, y = -2000, yaw = yaw }
    for i = 0, 4, 2 do
        local sp = floors.triSpot(t, i, SIDE)
        check(floors.triContains(t, sp, SIDE), 'spot ' .. i .. ' is inside its triangle')
        local m, j = floors.triMount(sp, t, SIDE)
        check(j == i and math.abs(m.x - sp.x) < 1e-6, 'spot ' .. i .. ' is its own nearest spot')
        local d = math.sqrt((sp.x - t.x) ^ 2 + (sp.y - t.y) ^ 2)
        check(math.abs(d - (295.6 - 110 * math.sqrt(2))) < 0.1, 'spot ' .. i .. ' is where the settings put it (140 cm from the middle)')
    end
    -- the middle of an edge is not a spot: a point there goes to a corner (the nearest of the three, never the edge)
    for k = 0, 2 do
        local mid = floors.triNeighbour(t, k, SIDE)
        local edgeMid = { x = (t.x + mid.x) / 2, y = (t.y + mid.y) / 2 }
        local m, j = floors.triMount(edgeMid, t, SIDE)
        check(j % 2 == 0 and floors.triContains(t, m, SIDE), 'a piece at the middle of edge ' .. k .. ' snaps to a corner')
    end
end
local apex = floors.triSpot(tc, 4, SIDE)
check(math.abs(apex.x) < 1e-6 and apex.y < 0, 'spot 4 is the apex corner (toward -Y), spots 0 and 2 the corners of the base')
check(floors.triSpot(tc, 0, SIDE).x > 0 and floors.triSpot(tc, 2, SIDE).x < 0 and floors.triSpot(tc, 0, SIDE).y > 0, 'spot 0 is the corner right of the base, spot 2 the one on its left')
-- at every inset the setting allows (30 to 200) the 3 spots are inside the triangle and apart (a corner is as far from its
-- corner as in a square cell, and never nearer the middle than half the inradius)
for _, inset in ipairs({ 30, 110, 160, 200 }) do
    floors.CORNER_IN = inset
    for i = 0, 4, 2 do
        local a = floors.triSpot(tc, i, SIDE)
        check(floors.triContains(tc, a, SIDE), 'inset ' .. inset .. ': spot ' .. i .. ' is inside')
        for j = i + 2, 4, 2 do
            local b = floors.triSpot(tc, j, SIDE)
            check(math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) > 60, 'inset ' .. inset .. ': spots ' .. i .. ' and ' .. j .. ' are apart')
        end
    end
end
floors.CORNER_IN = 200
check(math.abs(math.sqrt(floors.triSpot(tc, 0, SIDE).x ^ 2 + floors.triSpot(tc, 0, SIDE).y ^ 2) - 147.8 / 2) < 0.1,
    'a big corner inset stops at half the inradius from the middle')
floors.CORNER_IN = 110
local cs, si = floors.triConsoleSpot({ x = 3, y = 150 }, 37, tc, SIDE)
check(si == 0 and near(cs.yaw, 30), 'a piece near the base: the corner on its right (spot 0), turned to the nearest 30 degrees')
check(near(floors.roundYawTo(100, 40, 30), 100) and near(floors.roundYawTo(114, 40, 30), 100) and near(floors.roundYawTo(116, 40, 30), 130)
    and near(floors.roundYawTo(-5, 0, 45), 0), 'yaws round to the frame in steps of 30 or 45 degrees')

-- places: 1, 3 and 4 candidates; all of the right size
check(#floors.triPlaces(centre, 1, SIDE) == 1 and #floors.triPlaces(centre, 2, SIDE) == 3 and #floors.triPlaces(centre, 4, SIDE) == 4,
    'a triangle is in 1 place of 1, 3 of 2 and 4 of 4 triangles')
for _, pl in ipairs(floors.triPlaces(centre, 4, SIDE)) do
    check(#pl.tris == 4 and pl.tris[1] == centre and math.abs(floors.triRadius(pl.tris, pl.x, pl.y, SIDE) - 591.2) < 0.3,
        'four triangles make a triangle twice as big (591 cm from its middle to a corner), the first being the one asked for')
    for i = 1, 4 do
        for j = i + 1, 4 do
            check((pl.tris[i].x - pl.tris[j].x) ^ 2 + (pl.tris[i].y - pl.tris[j].y) ^ 2 > 1, 'its four triangles are different')
        end
    end
end
for _, pl in ipairs(floors.triPlaces(centre, 2, SIDE)) do
    check(#pl.tris == 2 and math.abs(math.sqrt((pl.tris[1].x - pl.tris[2].x) ^ 2 + (pl.tris[1].y - pl.tris[2].y) ^ 2) - 295.6) < 0.1,
        'two triangles side by side: 295.6 cm apart')
end
local mids = {}
for _, pl in ipairs(floors.triPlaces(centre, 4, SIDE)) do mids[#mids + 1] = pl end
check(math.abs(mids[1].x - centre.x) < 1e-6 and math.abs(mids[1].y - centre.y) < 1e-6, 'as the middle triangle, the car is centred on it')

-- distance beside a car of triangles
local rhombus = floors.triPlaces(tc, 2, SIDE)[1]
check(floors.trisDistance(rhombus.tris, { x = 0, y = 0 }, SIDE) == 0 and floors.trisDistance(rhombus.tris, { x = 0, y = 250 }, SIDE) == 0
    and floors.trisDistance(rhombus.tris, { x = 0, y = 700 }, SIDE) > 0, 'a point on either triangle of a car is on it')

-- the car grows away from the console's corner, whichever way the console faces (floors.triAway): for the corner of spot i,
-- 2 triangles are the triangle and the one across the edge opposite that corner (the rhombus's acute corner is the
-- console's), 4 triangles the big triangle whose corner is the console's
local places2 = floors.triPlaces(tc, 2, SIDE)
for _, yaw in ipairs({ 0, 160, -50, 30 }) do
    local t = { x = 1000, y = -2000, yaw = yaw }
    for i = 0, 4, 2 do
        local c = floors.triSpot(t, i, SIDE) -- the console's spot, on the way to the corner
        local cx, cy = c.x - t.x, c.y - t.y -- toward the corner
        local len = math.sqrt(cx * cx + cy * cy)
        local corner = { x = t.x + cx / len * 295.6, y = t.y + cy / len * 295.6 }
        local two = floors.triAway(floors.triPlaces(t, 2, SIDE), i)
        local nx, ny = two.tris[2].x - t.x, two.tris[2].y - t.y
        check(two.tris[1] == t and math.abs(math.sqrt(nx * nx + ny * ny) - 295.6) < 0.1
            and math.abs((nx * cx + ny * cy) / (len * math.sqrt(nx * nx + ny * ny)) + 1) < 1e-9,
            'yaw ' .. yaw .. ' spot ' .. i .. ': 2 triangles grow straight away from the corner')
        local four = floors.triAway(floors.triPlaces(t, 4, SIDE), i)
        check(four.tris[1] == t and #four.tris == 4 and four.edge ~= nil
            and math.abs(math.sqrt((corner.x - four.x) ^ 2 + (corner.y - four.y) ^ 2) - 591.2) < 0.3,
            'yaw ' .. yaw .. ' spot ' .. i .. ': 4 triangles are a triangle with its corner at the console\'s')
        check(floors.triAway(floors.triPlaces(t, 1, SIDE), i).tris[1] == t, '1 triangle: its one place')
    end
end
-- a car is never made with the platform's triangle as its middle by the console (only an opening above does that)
for i = 0, 4, 2 do check(floors.triAway(floors.triPlaces(tc, 4, SIDE), i).edge ~= nil, 'spot ' .. i .. ': a corner triangle, not the middle one') end
-- an opening above can cut the choices down: the place away from the corner if it is left, else the first left
local fewer = { floors.triPlaces(tc, 2, SIDE)[1], floors.triPlaces(tc, 2, SIDE)[2] } -- across edges 0 and 1
check(floors.triAway(fewer, 4) == fewer[1] and floors.triAway(fewer, 0) == fewer[2] and floors.triAway(fewer, 2) == fewer[1],
    'among some places: the one away from the corner when it is there (spot 4 is opposite edge 0, spot 0 edge 1), else the first')

-- floors above: footprints cover triangle middles
local nb1, nb2 = floors.triNeighbour(tc, 1, SIDE), floors.triNeighbour(tc, 2, SIDE)
local above = { { x = nb1.x, y = nb1.y, yaw = nb1.yaw, tri = true }, { x = nb2.x + 100, y = nb2.y - 50, yaw = 33 } } -- a triangle and a turned tile
local open = floors.triOpen(places2, above, SIDE)
check(open and #open == 1 and math.abs(open[1].tris[2].y - 295.6) < 0.1, 'floors above two of the three neighbours: the car goes under the opening')
check(floors.triOpen(places2, {}, SIDE) == nil, 'no floors above: nothing to go by')
local everywhere = { { x = nb1.x, y = nb1.y, yaw = 0 }, { x = nb2.x, y = nb2.y, yaw = 0 }, { x = 0, y = 295.6, yaw = 0 }, { x = 0, y = 0, yaw = 0 } }
check(floors.triOpen(places2, everywhere, SIDE) == nil, 'a floor over every place: nothing to go by')
check(floors.covered({ x = 250, y = 0 }, { { x = 0, y = 0, yaw = 45 } }, SIDE) and not floors.covered({ x = 280, y = 0 }, { { x = 0, y = 0, yaw = 0 } }, SIDE),
    'a tile covers 256 cm each way along its own axes')

-- the shaft reach, in tiles: a cell is 512 cm; the old 800 cm Shaft radius (from a 1x1 car's middle) was one cell and 32 cm beside its edge
check(floors.shaftReach(1, 512) == 544 and floors.shaftReach(2, 512) == 1056, 'the reach: tiles, 512 cm each, and 32 cm of slack')
check(floors.shaftReach(1, 512) == 800 - 256, 'one tile is what the old default of 800 cm gave beside a car\'s edge')
check(floors.shaftTiles(800, 512) == 1 and floors.shaftTiles(1500, 512) == 2 and floors.shaftTiles(3000, 512) == 5 and floors.shaftTiles(5000, 512) == 9,
    'an old Shaft radius in cm becomes tiles: 800 -> 1, 1500 -> 2, 3000 -> 5, 5000 -> 9')
check(floors.shaftTiles(100, 512) == 1 and floors.shaftTiles(0, 512) == 1, 'and never below 1')

-- a column is a square along the building grid, not a circle: stops with the grid yaw 45 (a console at the origin, the grid turned)
do
    local R1 = floors.shaftReach(1, 512)
    local origin = { x = 0, y = 0, z = 0, grid = 45 }
    local diagonal = stop(700, 0, 400)    -- 495 along each grid axis: inside the square although 700 cm away
    local corner = stop(500, 500, 800)    -- (707, 0) in the grid frame: 707 along the grid's X: outside
    local list2 = floors.column({ origin, diagonal, corner }, origin, R1, 200)
    check(#list2 == 2 and list2[2].z == 400, 'a stop 495 cm along both axes of a grid turned 45 degrees counts (a square, not a circle)')
    local flat = { x = 0, y = 0, z = 0 }
    list2 = floors.column({ flat, stop(500, 500, 400), stop(600, 0, 800) }, flat, R1, 200)
    check(#list2 == 2 and list2[2].z == 400, 'on the world\'s axes: 500 by 500 is inside (a circle of 544 would not hold it), 600 is not')
    list2 = floors.column({ flat, stop(99999, -99999, 400) }, flat, math.huge, 200)
    check(#list2 == 2, 'math.huge: every stop')
end

-- ---- variable cars: the shaft of squares ----------------------------------------------------------------------------------
do
    local function k(i, j) return i .. ',' .. j end
    -- floors above every cell of the box i0..i1 x j0..j1 except the cells of `hole` (a list of { i, j })
    local function floorsWithHole(i0, j0, i1, j1, hole)
        local open, above = {}, {}
        for _, c in ipairs(hole) do open[k(c[1], c[2])] = true end
        for i = i0, i1 do
            for j = j0, j1 do
                if not open[k(i, j)] then above[k(i, j)] = true end
            end
        end
        return { above = above, sides = {}, points = {} }
    end
    local function block(i0, j0, a, b)
        local list = {}
        for i = i0, i0 + a - 1 do for j = j0, j0 + b - 1 do list[#list + 1] = { i, j } end end
        return list
    end
    local function set(cells)
        local s2 = {}
        for _, c in ipairs(cells) do s2[k(c.i, c.j)] = true end
        return s2
    end

    -- a rectangular opening in the floors above is the whole rectangle, from any of its cells, the platform's cell first
    local rect = floorsWithHole(-3, -3, 12, 12, block(0, 0, 3, 5))
    local cells = floors.shaftCells(1, 2, rect)
    check(cells and #cells == 15 and cells[1].i == 1 and cells[1].j == 2, 'a 3x5 opening in the floors above: 15 cells, the platform\'s first')
    local got = set(cells)
    local all15 = true
    for _, c in ipairs(block(0, 0, 3, 5)) do all15 = all15 and got[k(c[1], c[2])] end
    check(all15, 'and they are the opening\'s cells')
    check(#floors.shaftCells(0, 0, rect) == 15 and #floors.shaftCells(2, 4, rect) == 15, 'the same from its corners')

    -- 60 cells are the most: 6x10 and 4x14 (56) fit, 61 do not; the same limit is a parameter
    check(#floors.shaftCells(2, 3, floorsWithHole(-3, -3, 14, 18, block(0, 0, 6, 10))) == 60, '6x10: 60 cells')
    check(#floors.shaftCells(1, 5, floorsWithHole(-3, -3, 10, 20, block(0, 0, 4, 14))) == 56, '4x14: 56 cells')
    local sixtyOne = block(0, 0, 6, 10)
    sixtyOne[#sixtyOne + 1] = { 6, 0 }
    local big, why = floors.shaftCells(2, 3, floorsWithHole(-3, -3, 14, 18, sixtyOne))
    check(big == nil and why:find('60', 1, true), '61 cells: no shaft, and it says why')
    check(floors.shaftCells(1, 1, floorsWithHole(-3, -3, 8, 8, block(0, 0, 3, 3)), 8) == nil, 'a smaller limit: 9 cells are too many for it')

    -- any shape: a C, an L, a ring (a hub of floor in the middle)
    local C = {}
    for _, c in ipairs(block(0, 0, 5, 5)) do
        if not (c[1] >= 1 and c[1] <= 4 and c[2] >= 1 and c[2] <= 3) then C[#C + 1] = c end -- a 5x5 box with the notch cut out of one side
    end
    local cShape = floorsWithHole(-3, -3, 8, 8, C)
    cells = floors.shaftCells(0, 0, cShape)
    check(cells and #cells == #C and #C == 25 - 12, 'a C of squares (' .. #C .. ' cells): all of it')
    got = set(cells)
    check(not got[k(2, 2)] and not got[k(3, 1)] and got[k(0, 2)] and got[k(4, 0)] and got[k(4, 4)], 'the notch is not in it, both arms are')
    check(#floors.shaftCells(4, 4, cShape) == #C, 'from the end of an arm: the same C')
    local ring = {}
    for _, c in ipairs(block(0, 0, 5, 4)) do
        if not (c[1] >= 1 and c[1] <= 3 and c[2] >= 1 and c[2] <= 2) then ring[#ring + 1] = c end
    end
    check(#floors.shaftCells(0, 0, floorsWithHole(-3, -3, 8, 8, ring)) == #ring and #ring == 14, 'a ring of squares around a hub of floor: 14 cells')
    local L = block(0, 0, 2, 6)
    for _, c in ipairs(block(2, 0, 3, 2)) do L[#L + 1] = c end
    check(#floors.shaftCells(1, 5, floorsWithHole(-3, -3, 8, 9, L)) == 18, 'an L: 18 cells')

    -- no shaft: nothing around, a floor over the platform, a yard walled on one side only
    local why2
    cells, why2 = floors.shaftCells(0, 0, { above = {}, sides = {}, points = {} })
    check(cells == nil and why2, 'open ground: no shaft')
    cells = floors.shaftCells(1, 1, floorsWithHole(-3, -3, 8, 8, block(3, 3, 2, 2)))
    check(cells == nil, 'a platform under a floor: no shaft')
    local oneWall = { above = {}, sides = {}, points = {} }
    for i = 0, 3 do oneWall.sides['y' .. k(i, -1)] = true end
    check(floors.shaftCells(1, 0, oneWall) == nil, 'a wall on one side only is not a shaft')
    local two = floorsWithHole(-3, -3, 8, 8, block(0, 0, 8, 8))
    check(floors.shaftCells(0, 0, two, 60) == nil, 'a big yard (64 cells) with floors around: too big')

    -- a frame of walls at the platform's level, its 4th side open to drive in
    local frame = { above = {}, sides = {}, points = {} }
    for j = 0, 3 do frame.sides['x' .. k(-1, j)] = true frame.sides['x' .. k(2, j)] = true end
    for i = 0, 2 do frame.sides['y' .. k(i, -1)] = true end
    cells = floors.shaftCells(1, 1, frame)
    got = set(cells or {})
    check(cells and #cells == 12 and got[k(1, 3)] and not got[k(1, 4)], 'three walls and an open end: the 3x4 inside them, not the cells beyond the opening')
    -- closed on all four: the same, and a wall across it cuts it in two
    for i = 0, 2 do frame.sides['y' .. k(i, 3)] = true end
    check(#floors.shaftCells(1, 1, frame) == 12, 'closed on 4 sides: the same 12')
    local cut = { above = frame.above, sides = {}, points = {} }
    for key2 in pairs(frame.sides) do cut.sides[key2] = true end
    for i = 0, 2 do cut.sides['y' .. k(i, 1)] = true end -- a wall across between rows 1 and 2
    check(#floors.shaftCells(1, 0, cut) == 6 and #floors.shaftCells(1, 3, cut) == 6, 'a wall right across: two shafts of 6, each the platform\'s side')

    -- pillars at both ends of a side close it
    local pillars = { above = {}, sides = {}, points = {} }
    for _, c in ipairs({ { -1, -1 }, { 0, -1 }, { 1, -1 }, { -1, 0 }, { 1, 0 }, { -1, 1 }, { 0, 1 }, { 1, 1 } }) do pillars.points[k(c[1], c[2])] = true end
    check(#(floors.shaftCells(0, 0, pillars) or {}) == 4, 'pillars on every corner round 2x2 cells: 4 cells')
    -- something standing inside the shaft vetoes it: a wall between two cells joined another way, a pillar on an inner corner
    local inner = floorsWithHole(-3, -3, 8, 8, block(0, 0, 3, 3))
    inner.sides['x' .. k(0, 0)] = true
    local vetoed, reason = floors.shaftCells(1, 1, inner)
    check(vetoed == nil and reason:find('inside', 1, true), 'a wall inside the opening: no shaft')
    local post = floorsWithHole(-3, -3, 8, 8, block(0, 0, 3, 3))
    post.points[k(0, 0)] = true
    check(floors.shaftCells(1, 1, post) == nil, 'a pillar on a corner between four of its cells: no shaft')
    local edgePost = floorsWithHole(-3, -3, 8, 8, block(0, 0, 3, 3))
    edgePost.points[k(2, 1)] = true -- on its outline (the corner of cells 2,1 / 3,1 / 2,2 / 3,2: two are floor)
    check(#floors.shaftCells(1, 1, edgePost) == 9, 'a pillar on its outline does not matter')

    -- cellsDistance: the distance to the nearest of the cells, 0 on one
    local squares = { { x = 0, y = 0 }, { x = 512, y = 0 }, { x = 512, y = 512 } }
    check(floors.cellsDistance(squares, { x = 700, y = 600 }, 0, 256) == 0, 'cellsDistance: on a cell is 0')
    check(math.abs(floors.cellsDistance(squares, { x = 100, y = 512 }, 0, 256) - 156) < 1e-9, 'cellsDistance: in the notch of an L, 156 cm from the nearest cell')
    check(floors.rectDistance({ x = 100, y = 512 }, { x = 256, y = 256 }, 0, 512, 512) == 0, 'whereas the L\'s bounding box would hold that point')
end

-- ---- variable cars: the shaft of triangles ----------------------------------------------------------------------------------
do
    local function id(t) return string.format('%.0f,%.0f', t.x, t.y) end
    -- the triangles within `depth` edges of c0, each { t, depth }
    local function lattice(c0, depth)
        local list, seen = { { t = c0, depth = 0 } }, { [id(c0)] = true }
        local at = 1
        while at <= #list do
            local e = list[at]
            at = at + 1
            if e.depth < depth then
                for edge = 0, 2 do
                    local n = floors.triNeighbour(e.t, edge, SIDE)
                    if not seen[id(n)] then
                        seen[id(n)] = true
                        list[#list + 1] = { t = n, depth = e.depth + 1 }
                    end
                end
            end
        end
        return list
    end
    local function footprint(t) return { x = t.x, y = t.y, yaw = t.yaw, tri = true } end
    -- the floors above everything within `depth` edges of c0 that `keep` does not hold
    local function above(c0, depth, keep)
        local out = {}
        for _, e in ipairs(lattice(c0, depth)) do
            if not keep(e) then out[#out + 1] = footprint(e.t) end
        end
        return out
    end

    local c0 = { x = 3000, y = -2000, yaw = 40 }
    -- an opening of one triangle and its three neighbours (4): the middle one's as well
    local four = above(c0, 6, function(e) return e.depth <= 1 end)
    local tris = floors.triShaft(c0, four, SIDE)
    check(tris and #tris == 4 and tris[1] == c0, 'an opening of 4 triangles: 4, the platform\'s triangle first')
    local sid = {}
    for _, t in ipairs(tris) do sid[id(t)] = true end
    for _, e in ipairs(lattice(c0, 1)) do check(sid[id(e.t)], 'the opening\'s triangle ' .. id(e.t)) end
    local fromNeighbour = floors.triShaft(floors.triNeighbour(c0, 2, SIDE), four, SIDE)
    check(fromNeighbour and #fromNeighbour == 4, 'from another of them: the same 4')

    -- a ring of triangles around a hub of floor (the triangles within 1 edge of the platform's): the ones 2 to 4 edges
    -- out stay open, floors above the rest; its size is what a flood of those open triangles reaches
    local ringFloors = above(c0, 8, function(e) return e.depth >= 2 and e.depth <= 4 end)
    local open2, ringStart = {}, nil
    for _, e in ipairs(lattice(c0, 4)) do
        if e.depth >= 2 then
            open2[id(e.t)] = e.t
            ringStart = ringStart or e.t
        end
    end
    local reached, queue = { [id(ringStart)] = true }, { ringStart }
    for _, t in ipairs(queue) do
        for edge = 0, 2 do
            local n = floors.triNeighbour(t, edge, SIDE)
            if open2[id(n)] and not reached[id(n)] then
                reached[id(n)] = true
                queue[#queue + 1] = n
            end
        end
    end
    local expected = #queue
    local ringShaft = floors.triShaft(ringStart, ringFloors, SIDE)
    check(ringShaft and #ringShaft == expected and expected > 20, 'a ring of triangles around a hub of floor (' .. expected .. '): all of it')
    local hubs = 0
    for _, t in ipairs(ringShaft or {}) do for _, e in ipairs(lattice(c0, 1)) do if id(t) == id(e.t) then hubs = hubs + 1 end end end
    check(hubs == 0, 'and none of the hub')

    -- nothing closes it: open ground, a floor over the platform
    local open, why = floors.triShaft(c0, {}, SIDE)
    check(open == nil and why:find('60', 1, true), 'no floors above: it leaks, no shaft')
    check(floors.triShaft(c0, { footprint(c0) }, SIDE) == nil, 'a floor over the platform: no shaft')
    -- an opening of exactly 60 and of 61
    local function opening(n) -- the first n triangles of the lattice from c0 stay open
        local keep, count = {}, 0
        for _, e in ipairs(lattice(c0, 12)) do
            count = count + 1
            if count <= n then keep[id(e.t)] = true end
        end
        return above(c0, 12, function(e) return keep[id(e.t)] end)
    end
    local sixty = floors.triShaft(c0, opening(60), SIDE)
    check(sixty and #sixty == 60, 'an opening of 60 triangles: 60')
    check(floors.triShaft(c0, opening(61), SIDE) == nil, 'of 61: none')

    -- coverIndex answers as covered does, over tiles and triangles in any direction
    local mixed = {}
    for n = 1, 40 do
        mixed[n] = { x = (n * 397) % 3000 - 1500, y = (n * 811) % 3000 - 1500, yaw = n * 37 % 360, tri = n % 3 == 0 }
    end
    local index, agree = floors.coverIndex(mixed, SIDE), true
    for x = -1800, 1800, 130 do
        for y = -1800, 1800, 130 do
            if index({ x = x, y = y }) ~= floors.covered({ x = x, y = y }, mixed, SIDE) then agree = false end
        end
    end
    check(agree, 'the cover index and floors.covered say the same at every point of a grid over 40 mixed pieces')
end

-- ---- squares and triangles together (mixedShaft) ----
-- The real shaft of the user's Sardaukar base (2026-12-21): a ring of 5 squares and 8 triangles, the squares turned 30 degrees from the
-- triangles. fixtures/sardaukar_shaft.lua holds every floor, wall and pillar within 30 m of it, read in the game: { kind, x, y, z, yaw }.
do
    local data = dofile(here .. '/fixtures/sardaukar_shaft.lua')
    local PZ = 5546 -- the platform's height; the floor it stands on is 386 cm lower, the floors above 766 cm higher
    local level, above, walls, posts = {}, {}, {}, {}
    for _, e in ipairs(data) do
        local kind, x, y, z, yaw = table.unpack(e)
        local dz = z - PZ
        local p = { x = x, y = y, yaw = yaw, tri = kind == 'wedge' }
        if (kind == 'tile' or kind == 'wedge') and math.abs(z - 5160) < 60 then level[#level + 1] = p end
        if (kind == 'tile' or kind == 'wedge') and dz > 100 and dz <= 1600 then above[#above + 1] = p end
        if kind == 'wall' and dz >= -60 and dz <= 200 then walls[#walls + 1] = { x = x, y = y } end
        if kind == 'pillar' and dz >= -60 and dz <= 200 then posts[#posts + 1] = { x = x, y = y } end
    end
    local function shaft(start, w, a, po, max) return floors.mixedShaft(start, level, a or above, w or walls, po or posts, 512, max or 60) end
    local function kinds(list)
        local sq, tr = 0, 0
        for _, t in ipairs(list) do if t.tri then tr = tr + 1 else sq = sq + 1 end end
        return sq, tr
    end
    local function key(t) return string.format('%.1f,%.1f', t.x, t.y) end
    local levelAt = {} -- the platform's piece is one of the level's own tables
    for _, t in ipairs(level) do levelAt[key(t)] = t end

    -- found from any of its pieces: the same 13, the one the platform stands on first
    local region, members
    for _, t in ipairs(level) do
        region = region or shaft(t)
    end
    check(region and #region == 13, 'the Sardaukar shaft: 13 pieces')
    local sq, tr = kinds(region)
    check(sq == 5 and tr == 8, 'the Sardaukar shaft: 5 squares and 8 triangles')
    members = {}
    for _, t in ipairs(region) do members[key(t)] = true end
    local starts = 0
    for _, t in ipairs(region) do
        local found = shaft(levelAt[key(t)])
        local same = found and #found == 13 and key(found[1]) == key(t) and found[1].tri == t.tri
        for _, f in ipairs(found or {}) do same = same and members[key(f)] end
        check(same, 'the Sardaukar shaft from its ' .. (t.tri and 'triangle' or 'square') .. ' at ' .. key(t) .. ': the same 13, the platform\'s own piece first')
        starts = starts + 1
    end
    check(starts == 13, 'every one of the 13 pieces was tried as the platform\'s')
    -- a piece of the base that is not in the shaft has a floor above it
    local outside = 0
    for _, t in ipairs(level) do
        if not members[key(t)] then
            local none, why = shaft(t)
            check(none == nil and why and why:find('above', 1, true), 'the level piece at ' .. key(t) .. ' outside the shaft: no shaft, a floor above it')
            outside = outside + 1
        end
    end
    check(outside == #level - 13, 'every other piece at the level was tried')

    local start = levelAt[key(region[1])]
    -- no floors above: nothing shuts the sides that have a piece across, so the shaft leaks out
    local none, why = shaft(start, nil, {})
    check(none == nil and why == 'a side of the shaft is open', 'no floors above the shaft: a side of it is open')
    -- the opening: 13 pieces, no more
    local capped, whyCap = shaft(start, nil, nil, nil, 12)
    check(capped == nil and whyCap == 'more than 12 tiles', 'a cap of 12: the 13 pieces are too many')
    check(#shaft(start, nil, nil, nil, 13) == 13, 'a cap of 13: the 13 pieces are fine')
    -- walls: those on the shaft's outside change nothing, one on a side between two of its pieces is a wall inside it
    check(#shaft(start, {}) == 13, 'the walls round the shaft are not needed where a floor above shuts it')
    local function side(a, b) -- the middle of the side where pieces a and b touch (a side is half a tile from a square's middle, an inradius from a triangle's)
        local ra, rb = a.tri and 512 / (2 * math.sqrt(3)) or 256, b.tri and 512 / (2 * math.sqrt(3)) or 256
        local d = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
        if math.abs(d - ra - rb) > 1 then return nil end
        return { x = a.x + (b.x - a.x) * ra / (ra + rb), y = a.y + (b.y - a.y) * ra / (ra + rb) }
    end
    local joins, shown = 0, 0
    for i, a in ipairs(region) do
        for j = i + 1, #region do
            local at = side(a, region[j])
            if at then
                joins = joins + 1
                local w = { table.unpack(walls) }
                w[#w + 1] = at
                local res, reason = shaft(start, w)
                if res == nil and reason == 'a wall stands inside it' then shown = shown + 1 end
            end
        end
    end
    check(joins >= 12 and shown == joins, 'a wall on any of the ' .. joins .. ' sides between two pieces of the shaft: a wall stands inside it (' .. shown .. ')')
    -- pillars: one on a corner that the shaft's pieces fill the whole turn round is inside it, one on a corner at its edge is not
    local corners = {}
    for _, t in ipairs(region) do
        local list, angle = {}, 60
        if t.tri then
            list = floors.triVertices(t, 512)
        else
            angle = 90
            for k = 0, 3 do
                local a = math.rad(t.yaw + 45 + 90 * k)
                list[#list + 1] = { x = t.x + 512 / math.sqrt(2) * math.cos(a), y = t.y + 512 / math.sqrt(2) * math.sin(a) }
            end
        end
        for _, c in ipairs(list) do
            local hit
            for _, k in ipairs(corners) do if (k.x - c.x) ^ 2 + (k.y - c.y) ^ 2 < 25 then hit = k end end
            if not hit then hit = { x = c.x, y = c.y, sum = 0 } corners[#corners + 1] = hit end
            hit.sum = hit.sum + angle
        end
    end
    local inner, edge
    for _, k in ipairs(corners) do
        if k.sum >= 360 - 1e-6 then inner = inner or k else edge = edge or k end
    end
    check(inner and edge, 'the shaft has a corner inside it and corners at its edge')
    local res, reason = shaft(start, nil, nil, { { x = inner.x + 3, y = inner.y - 4 } })
    check(res == nil and reason == 'a pillar stands inside it', 'a pillar on a corner inside the shaft: it stands inside it')
    check(#shaft(start, nil, nil, { { x = edge.x, y = edge.y } }) == 13, 'a pillar on a corner at the edge of the shaft: the shaft is as before')
    check(#shaft(start, nil, nil, { { x = inner.x + 30, y = inner.y } }) == 13, 'a pillar 30 cm off a corner is not on it')

    -- the distance to a car of squares and triangles, and how far it reaches
    local x0, y0 = 1000, 2000
    local car = { { x = x0, y = y0, yaw = 0 }, { x = x0 + 256 + 512 / (2 * math.sqrt(3)), y = y0, yaw = 90, tri = true } }
    check(near(floors.piecesDistance(car, { x = x0, y = y0 }, 512), 0), 'the distance on a square of the car is 0')
    check(near(floors.piecesDistance(car, { x = x0 + 256 + 100, y = y0 }, 512), 0), 'and on its triangle')
    check(near(floors.piecesDistance(car, { x = x0, y = y0 + 256 + 120 }, 512), 120), '120 cm past a square\'s side: 120')
    check(floors.piecesDistance(car, { x = x0 - 256 - 50, y = y0 }, 512) > 49.99 and floors.piecesDistance(car, { x = x0 - 256 - 50, y = y0 }, 512) < 50.01, '50 cm beyond the car\'s far side: 50')
    check(near(floors.radius({ car[1] }, x0, y0, 512), 512 / math.sqrt(2)), 'a square reaches 362 cm from its middle (its corners)')
    check(near(floors.radius({ { x = x0, y = y0, yaw = 45 } }, x0, y0, 512), 512 / math.sqrt(2)), 'turned or not')
    check(near(floors.radius({ { x = x0, y = y0, yaw = 0, tri = true } }, x0, y0, 512), 512 / math.sqrt(3)), 'a triangle reaches 295 cm from its middle')
    check(floors.radius(car, x0, y0, 512) > 512 / math.sqrt(2) + 100, 'the car\'s reach from the square\'s middle is farther than the square\'s own corners')
end

-- railings round a car (1.4.0): one on every side of a piece that no other piece touches, pivot on the side's middle, +Y face outward
do
    local SIDE, R = 512, 512 / (2 * math.sqrt(3))
    local function around(pieces) -- every railing's outside is off the car and its inside on it: 40 cm either way of its pivot
        for _, r in ipairs(floors.railSpots(pieces, SIDE)) do
            local a = math.rad(r.yaw + 90)
            local out = floors.piecesDistance(pieces, { x = r.x + 40 * math.cos(a), y = r.y + 40 * math.sin(a) }, SIDE)
            local inn = floors.piecesDistance(pieces, { x = r.x - 40 * math.cos(a), y = r.y - 40 * math.sin(a) }, SIDE)
            if not (out > 5 and inn == 0 and floors.piecesDistance(pieces, { x = r.x, y = r.y }, SIDE) < 0.01) then return false end
        end
        return true
    end
    local function lattice(w, h, x0, y0, yaw, skip) -- w x h squares turned by yaw, the first at (x0, y0), without the ones skip says
        local list, c, s = {}, math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
        for i = 0, w - 1 do
            for j = 0, h - 1 do
                if not (skip and skip(i, j)) then list[#list + 1] = { x = x0 + SIDE * (i * c - j * s), y = y0 + SIDE * (i * s + j * c), yaw = yaw } end
            end
        end
        return list
    end
    local function has(list, x, y, yaw)
        for _, r in ipairs(list) do
            if near(r.x, x) and near(r.y, y) and near((r.yaw - yaw + 180) % 360 - 180, 0) then return true end
        end
        return false
    end

    -- one square: its four sides, the +Y face of each pointing out (yaw = the side's outward direction - 90)
    local one = floors.railSpots({ { x = 1000, y = 2000, yaw = 0 } }, SIDE)
    check(#one == 4 and has(one, 1256, 2000, 270) and has(one, 1000, 2256, 0) and has(one, 744, 2000, 90) and has(one, 1000, 1744, 180),
        'a square gets 4 railings, on its side middles, turned so their +Y faces out')
    check(one[1].piece == 1, 'each railing says which piece it stands on')
    check(around({ { x = 1000, y = 2000, yaw = 0 } }), 'the outside of a square\'s railings is off it, the inside on it')
    -- squares side by side share a side: 2x2 has 8
    check(#floors.railSpots(lattice(2, 2, 0, 0, 0), SIDE) == 8 and around(lattice(2, 2, 0, 0, 0)), 'a 2x2 car: 8 railings, none between its tiles')
    do -- railRise: how far up the railings are, over a ride (they rise over the first span, sink over the last)
        local up, down = floors.railRise(0, 4, 0.5), floors.railRise(4, 4, 0.5)
        check(up == 0 and down == 0, 'railRise: down at the start and at the stop')
        check(floors.railRise(0.5, 4, 0.5) == 1 and floors.railRise(2, 4, 0.5) == 1 and floors.railRise(3.5, 4, 0.5) == 1, 'railRise: standing from the end of the rise to the start of the sink')
        check(near(floors.railRise(0.25, 4, 0.5), 0.5) and near(floors.railRise(3.75, 4, 0.5), 0.5), 'railRise: eased, half way up at a quarter second, and half way down at the same distance from the stop')
        local rising, sinking = true, true
        for k = 1, 50 do
            rising = rising and floors.railRise(k * 0.01, 4, 0.5) >= floors.railRise((k - 1) * 0.01, 4, 0.5)
            sinking = sinking and floors.railRise(3.5 + k * 0.01, 4, 0.5) <= floors.railRise(3.5 + (k - 1) * 0.01, 4, 0.5)
        end
        check(rising and sinking, 'railRise: never goes the wrong way')
        check(floors.railRise(1, 1, 0.5) == 0 and floors.railRise(0.5, 1, 0.5) == 1 and near(floors.railRise(0.3, 1, 0.5), floors.railRise(0.7, 1, 0.5)),
            'railRise: a ride of 1 s (the shortest): up at the middle, symmetric')
        check(floors.railRise(-1, 4, 0.5) == 0 and floors.railRise(9, 4, 0.5) == 0, 'railRise: before the start and after the stop it is down')
    end
    do -- each spot carries its side's outward unit normal (the railing is moved in against it), and yaw is that normal turned 90 degrees
        local ok = true
        for _, r in ipairs(floors.railSpots({ { x = 1000, y = 2000, yaw = 30 }, { x = 1000, y = 2512, yaw = 30, tri = true } }, SIDE)) do
            ok = ok and math.abs(r.nx ^ 2 + r.ny ^ 2 - 1) < 1e-9
                and math.abs(((math.deg(math.atan(r.ny, r.nx)) - 90) - r.yaw + 180) % 360 - 180) < 1e-6
        end
        check(ok, 'railSpots: nx, ny is a unit outward normal and yaw = its angle - 90')
        local sq = floors.railSpots({ { x = 1000, y = 2000, yaw = 0 } }, SIDE)
        check(near(sq[1].nx, 1) and near(sq[1].ny, 0) and near(sq[3].nx, -1) and near(sq[3].ny, 0), 'a square at yaw 0: its sides face +X, +Y, -X, -Y')
    end
    check(#floors.railSpots(lattice(6, 10, 500, -300, 0), SIDE) == 32 and around(lattice(6, 10, 500, -300, 0)), 'a 6x10 car: 32')
    check(#floors.railSpots(lattice(3, 5, 0, 0, 30), SIDE) == 16 and around(lattice(3, 5, 0, 0, 30)), 'turned 30 degrees: the same 16, still outward')
    check(has(floors.railSpots({ { x = 0, y = 0, yaw = 30 } }, SIDE), 256 * math.cos(math.rad(30)), 256 * math.sin(math.rad(30)), -60),
        'a square turned 30 degrees: its +X side is at 30 degrees and its railing is turned to -60')
    -- a ring (a hole in the middle) and a C: the sides round the hole get railings too
    local ring = lattice(3, 3, 0, 0, 0, function(i, j) return i == 1 and j == 1 end)
    check(#floors.railSpots(ring, SIDE) == 16 and around(ring), 'a ring of 8 squares: 12 outside and 4 round the hole, the hole\'s faces out of the car')
    local C = lattice(3, 3, 0, 0, 0, function(i, j) return i == 2 and j == 1 end)
    check(#floors.railSpots(C, SIDE) == 14 and around(C), 'a C of 8 squares: 14')
    -- a triangle (apex toward -Y at yaw 0): its base faces +Y, the other two sides 210 and 330 degrees
    local tri = floors.railSpots({ { x = 0, y = 0, yaw = 0, tri = true } }, SIDE)
    check(#tri == 3 and has(tri, 0, R, 0) and has(tri, R * math.cos(math.rad(210)), R * math.sin(math.rad(210)), 120)
        and has(tri, R * math.cos(math.rad(330)), R * math.sin(math.rad(330)), 240), 'a triangle gets 3 railings, at 147.8 cm from its middle, facing out')
    check(around({ { x = 0, y = 0, yaw = 0, tri = true } }), 'the outside of a triangle\'s railings is off it')
    -- the big triangle of 4 (the triangle's neighbours across its three sides, as game.lua lays them): 3 x 2 sides
    local T = 2 * R
    local big = { { x = 0, y = 0, yaw = 0, tri = true }, { x = 0, y = T, yaw = 180, tri = true },
        { x = -256, y = -R, yaw = 180, tri = true }, { x = 256, y = -R, yaw = 180, tri = true } }
    check(#floors.railSpots(big, SIDE) == 6 and around(big), '4 triangles making a bigger one: 6 railings, none between them')
    -- a square with a triangle on one side (the join the mixed shafts make): 4 + 3 - 2 = 5
    local pair = { { x = 0, y = 0, yaw = 0 }, { x = 256 + R, y = 0, yaw = 90, tri = true } }
    check(#floors.railSpots(pair, SIDE) == 5 and around(pair), 'a square and a triangle sharing a side: 5 railings, none on the shared side')
    local split = { { x = 0, y = 0, yaw = 0 }, { x = 2000, y = 0, yaw = 0 } }
    check(#floors.railSpots(split, SIDE) == 8, 'two pieces far apart: 4 each')
    check(#floors.railSpots({}, SIDE) == 0, 'no piece, no railing')
end

return passed .. ' checks passed'
