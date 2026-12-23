-- Offline checks for Scripts/vehicles.lua: which parked vehicles are unloaded, and when (once after each trip).
--   lua5.4 StorageSorter/tests/vehicles_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local V = dofile(here .. '/Scripts/vehicles.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

-- ---- inside: the totem's base-area boxes (53.8 m plots), one turned 30 degrees ------------------------------------
local boxes = { { x = 0, y = 0, z = 0, yaw = 0, ex = 2690, ey = 2690, ez = 11520 },
    { x = 10000, y = 0, z = 0, yaw = 30, ex = 2690, ey = 2690, ez = 11520 } }
check('a point in the first plot is inside', V.inside(boxes, 2000, -2000, 500))
check('just past its side is not', not V.inside(boxes, 2700, 0, 0))
check('high above (230 m boxes) and below: not inside', not V.inside(boxes, 0, 0, 12000) and not V.inside(boxes, 0, 0, -12000))
-- in the turned plot: 2500 cm along its own X is inside; the same distance along the world's diagonal past its corner is not
local r = math.rad(30)
check('in the turned plot, along its own axis', V.inside(boxes, 10000 + math.cos(r) * 2500, math.sin(r) * 2500, 0))
check('past the turned plot\'s corner', not V.inside(boxes, 10000 + 2600, 2600, 0))
check('no boxes: nowhere is inside', not V.inside(nil, 0, 0, 0) and not V.inside({}, 0, 0, 0))

-- ---- look ----------------------------------------------------------------------------------------------------------
local BASE = 'totem1'
local function vehicle(key, x, y, o)
    o = o or {}
    return { key = key, x = x, y = y, z = o.z or 0, seated = o.seated or false, attached = o.attached or false,
        base = o.base == nil and BASE or (o.base or nil) }
end
local st = V.newState()
-- after loading: the game makes the world's vehicles seconds after the world (0.7.0 took the buggy, seen after the
-- first looks, for an arrival and unloaded it at load: the user's fuel cells, darts and granite, 2026-12-02)
local due
for _ = 1, 3 do due = V.look(st, {}) end
due = V.look(st, { vehicle('buggy', 100, 100) })
for _ = 1, 5 do due = V.look(st, { vehicle('buggy', 100, 100) }) end
check('parked at load, seen a few looks after the world: never unloaded', count(due) == 0)

-- a trip: the player gets in, drives out and back, parks, gets out
V.look(st, { vehicle('buggy', 100, 100, { seated = true }) })
V.look(st, { vehicle('buggy', 50000, 0, { seated = true, base = false }) })
due = V.look(st, { vehicle('buggy', 300, 200, { seated = true }) })
check('while someone is in it: not unloaded', count(due) == 0)
local looks = 0
repeat looks = looks + 1; due = V.look(st, { vehicle('buggy', 300, 200) }) until due.buggy or looks > 10
check('parked after the trip, nobody in it: unloaded after 3 still looks', due.buggy == BASE and looks == 3)
V.unloaded(st, 'buggy', 300, 200, 0)
due = V.look(st, { vehicle('buggy', 300, 200) })
check('once unloaded: not again (what is loaded for the next trip stays)', count(due) == 0)
for _ = 1, 20 do due = V.look(st, { vehicle('buggy', 300, 200) }) end
check('... however long it stands there', count(due) == 0)

-- still moving (rolling to a stop): no unload until it stands still
V.look(st, { vehicle('buggy', 300, 200, { seated = true }) })
due = V.look(st, { vehicle('buggy', 1000, 200) })
due = V.look(st, { vehicle('buggy', 1200, 200) })
due = V.look(st, { vehicle('buggy', 1300, 200) })
check('rolling: not yet', count(due) == 0)
for _ = 1, 3 do due = V.look(st, { vehicle('buggy', 1310, 200) }) end
check('then still for 3 looks: unloaded', due.buggy == BASE)
V.unloaded(st, 'buggy', 1310, 200, 0)

-- parked outside the base after a trip: not unloaded (and still armed when brought in)
V.look(st, { vehicle('buggy', 1310, 200, { seated = true }) })
for _ = 1, 5 do due = V.look(st, { vehicle('buggy', 90000, 0, { base = false }) }) end
check('parked outside any base with a sorter: not unloaded', count(due) == 0)
-- the look where it arrives counts as moving: 3 still looks after that
for _ = 1, 4 do due = V.look(st, { vehicle('buggy', 500, 500) }) end
check('parked outside, then brought into the base: the trip still counts', due.buggy == BASE)
V.unloaded(st, 'buggy', 500, 500, 0)

-- a Cargo Container: nobody ever sits in it; carried in by a Carrier Ornithopter (attached), then set down
V.look(st, { vehicle('container', 2000, 2000, { attached = true, z = 900 }) })
check('a container first seen hanging from a carrier: it arrives (armed)', st.vehicles.container.armed == true)
for _ = 1, 4 do due = V.look(st, { vehicle('container', 2000, 2000) }) end
check('set down in the base: unloaded', due.container == BASE)
V.unloaded(st, 'container', 2000, 2000, 0)
for _ = 1, 3 do V.look(st, { vehicle('container', 2000, 2000) }) end
check('set down where it was unloaded: settled', st.vehicles.container.armed == false)
V.look(st, { vehicle('container', 2000, 2000, { attached = true }) })
V.look(st, { vehicle('container', 30000, 9000, { attached = true, base = false }) })
for _ = 1, 4 do due = V.look(st, { vehicle('container', 2500, 2400, { attached = true, z = 800 }) }) end
check('carried back over the base: not unloaded while it hangs from the carrier', count(due) == 0)
for _ = 1, 4 do due = V.look(st, { vehicle('container', 2500, 2400) }) end -- set down (8 m lower), then still
check('set down in the base after being carried away: unloaded', due.container == BASE)
V.unloaded(st, 'container', 2500, 2400, 0)
for _ = 1, 3 do due = V.look(st, { vehicle('container', 2900, 2400) }) end
check('nudged 4 m (less than a trip): not unloaded again', count(due) == 0)

-- out of the game's loaded range and back (the player walked away): no trip if it stands where it stood
for _ = 1, 3 do V.look(st, {}) end
for _ = 1, 4 do due = V.look(st, { vehicle('buggy', 500, 500) }) end
check('unseen for a while, back where it stood: not unloaded', count(due) == 0)

-- a vehicle built in the base (or one the game makes again when the player comes back): settled
for _ = 1, 4 do due = V.look(st, { vehicle('sandbike', 800, 0) }) end
check('a vehicle first seen parked, at any time: settled', count(due) == 0)
-- one driven in from beyond the game's loaded range: first seen with someone in it
V.look(st, { vehicle('sandcrawler', 3000, 0, { seated = true }) })
for _ = 1, 4 do due = V.look(st, { vehicle('sandcrawler', 3000, 0) }) end
check('a vehicle first seen with someone in it, then parked: unloaded', due.sandcrawler == BASE)

-- ---- names --------------------------------------------------------------------------------------------------------
check('names: the CHOAM buggy', V.label('BP_Buggy_CHOAM_C') == 'Buggy')
check('names: the Assault Ornithopter is the medium one', V.label('BP_MediumOrnithopter_CHOAM_C') == 'Assault Ornithopter')
check('names: the Regis Tank', V.label('BP_Tank_CHOAM_C') == 'Regis Tank')
check('names: the Cargo Container', V.label('BP_ContainerVehicle_C') == 'Cargo Container')
check('tanks: the Cargo Container has none, the others do', not V.hasTank('BP_ContainerVehicle_C') and V.hasTank('BP_TransportOrnithopter_CHOAM_C')
    and V.hasTank('BP_Sandbike_CHOAM_C') and V.hasTank('BP_SandCrawler_CHOAM_C'))
check('names: an unknown class, cleaned', V.label('BP_Hovercraft_Atre_C') == 'Hovercraft_Atre')

print(string.format('vehicles_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
