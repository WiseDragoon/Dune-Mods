-- Tests for Scripts/maps.lua. Pure Lua 5.4: lua5.4 Portals/tests/maps_test.lua
local here = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local maps = dofile(here .. '/../Scripts/maps.lua')

local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

-- the map a world name is
check(maps.key('World /Game/Dune/Maps/Arrakis/SOC_1/Survival_1.Survival_1') == 'Survival_1', 'the key of Hagga Basin')
check(maps.key('World /Game/Dune/Maps/Arrakis/PolarCap_1/PolarCap_1.PolarCap_1') == 'PolarCap_1', 'the key of the Polar Cap')
check(maps.key('/Game/Dune/Maps/Arrakis/PolarCap_1/PolarCap_1') == 'PolarCap_1', 'a path with no object name')
check(maps.key(nil) == nil and maps.key('') == nil, 'nothing is no map')
check(maps.label('Survival_1') == 'Hagga Basin' and maps.label('PolarCap_1') == 'Polar Sink' and maps.label('DeepDesert_1') == 'Deep Desert' and maps.label('Overmap') == 'Overmap', 'labels: the game\'s names, else the key')

local function portal(id, name, o)
    o = o or {}
    return { id = id, name = name, x = o.x or 100, y = o.y or 200, z = o.z or 300,
        gate = { x = o.x or 100, y = o.y or 200, z = 288, fx = 0.6, fy = -0.8, half = 384, height = 800, yaw = -53.13 },
        built = o.built ~= false, powered = o.powered ~= false }
end
local arrivals = {
    { name = 'Overland_to_PolarCap_N1', x = 136413, y = -192898, z = 5576 }, { name = 'Overland_to_PolarCap_E1', x = 185612, y = -100759, z = 1233 },
    { name = 'Overland_to_PolarCap_W1', x = -193214, y = -74315, z = 1420 }, { name = 'TheFacility_to_PolarCap_W1', x = 47607, y = 118152, z = 15260 },
}

