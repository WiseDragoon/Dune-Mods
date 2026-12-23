-- Offline test of DamageNumbers/Scripts/numbers.lua. Run from the repository root: lua5.4 DamageNumbers/tests/numbers_test.lua
local R = dofile('DamageNumbers/Scripts/numbers.lua')
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b) return math.abs(a - b) < 1e-9 end

-- settings, as the launcher and the NBS Settings menu write them
local s = R.settings({})
check(s.dealt == true and s.taken == false and s.size == 50 and s.armor == 0, 'defaults: dealt on, taken off, 50%, no dummy armor')
check(R.settings({ DummyArmor = '44' }).armor == 44, 'dummy armor read (the soldier\'s own: 44%)')
check(R.settings({ DummyArmor = '-5' }).armor == 0 and R.settings({ DummyArmor = '250' }).armor == 100, 'armor kept within 0 to 100')
check(R.settings({ DummyArmor = 'lots' }).armor == 0 and R.settings({ DummyArmor = '43.6' }).armor == 44, 'a bad armor is none; rounded')
s = R.settings({ ShowDamageDealt = 'false', ShowDamageTaken = 'TRUE', Size = '35' })
check(s.dealt == false and s.taken == true and s.size == 35, 'values read')
check(R.settings({ ShowDamageDealt = '1' }).dealt and R.settings({ ShowDamageTaken = 'yes' }).taken, '1 and yes are on')
check(R.settings({ ShowDamageDealt = 'no' }).dealt == false, 'anything else is off')
check(R.settings({ Size = '5' }).size == 25 and R.settings({ Size = '900' }).size == 200, 'size kept within 25 to 200')
check(R.settings({ Size = 'big' }).size == 50 and R.settings({ Size = '' }).size == 50, 'a bad size is the default')
check(R.settings({ Size = '37.6' }).size == 38, 'size rounded to a whole percent')

-- scales: the game's own (1.5 at 30 m and beyond, 4 up close) times the size
local sc = R.scales({ min = 1.5, max = 4 }, 50)
check(near(sc.min, 0.75) and near(sc.max, 2), 'half size: the scales checked live (0.75 / 2)')
sc = R.scales({ min = 1.5, max = 4 }, 25)
check(near(sc.min, 0.375) and near(sc.max, 1), 'a quarter: the "super small" size checked live (0.375 / 1)')
sc = R.scales({ min = 1.5, max = 4 }, 100)
check(near(sc.min, 1.5) and near(sc.max, 4), '100% is the game\'s own')

-- the game's own scales are only taken when they look like scales
check(R.own(1.5, 4) and R.own(1.5, 4).min == 1.5 and R.own(1.5, 4).max == 4, 'a positive range is taken')
check(R.own(0, 4) == nil and R.own(2, 1) == nil and R.own(nil, 4) == nil and R.own('1.5', 4) == nil, 'nothing else is')

-- whole amounts
check(R.whole(2509.04) == 2509 and R.whole(74.5) == 75 and R.whole(999.6) == 1000, 'rounded half up')
check(R.whole(106.27500152588) == 106 and R.whole(75.0) == 75, 'the amounts seen live')
check(R.whole(0.5) == 0.5 and R.whole(0) == 0, 'under 1: left alone')
check(R.whole(-121.2) == -121, 'a sign kept')
check(math.type(R.whole(2509.04)) == 'float', 'a float: the widget\'s amount is a double')

-- colors, as the widget takes them (read live from a flame's hit: 1, 0.6667, 0.4235)
local c = R.color({ r = 255, g = 170, b = 108 }).SpecifiedColor
check(math.abs(c.G - 0.6667) < 1e-4 and math.abs(c.B - 0.4235) < 1e-4 and c.R == 1 and c.A == 1, 'over 255, no gamma')
check(c.r == c.R and c.g == c.G and c.b == c.B and c.a == c.A, 'under both spellings of the names')
check(R.color(nil).SpecifiedColor.G == 1 and R.color(false).SpecifiedColor.B == 1, 'white without one')

print(passed .. ' checks passed')
