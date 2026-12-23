-- Offline checks for Scripts/service.lua: the repair order (one wire at a time on the most damaged part), what each gun is loaded with, the stacks to
-- take from, and the vehicles waiting for the service.
--   lua5.4 StorageSorter/tests/service_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local S = dofile(here .. '/Scripts/service.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end
local function near(a, b) return math.abs(a - b) < 1e-9 end
local function byUid(list) local m = {} for _, c in ipairs(list) do m[c.uid] = c.rel end return m end

-- ---- repair ------------------------------------------------------------------------------------------------------
-- the sandbike's tread (2000) wrecked, an engine (1000) at 50%, a generator (1000) at 99.8%
local mods = { { uid = 8, max = 2000, rel = 0 }, { uid = 5, max = 1000, rel = 0.5 }, { uid = 3, max = 1000, rel = 0.998 }, { uid = 1, max = 2000, rel = 1 } }
local changed, used = S.repair(mods, 1000)
local r = byUid(changed)
check('plenty of wires: every damaged part whole', r[8] == 1 and r[5] == 1 and r[3] == 1)
check('a whole part is not in the result', r[1] == nil)
-- 80 wires for the tread (2000 / 25), 20 for the engine (500 / 25), 1 for the generator (2 raw): 101
check('wires used = ceil per part: 80 + 20 + 1', used == 101)

-- few wires: the wrecked tread first (lowest), then the engine once it is lower than the tread
changed, used = S.repair(mods, 10)
r = byUid(changed)
check('ten wires all go to the wrecked tread (25 raw each of 2000)', used == 10 and near(r[8], 250 / 2000) and r[5] == nil and r[3] == nil)
changed, used = S.repair(mods, 60)
r = byUid(changed)
-- the tread rises to 0.5 (40 wires: 1000 raw), then the tread and the engine share: 20 more, one to the lower each time
check('the lowest relative part gets each wire', used == 60 and r[5] ~= nil and r[8] ~= nil)
check('the wires are spent evenly between equals: the tread and the engine end within a wire of each other', math.abs(r[8] - r[5]) < 25 / 1000 + 1e-9)
check('not a wire more than given', used == 60)
changed, used = S.repair(mods, 0)
check('no wires, no change', #changed == 0 and used == 0)
check('nothing damaged, no wires used', select(2, S.repair({ { uid = 1, max = 2000, rel = 1 } }, 99)) == 0)
check('the last wire of a part may restore less: 10 raw of 1000 costs one wire and ends whole', (function()
    local c, u = S.repair({ { uid = 2, max = 1000, rel = 0.99 } }, 5)
    return u == 1 and c[1].rel == 1
end)())
check('half a raw point is whole', not S.damaged({ { uid = 2, max = 1000, rel = 0.9996 } }) and S.damaged({ { uid = 2, max = 1000, rel = 0.99 } }))
check('a part without a max is skipped', #S.repair({ { uid = 2, rel = 0 } }, 10) == 0)
check('a relative value over 1 is whole', #S.repair({ { uid = 2, max = 1000, rel = 1.2 } }, 10) == 0)

-- ---- which ammunition a gun takes (the names are the game's, read live 2026-12-23) ----------------------------------
local function takes(part) local a = S.ammoFor(part) return a and a.template .. ' ' .. a.limit end
check('the flamethrower takes gel', takes('TankFire_6') == 'Napalm gel')
check('both dart guns take heavy darts', takes('TankDart_6') == 'HeavyAmmo darts' and takes('TankDart_Unique_DmgIncrease_06') == 'HeavyAmmo darts')
local launchers = true
for _, part in ipairs({ 'BuggyLauncher_3', 'BuggyLauncher_6', 'OrnithopterLightLauncher_4', 'OrnithopterLightLauncher_Unique_RapidFire_06',
    'OrnithopterMediumLauncher_6', 'OrnithopterMediumLauncher_Unique_LargeExplosion_05' }) do
    launchers = launchers and takes(part) == 'RocketAmmo rockets'
end
check('the launchers of the buggy and the ornithopters take rockets', launchers)
check('another gun of the tank takes nothing', S.ammoFor('TankChoamTurretRepeater') == nil)

-- ---- ammunition stacks -------------------------------------------------------------------------------------------------
local stacks = { { id = 1, count = 100 }, { id = 2, count = 6000 }, { id = 3, count = 300 } }
local plan, short = S.take(stacks, 250)
check('one move when a stack holds it: the smallest that does', #plan == 1 and plan[1].stack.id == 3 and plan[1].take == 250 and short == 0)
plan, short = S.take(stacks, 7000)
check('more than they hold: everything, the biggest first, and the shortfall', #plan == 3 and plan[1].stack.id == 2 and plan[1].take == 6000 and short == 600)
plan, short = S.take({ { id = 1, count = 100 }, { id = 2, count = 80 } }, 150)
check('two stacks when none holds it', #plan == 2 and plan[1].take == 100 and plan[2].take == 50 and short == 0)
plan, short = S.take(stacks, 0)
check('nothing needed: nothing taken', #plan == 0 and short == 0)
check('no stacks: all short', select(2, S.take({}, 10)) == 10)

-- ---- waiting vehicles ----------------------------------------------------------------------------------------------
local st = S.newState()
S.arrive(st, { a = 11, b = 12 })
S.arrive(st, { a = 99 })
check('a vehicle arriving again keeps its first place', st.waiting.a.totem == 11)
local seen = S.waitingIn(st, { { key = 'c' }, { key = 'b' }, { key = 'a' } })
check('the waiting ones among those seen, in their order', #seen == 2 and seen[1].key == 'b' and seen[2].key == 'a')
S.finish(st, 'a')
check('a finished one does not wait', #S.waitingIn(st, { { key = 'a' }, { key = 'b' } }) == 1)

print(string.format('service_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
