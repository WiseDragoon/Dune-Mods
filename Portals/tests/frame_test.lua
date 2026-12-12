-- Tests for Scripts/frame.lua and Scripts/gate.lua. Pure Lua 5.4: lua5.4 Portals/tests/frame_test.lua
local here = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local frame = dofile(here .. '/../Scripts/frame.lua')
local gate = dofile(here .. '/../Scripts/gate.lua')

local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end

-- invented numbers: the real ones come from the probes (research/probe2_meshes.lua)
local cfg = { pillarHeight = 384, tile = 512, arcRise = 0, tol = 25, yawTol = 6, maxSpan = 4, maxPillars = 4,
    pillarWidth = 80, arcThickness = 60 }

local function pillar(x, y, z) return { x = x, y = y, z = z } end
local function arc(x, y, z, yaw) return { x = x, y = y, z = z, yaw = yaw } end

-- ---- stacks -------------------------------------------------------------------------------------------------------
local st = frame.stacks({ pillar(0, 0, 0), pillar(3, -2, 384), pillar(0, 0, 770), pillar(900, 0, 0) }, cfg)
check(#st == 2, 'two columns of pillars')
local s0 = st[1].x == 0 and st[1] or st[2]
check(s0.n == 3, 'three pillars stacked (the third is 2 cm out of place, within the tolerance)')
check(near(s0.top, 1152), 'the stack tops out at three pillar heights')
local float = frame.stacks({ pillar(0, 0, 0), pillar(0, 0, 900) }, cfg)
check(#float == 2 and float[1].n == 1 and float[2].n == 1, 'a pillar floating above a gap is a stack of its own, not part of the one below')
check(#frame.stacks({}, cfg) == 0, 'no pillars, no stacks')

-- ---- a frame -----------------------------------------------------------------------------------------------------
-- two stacks of two pillars, one tile apart along +X, one arc over the gap at the top (z = 768)
local pillars = { pillar(0, 0, 0), pillar(0, 0, 384), pillar(512, 0, 0), pillar(512, 0, 384) }
local arcs = { arc(256, 0, 768, 0) }
local frames = frame.find(pillars, arcs, cfg)
check(#frames == 1, 'one portal frame')
local f = frames[1]
check(near(f.x, 256) and near(f.y, 0) and near(f.z, 0), 'its floor point is the middle of the gap')
check(f.tiles == 1 and f.n == 2 and near(f.width, 512) and near(f.height, 768), 'one tile wide, two pillars high')
check(near(f.yaw, 0), 'from stack a to stack b along +X')

check(#frame.find(pillars, {}, cfg) == 0, 'no arc: no frame')
check(#frame.find(pillars, { arc(256, 0, 700, 0) }, cfg) == 0, 'an arc too low is not on the pillars')
check(#frame.find(pillars, { arc(256, 0, 768, 90) }, cfg) == 0, 'an arc turned across the gap is not a span')
check(#frame.find(pillars, { arc(256, 60, 768, 0) }, cfg) == 0, 'an arc off to the side is not a span')
check(#frame.find(pillars, { arc(256, 0, 768, 180) }, cfg) == 1, 'an arc has no front: yaw 180 spans as well as 0')
local uneven = frame.find({ pillar(0, 0, 0), pillar(512, 0, 0), pillar(0, 0, 384) }, { arc(256, 0, 384, 0) }, cfg)
check(#uneven == 1 and uneven[1].n == 1 and near(uneven[1].height, 384), 'a taller stack still has a frame under the arc: the pillar above it is allowed')
check(#frame.find({ pillar(0, 0, 0), pillar(512, 0, 0), pillar(0, 0, 384) }, { arc(256, 0, 768, 0) }, cfg) == 0,
    'but an arc over the shorter stack\'s top, which the shorter stack does not reach, makes none')
check(#frame.find({ pillar(0, 0, 0), pillar(560, 0, 0) }, { arc(280, 0, 384, 0) }, cfg) == 0,
    'a gap that is not a whole number of tiles makes no frame')

-- two tiles wide: two chained arcs
local wide = frame.find({ pillar(0, 0, 0), pillar(1024, 0, 0) }, { arc(256, 0, 384, 0), arc(768, 0, 384, 0) }, cfg)
check(#wide == 1 and wide[1].tiles == 2, 'two chained arcs span two tiles')
check(#frame.find({ pillar(0, 0, 0), pillar(1024, 0, 0) }, { arc(256, 0, 384, 0) }, cfg) == 0, 'half the arcs is not a portal')

-- a turned building: the same portal along a 30-degree line, offset in the world
local r = math.rad(30)
local function turned(x, y) return x * math.cos(r) - y * math.sin(r) + 5000, x * math.sin(r) + y * math.cos(r) - 2000 end
local ax, ay = turned(0, 0); local bx, by = turned(512, 0); local mx, my = turned(256, 0)
local t = frame.find({ pillar(ax, ay, 100), pillar(bx, by, 100) }, { arc(mx, my, 484, 30) }, cfg)
check(#t == 1 and near(t[1].yaw, 30, 1e-6) and near(t[1].z, 100), 'a portal on a turned grid, standing on a raised floor')

-- taller stacks, arcs on the second joint
local tall = { pillar(0, 0, 0), pillar(0, 0, 384), pillar(0, 0, 768), pillar(512, 0, 0), pillar(512, 0, 384), pillar(512, 0, 768) }
local ft = frame.find(tall, { arc(256, 0, 768, 0) }, cfg)
check(#ft == 1 and ft[1].n == 2 and near(ft[1].height, 768), 'three-high stacks with the arc on the second joint: a portal two pillars high')
check(#frame.find(tall, {}, cfg) == 0, 'no arc, no portal')
check(#frame.find(tall, { arc(256, 0, 384, 0), arc(256, 0, 1152, 0) }, cfg) == 2, 'arcs on two joints are two portals')

-- an upper floor whose height is not a whole number of pillars: the pillars below do not hide the portal
local upper = frame.find({ pillar(0, 0, 0), pillar(0, 0, 384), pillar(0, 0, 1000), pillar(512, 0, 1000) }, { arc(256, 0, 1384, 0) }, cfg)
check(#upper == 1 and near(upper[1].z, 1000), 'a portal on an upper floor above a column of pillars on the floor below')

-- the arc rise: arcs whose middle stands over the pillar tops
local rise = {}
for k, v in pairs(cfg) do rise[k] = v end
rise.arcRise = 30
check(#frame.find({ pillar(0, 0, 0), pillar(512, 0, 0) }, { arc(256, 0, 414, 0) }, rise) == 1, 'arcRise lifts the arcs')
check(#frame.find({ pillar(0, 0, 0), pillar(512, 0, 0) }, { arc(256, 0, 384, 0) }, rise) == 0, '... and the old height no longer fits')

-- nearest
local two = {}
for _, fr in ipairs(frame.find({ pillar(0, 0, 0), pillar(512, 0, 0), pillar(4000, 0, 0), pillar(4512, 0, 0) },
    { arc(256, 0, 384, 0), arc(4256, 0, 384, 0) }, cfg)) do two[#two + 1] = fr end
check(#two == 2, 'two portals')
check(frame.nearest(two, { x = 300, y = 100 }, 600).x == 256, 'the near portal')
check(frame.nearest(two, { x = 4200, y = 0 }, 600).x == 4256, 'the other')
check(frame.nearest(two, { x = 2000, y = 0 }, 600) == nil, 'nothing within reach')

-- ---- the gate ----------------------------------------------------------------------------------------------------
local g = frame.gate(f, cfg)
check(near(g.half, 216) and near(g.height, 708), 'the opening is the gap less the pillars and the arc')
check(near(g.fx, 0) and near(g.fy, 1), 'a frame along +X faces +Y')
check(near(g.yaw, 90), 'its facing as an angle')

local x = gate.cross(g, { x = 256, y = -50, z = 90 }, { x = 256, y = 50, z = 90 })
check(x and x.dir == 1 and near(x.across, 0) and near(x.up, 90), 'walking through the middle from behind')
x = gate.cross(g, { x = 256, y = 50, z = 90 }, { x = 256, y = -50, z = 90 })
check(x and x.dir == -1, 'and back')
check(gate.cross(g, { x = 256, y = -50, z = 90 }, { x = 256, y = -10, z = 90 }) == nil, 'not reaching the plane is no crossing')
check(gate.cross(g, { x = 600, y = -50, z = 90 }, { x = 600, y = 50, z = 90 }) == nil, 'passing beside the frame is no crossing')
check(gate.cross(g, { x = 256, y = -50, z = 800 }, { x = 256, y = 50, z = 800 }) == nil, 'passing over the arc is no crossing')
check(gate.cross(g, { x = 256, y = -50, z = -20 }, { x = 256, y = 50, z = -20 }) == nil, 'passing under the floor is no crossing')
x = gate.cross(g, { x = 256, y = -2000, z = 90 }, { x = 256, y = 2000, z = 90 })
check(x ~= nil, 'a fast mover that jumps over the plane between two polls is still caught')
x = gate.cross(g, { x = 256 + 100, y = -50, z = 300 }, { x = 256 + 100, y = 50, z = 300 })
check(x and near(x.across, -100) and near(x.up, 300), 'the place in the opening is reported (across is along (-fy, fx): +X is negative here)')

-- arriving: from gate A (along +X, facing +Y) to gate B on a different frame (turned 90: stacks along +Y, facing -X)
local gb = { x = 4000, y = 1000, z = 50, fx = -1, fy = 0, half = 216, height = 708, yaw = 180 }
local out = gate.arrive(g, gb, gate.cross(g, { x = 256 + 100, y = -50, z = 140 }, { x = 256 + 100, y = 50, z = 140 }), 120)
check(near(out.x, 4000 - 120), 'walking +f out of B: 120 cm on the far side of its plane (along -X)')
check(near(out.y, 1100), 'it keeps its place across the opening (the same sense along each gate)')
check(near(out.z, 50 + 140), 'and its height over the floor')
check(near(out.turn, 90), 'turned by the difference of the two gates (it leaves B along its front)')
check(gate.side(gb, out) > 0, 'the arrival stands on the +f side of B (it walks away from B)')
local back = gate.arrive(g, gb, gate.cross(g, { x = 256, y = 50, z = 90 }, { x = 256, y = -50, z = 90 }), 120)
check(near(back.x, 4000 - 120), 'walking -f arrives on the front side too: things always show up on the console\'s side')
check(near(back.turn, 270), 'and is turned round to leave along the front (90 + 180)')

-- a narrower target keeps the share of the width
local narrow = { x = 0, y = 0, z = 0, fx = 0, fy = 1, half = 108, height = 708, yaw = 90 }
local o2 = gate.arrive(g, narrow, { dir = 1, across = 100, up = 0 }, 0)
check(near(o2.x, -100 * 108 / 216), 'half the width: half the offset')

-- the guard after an arrival
local state = { id = 'B', untilTime = 5 }
check(gate.armed(state, 'A', g, out, 0, 80), 'another portal is always armed')
check(not gate.armed(state, 'B', gb, out, 2, 80), 'the arrival portal is not armed during the delay')
check(not gate.armed(state, 'B', gb, out, 6, 200), 'nor while the mover is still close to its plane')
check(gate.armed(state, 'B', gb, { x = 4000 - 300, y = 1000, z = 190 }, 6, 200), 'armed again once it is clear of the plane')
local rescanned = { x = 4000, y = 1000, z = 50, fx = -1, fy = 0, half = 216, height = 708, yaw = 180 } -- a new table, as frame.gate gives after a scan
check(not gate.armed(state, 'B', rescanned, out, 6, 200), 'the guard survives a rescan: it goes by the portal id, not by the gate table')

-- three pillars in a row, an arc over each tile: two portals of one tile, never one of two with a pillar in its opening
local row = frame.find({ pillar(0, 0, 0), pillar(512, 0, 0), pillar(1024, 0, 0) }, { arc(256, 0, 384, 0), arc(768, 0, 384, 0) }, cfg)
table.sort(row, function(p, q) return p.x < q.x end)
check(#row == 2 and row[1].tiles == 1 and row[2].tiles == 1 and near(row[1].x, 256) and near(row[2].x, 768), 'three pillars in a row: two one-tile frames, not a two-tile one across the middle pillar')
local tall = frame.find({ pillar(0, 0, 0), pillar(0, 0, 384), pillar(512, 0, 0), pillar(512, 0, 384), pillar(1024, 0, 0), pillar(1024, 0, 384) },
    { arc(256, 0, 768, 0), arc(768, 0, 768, 0) }, cfg)
check(#tall == 2, 'and the same with stacks of two')
local beside = frame.find({ pillar(0, 0, 0), pillar(512, 0, 0), pillar(256, 256, 0) }, { arc(256, 0, 384, 0) }, cfg)
check(#beside == 1 and beside[1].tiles == 1, 'a pillar standing beside the gap (a tile middle), not in it, leaves the frame alone')
local over = frame.find({ pillar(0, 0, 0), pillar(1024, 0, 0), pillar(512, 0, 1536) }, { arc(256, 0, 384, 0), arc(768, 0, 384, 0) }, cfg)
check(#over == 1 and over[1].tiles == 2, 'a pillar floating far above the gap is not in the opening')

-- ---- the front: the way the console points ------------------------------------------------------------------------------
local px, py = frame.facing(0)
check(near(px, 0) and near(py, 1), 'a console at yaw 0 points along +Y: the build arrow is the piece\'s +Y')
px, py = frame.facing(90)
check(near(px, -1) and near(py, 0), 'turned 90 it points along -X')
local fa = frame.gate(f, cfg, { x = 0, y = -1 })
check(near(fa.fx, 0) and near(fa.fy, -1) and near(fa.yaw, -90), 'a console pointing -Y makes -Y the front of a frame along +X')
check(near(frame.gate(f, cfg, { x = 3, y = 1 }).fy, 1), 'a console leaning +Y makes +Y the front')
check(near(frame.gate(f, cfg, { x = 1, y = 0 }).fy, 1), 'a console pointing along the frame: the line\'s own quarter turn')
local ga = frame.gate(f, cfg, { x = 0, y = -1 })
local gup = gate.arrive(g, ga, gate.cross(g, { x = 256, y = -50, z = 90 }, { x = 256, y = 50, z = 90 }), 100)
check(near(gup.y, -100) and near(gup.x, 256), 'arriving at a frame whose front is -Y: on the -Y side')

-- ---- which console belongs to which frame --------------------------------------------------------------------------------
cfg.consoleReach, cfg.consoleDz = 600, 200
local two2 = {}
for _, fr in ipairs(frame.find({ pillar(0, 0, 0), pillar(512, 0, 0), pillar(4000, 0, 0), pillar(4512, 0, 0) },
    { arc(256, 0, 384, 0), arc(4256, 0, 384, 0) }, cfg)) do two2[#two2 + 1] = fr end
check(#two2 == 2, 'two frames to give out')
local own = frame.assign(two2, { { x = 300, y = 300, z = 0 }, { x = 4300, y = -200, z = 0 }, { x = 9000, y = 0, z = 0 } }, cfg)
check(own[1] and own[1].x == 256 and own[2] and own[2].x == 4256 and own[3] == nil, 'each console gets the frame it stands beside; one far from any frame gets none')
own = frame.assign(two2, { { x = 300, y = 100, z = 0 }, { x = 300, y = 400, z = 0 } }, cfg)
check(own[1] and own[2] == nil, 'a second console beside the same frame has no frame of its own: the nearer one has it')
own = frame.assign(two2, { { x = 300, y = 100, z = 900 } }, cfg)
check(own[1] == nil, 'a console on another storey does not belong to the frame')
own = frame.assign(two2, { { x = 256, y = 590, z = 0 } }, cfg)
check(own[1] ~= nil, 'the reach is measured to the line between the stacks, not to the frame\'s middle (a wide frame)')

-- ---- the plane, and the leeway of a tall vehicle -------------------------------------------------------------------------------
do
    local g = { x = 0, y = 0, z = 0, fx = 0, fy = 1, half = 195, height = 272, yaw = 90 }
    local p = gate.plane(g, { x = 50, y = -80, z = 600 }, { x = 50, y = 80, z = 600 })
    check(p and near(p.up, 600) and near(p.across, -50) and p.dir == 1, 'the plane crossing is reported wherever on the plane, even far above the opening')
    check(gate.cross(g, { x = 50, y = -80, z = 600 }, { x = 50, y = 80, z = 600 }) == nil, 'but through the opening only inside it')
    check(gate.cross(g, { x = 50, y = -80, z = 300 }, { x = 50, y = 80, z = 300 }) == nil, '28 cm above the opening is no crossing without leeway')
    local c = gate.cross(g, { x = 50, y = -80, z = 300 }, { x = 50, y = 80, z = 300 }, 50)
    check(c and near(c.up, 272) and near(c.rawUp, 300), 'with 50 cm of leeway it is: its height is held to the opening, the real one is kept')
    c = gate.cross(g, { x = 50, y = -80, z = -30 }, { x = 50, y = 80, z = -30 }, 50)
    check(c and near(c.up, 0) and near(c.rawUp, -30), 'and the same below the floor')
    check(gate.cross(g, { x = 50, y = -80, z = 400 }, { x = 50, y = 80, z = 400 }, 50) == nil, 'more than the leeway above: not a crossing')
    check(gate.cross(g, { x = 400, y = -80, z = 100 }, { x = 400, y = 80, z = 100 }, 500) == nil, 'the leeway is vertical only: beside the opening is still outside')
    c = gate.cross(g, { x = 50, y = -80, z = 100 }, { x = 50, y = 80, z = 100 })
    check(c and near(c.up, 100) and near(c.rawUp, 100), 'inside the opening nothing changes')
end

print(string.format('Portals frame/gate tests: %d checks passed', passed))
return passed
