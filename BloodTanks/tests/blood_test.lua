-- Offline checks for Scripts/blood.lua. Run from the repository root: lua5.4 BloodTanks/tests/blood_test.lua
local here = arg[0]:match('^(.*)/tests/') or 'BloodTanks'
local B = dofile(here .. '/Scripts/blood.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end
local function near(a, b) return a and math.abs(a - b) < 0.001 end
local function tank(id, amount) return { id = id, amount = amount, capacity = 100000 } end

-- the first pass since loading
local pool, capacity = B.step({ tank('a', 20000), tank('b', 20000) }, {}, nil, {}, true)
check('0.1.0 shares are added up', near(pool, 40000) and capacity == 200000)
pool = B.step({ tank('a', 40000), tank('b', 40000), tank('c', 45000) }, {}, nil, {}, false)
check('each tank holds the pool; one deposited into since the last write holds the most', near(pool, 45000))

-- later passes
local seen = { a = true, b = true }
pool = B.step({ tank('a', 52000), tank('b', 40000) }, {}, 40000, seen, false)
check('a deposit in one tank adds to the pool', near(pool, 52000))
pool = B.step({ tank('a', 45000), tank('b', 47000) }, {}, 40000, seen, false)
check('deposits in two tanks both count', near(pool, 52000))
pool, capacity = B.step({ tank('a', 40000), tank('b', 40000), tank('c', 0) }, {}, 40000, seen, false)
check('a tank built adds its capacity, not blood', near(pool, 40000) and capacity == 300000)
pool = B.step({ tank('a', 40000), tank('b', 40000), tank('c', 30000) }, {}, 40000, seen, false)
check('a tank loaded late with an older copy of the pool adds nothing', near(pool, 40000))
pool = B.step({ tank('a', 150000) }, {}, 150000, { a = true, b = true }, false)
check('a tank dismantled: the pool keeps what the rest can hold', near(pool, 100000))
pool = B.step({ tank('a', 40000), tank('b', 40000) }, {}, 40000, seen, false)
check('nothing changed: nothing moves', near(pool, 40000))

-- the purifiers draw from the pool first, each topped up to its capacity
local fed
pool, capacity, fed = B.step({ tank('a', 50000), tank('b', 50000) }, { { id = 'p', amount = 4000, capacity = 24000 } }, 50000,
    seen, false)
check('the purifier is topped up from the pool', near(fed.p, 24000) and near(pool, 30000))
pool, capacity, fed = B.step({ tank('a', 5000) }, { { id = 'p', amount = 0, capacity = 24000 }, { id = 'q', amount = 0, capacity = 24000 } },
    5000, { a = true }, false)
check('not enough for all: the first gets what there is', near(fed.p, 5000) and fed.q == nil and near(pool, 0))
pool, capacity, fed = B.step({ tank('a', 1000) }, { { id = 'p', amount = 24000, capacity = 24000 } }, 1000, { a = true }, false)
check('a full purifier takes nothing', next(fed) == nil and near(pool, 1000))
pool, capacity, fed = B.step({}, { { id = 'p', amount = 0, capacity = 24000 } }, nil, {}, false)
check('no tanks: nothing for the purifiers', next(fed) == nil and pool == 0)

-- starting purifiers the mod filled
check('on, holding blood, idle: started', B.shouldStart(true, false, 24000, 100, nil))
check('switched off: left alone', not B.shouldStart(false, false, 24000, 100, nil))
check('already processing: left alone', not B.shouldStart(true, true, 24000, 100, nil))
check('empty: nothing to start', not B.shouldStart(true, false, 0, 100, nil))
check('tried 10 s ago: not again yet', not B.shouldStart(true, false, 24000, 110, 100))
check('tried 30 s ago: again', B.shouldStart(true, false, 24000, 130, 100))

print(string.format('blood_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