-- publishing and reading back
local text = maps.publish('', 'Survival_1', { portal('13 4 1', 'Landing pads', { x = 1300, y = 447 }), portal('-15 -18 0', '', { built = false, powered = false }) }, {})
local back = maps.parse(text)
check(back.Survival_1 and #back.Survival_1.portals == 2 and #back.Survival_1.arrivals == 0, 'the section has its two portals')
local first = back.Survival_1.portals[1]
check(first.id == '-15 -18 0' and first.name == '' and first.built == false and first.powered == false, 'sorted by place; an empty name, a shut and unpowered portal')
local second = back.Survival_1.portals[2]
check(second.id == '13 4 1' and second.name == 'Landing pads' and second.built and second.powered, 'a named portal that works')
check(second.x == 1300 and second.y == 447 and second.z == 300 and second.gate.z == 288 and second.gate.half == 384 and second.gate.height == 800, 'the numbers come back')
check(math.abs(second.gate.fx - 0.6) < 1e-4 and math.abs(second.gate.fy + 0.8) < 1e-4 and math.abs(second.gate.yaw + 53.13) < 0.01, 'the front and its yaw')

-- another map writes its own section; the first one is kept; arrivals are kept when a map publishes none
text = maps.publish(text, 'PolarCap_1', { portal('7 7 7', 'Ice base') }, arrivals)
back = maps.parse(text)
check(#back.Survival_1.portals == 2 and #back.PolarCap_1.portals == 1 and #back.PolarCap_1.arrivals == 4, 'both sections are there')
local again = maps.publish(text, 'PolarCap_1', { portal('7 7 7', 'Ice base'), portal('8 8 8', 'Cave') })
back = maps.parse(again)
check(#back.PolarCap_1.portals == 2 and #back.PolarCap_1.arrivals == 4, 'publishing no arrival points keeps the section\'s')
check(maps.publish(text, 'PolarCap_1', { portal('7 7 7', 'Ice base') }, arrivals) == text, 'the same state writes the same text')
back = maps.parse(maps.publish(text, 'PolarCap_1', {}, nil))
check(#back.PolarCap_1.portals == 0 and #back.PolarCap_1.arrivals == 4, 'a map with no portals left has an empty list (its arrival points stay)')

-- bad lines are skipped
local bad = maps.parse('[A]\nportal | only | three\nportal | x | n | 1 | 2 | 3 | 4 | 5 | 6 | a | b | c | d | e | 1 | 1\narrival | n | 1\nnonsense\n[B]\n')
check(#bad.A.portals == 0 and #bad.A.arrivals == 0 and bad.B and #bad.B.portals == 0, 'lines that do not parse are skipped, an empty section stays')
check(next(maps.parse('portal | a | b | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 1 | 1')) == nil, 'a portal line before any section is ignored')

-- the portals of the other maps
local list = maps.remote(maps.parse(text), 'Survival_1')
check(#list == 1 and list[1].id == 'PolarCap_1:7 7 7' and list[1].place == '7 7 7' and list[1].map == 'PolarCap_1' and list[1].remote, 'from Hagga Basin the Polar Cap portal is listed')
check(list[1].label == 'Polar Sink' and list[1].built and list[1].powered and list[1].fuel == 0 and list[1].gate.half == 384 and #list[1].arrivals == 4, 'with its label, state, gate and the map\'s arrival points')
list = maps.remote(maps.parse(text), 'PolarCap_1')
check(#list == 2 and list[1].map == 'Survival_1' and list[2].map == 'Survival_1', 'from the Polar Cap the two Hagga portals')
check(#maps.remote(maps.parse(text), 'DeepDesert_1') == 3, 'from a map with no section all three')

-- the arrival points a portal uses: the list read in game when the map has one, else the shipped list (a map whose arrival points were never loaded
-- while the mod looked: the Deep Desert entered by taxi, 2026-12-13)
local shipped = dofile(here .. '/../Scripts/arrival_points.lua')
check(shipped.DeepDesert_1 and shipped.PolarCap_1 and shipped.Survival_1, 'the three maps are shipped')
for key, points in pairs(shipped) do
    check(#points > 0, key .. ' ships points')
    for _, point in ipairs(points) do
        check(point.name:sub(1, 12) == 'Overland_to_' and maps.placed(point.x, point.y, point.z), key .. ' ' .. point.name .. ': an entry point with a place')
    end
end
check(maps.nearest(shipped.DeepDesert_1, -533, -232365).name == 'Overland_to_DeepDesert1_S2', 'the shipped list answers the Deep Desert portal of the taxi test (nearest: S2)')
local sections = maps.parse(text)
check(maps.arrivalsOf(sections, 'PolarCap_1', shipped) == sections.PolarCap_1.arrivals, 'the list read in game comes first')
check(maps.arrivalsOf(sections, 'Survival_1', shipped) == shipped.Survival_1, 'a section with no arrival points uses the shipped list')
check(maps.arrivalsOf(sections, 'DeepDesert_1', shipped) == shipped.DeepDesert_1, 'a map with no section uses the shipped list')
check(#maps.arrivalsOf(sections, 'DeepDesert_1', nil) == 0 and #maps.arrivalsOf(sections, 'Nowhere_1', shipped) == 0, 'no list at all: none')
local deep = maps.parse(maps.publish(text, 'DeepDesert_1', { portal('-5 -2324 38', 'Core') }, nil)) -- published with no arrival point loaded
list = maps.remote(deep, 'Survival_1', shipped)
local core
for _, p in ipairs(list) do if p.map == 'DeepDesert_1' then core = p end end
check(core and core.arrivals == shipped.DeepDesert_1 and #core.arrivals == 6, 'a Deep Desert portal published with none loaded travels by the shipped points')
core = nil
for _, p in ipairs(maps.remote(deep, 'Survival_1')) do if p.map == 'DeepDesert_1' then core = p end end
check(core and #core.arrivals == 0, 'with no shipped list given, the section\'s own list: none')
text = maps.publish(maps.serialize(deep), 'DeepDesert_1', { portal('-5 -2324 38', 'Core') }, { shipped.DeepDesert_1[1], shipped.DeepDesert_1[3] }) -- a later visit finds two of the six
deep = maps.parse(text)
check(#deep.DeepDesert_1.arrivals == 2 and maps.arrivalsOf(deep, 'DeepDesert_1', shipped) == deep.DeepDesert_1.arrivals, 'a visit that finds any point replaces the whole list, and it is used first')
text = maps.publish(text, 'DeepDesert_1', { portal('-5 -2324 38', 'Core') }, nil) -- a visit that finds none
check(#maps.parse(text).DeepDesert_1.arrivals == 2, 'a visit that finds none leaves the saved list')

-- an arrival point the game has not placed yet reads 0, 0, 0 and is not one (the Deep Desert's, 2026-12-12)
check(maps.placed(683470, 1053570, 18060) and maps.placed(0, 5, 0) and not maps.placed(0, 0, 0), 'a point at 0, 0, 0 is not placed yet; one with any other coordinate is')

-- the arrival point nearest to a place
local a = maps.nearest(arrivals, 130000, -190000)
check(a and a.name == 'Overland_to_PolarCap_N1', 'nearest on the ground plan')
a = maps.nearest(arrivals, 47607, 118152)
check(a and a.name ~= 'TheFacility_to_PolarCap_W1', 'a dungeon\'s return point is never taken, even when it is the nearest')
check(maps.nearest({}, 0, 0) == nil and maps.nearest(nil, 0, 0) == nil, 'none known: nil')
check(maps.nearest({ { name = 'TheFacility_to_PolarCap_W1', x = 0, y = 0, z = 0 } }, 0, 0) == nil, 'only a return point known: nil')

print(string.format('maps_test: %d checks passed', passed))
