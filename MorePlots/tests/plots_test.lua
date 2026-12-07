-- Offline test of MorePlots/Scripts/plots.lua. Run from the repository root: lua5.4 MorePlots/tests/plots_test.lua
local P = dofile('MorePlots/Scripts/plots.lua')
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function pair(a, b) return a .. 'x' .. b end

-- the setting, as the launcher and Mod Settings write it (text)
check(P.settings({}).plots == 12 and P.settings(nil).plots == 12, 'default: 12 plots')
check(P.settings({ MaxPlots = '9' }).plots == 9 and P.settings({ MaxPlots = '25' }).plots == 25, 'values read')
check(P.settings({ MaxPlots = '5' }).plots == 6 and P.settings({ MaxPlots = '-3' }).plots == 6, 'never under the game\'s 6')
check(P.settings({ MaxPlots = '100' }).plots == 49 and P.settings({ MaxPlots = '1e3' }).plots == 49, 'at most 49')
check(P.settings({ MaxPlots = 'lots' }).plots == 12 and P.settings({ MaxPlots = '' }).plots == 12, 'not a number: the default')
check(P.settings({ MaxPlots = '1e400' }).plots == 12 and P.settings({ MaxPlots = 'nan' }).plots == 12, 'no infinity, no NaN')
check(P.settings({ MaxPlots = '12.6' }).plots == 13 and P.settings({ MaxPlots = '8.4' }).plots == 8, 'rounded to whole plots')
check(P.settings({ MaxPlots = ' 16 ' }).plots == 16, 'spaces around the number')
check(math.type(P.settings({ MaxPlots = '9.0' }).plots) == 'integer', 'an integer, as the game\'s field is')

-- the Polar Cap's own limit: 1 (the game's) unless set
check(P.settings({}).polar == 1 and P.settings({ MaxPlotsPolarCap = '4' }).polar == 4, 'Polar Cap: 1 by default, read')
check(P.settings({ MaxPlotsPolarCap = '0' }).polar == 1 and P.settings({ MaxPlotsPolarCap = '100' }).polar == 49 and
    P.settings({ MaxPlotsPolarCap = 'x' }).polar == 1, 'Polar Cap: kept within 1..49, junk is the default')

check(P.settings({}).polarLevels == 2 and P.settings({ MaxVerticalLevelsPolarCap = '6' }).polarLevels == 6, 'Polar Cap vertical: 2 by default, read')
check(P.settings({ MaxVerticalLevelsPolarCap = '1' }).polarLevels == 2 and P.settings({ MaxVerticalLevelsPolarCap = '99' }).polarLevels == 20,
    'Polar Cap vertical: kept within 2..20')

-- growing building limits: on unless the file says otherwise
check(P.settings({}).grow == true, 'building limits grow by default')
check(P.settings({ GrowBuildingLimits = 'false' }).grow == false and P.settings({ GrowBuildingLimits = '0' }).grow == false,
    'false and 0 are off')
check(P.settings({ GrowBuildingLimits = 'True' }).grow and P.settings({ GrowBuildingLimits = ' 1 ' }).grow and
    P.settings({ GrowBuildingLimits = 'yes' }).grow, 'True, 1 and yes are on')
check(P.settings({ GrowBuildingLimits = '' }).grow == true, 'an empty value: the default (on)')
check(P.settings({ GrowBuildingLimits = 'nope' }).grow == false, 'anything else is off')

-- the game's rows (read live, 2026-12-02): { claims, max } for 1 to 6 claims
local function rows(list) local t = {} for i, m in ipairs(list) do t[i] = { target = i, max = m } end return t end
local building = rows({ 2500, 3000, 3500, 4000, 4500, 5000 })
local storage = rows({ 75, 90, 105, 120, 135, 150 })
local fireplace = rows({ 5, 5, 5, 5, 5, 5 })
local grown, step = P.extendLimits(building, 64)
check(step == 500 and #grown == 64, 'building pieces: +500 a claim, written up to 64 claims')
check(grown[6].max == 5000 and grown[7].max == 5500 and grown[11].max == 7500 and grown[17].max == 10500 and
    grown[64].max == 34000, 'the game\'s 6 kept, then 5500, 7500 (the user\'s bases: 6 plots + 5 levels), 10500, 34000')
for i = 1, 64 do check(grown[i].target == i, 'claims count up one at a time: ' .. i) end
for i = 1, 6 do check(grown[i].max == building[i].max, 'the game\'s own entries unchanged: ' .. i) end
check(building[7] == nil and #building == 6, 'the game\'s list itself is not changed')
local s2 = P.extendLimits(storage, 64)
check(s2[7].max == 165 and s2[11].max == 225 and s2[17].max == 315, 'storage: +15 a claim')
check(P.extendLimits(fireplace, 64) == nil and select(2, P.extendLimits(fireplace, 64)) == 'does not grow', 'flat: left alone')
check(P.extendLimits({ { target = 1, max = 3 } }, 64) == nil, 'one entry (the consoles): left alone')
check(P.extendLimits({ { target = 1, max = 10 }, { target = 3, max = 20 } }, 64) == nil, 'gaps in the claims: left alone')
check(P.extendLimits({ { target = 1, max = 20 }, { target = 2, max = 10 } }, 64) == nil, 'falling: left alone')
check(P.extendLimits(nil, 64) == nil and P.extendLimits({}, 64) == nil, 'nothing: left alone')
check(#P.extendLimits(building, 6) == 6, 'nothing past the top')

-- the game's pick: the first entry with at least the base's claims, else the last
check(P.limitFor(building, 1) == 2500 and P.limitFor(building, 6) == 5000, 'within the game\'s table')
check(P.limitFor(building, 11) == 5000, 'the game alone: 11 claims get the 6-claim limit')
check(P.limitFor(grown, 11) == 7500 and P.limitFor(grown, 70) == 34000, 'grown: 11 claims, and past the top')
check(P.limitFor(building, 0) == 2500, 'no claims (outside any base): the first entry')

-- vertical levels: the setting
check(P.settings({}).levels == 10, 'vertical levels: 10 by default')
check(P.settings({ MaxVerticalLevels = '7' }).levels == 7 and P.settings({ MaxVerticalLevels = '20' }).levels == 20, 'read')
check(P.settings({ MaxVerticalLevels = '3' }).levels == 5 and P.settings({ MaxVerticalLevels = '25' }).levels == 20,
    'kept within the game\'s 5 and 20')
check(P.settings({ MaxVerticalLevels = 'tall' }).levels == 10 and P.settings({ MaxVerticalLevels = '7.6' }).levels == 8,
    'not a number: the default; rounded')
check(P.TABLE_TOP == 69, 'building limits written for up to 49 plots + 20 levels')

-- vertical levels: the console's row (read live, 2026-12-02): level k reaches -2304 - 1536 k .. 2816 + 2048 k cm
local game = {}
for k = 0, 5 do game[k + 1] = { lt = 0, lv = -2304 - 1536 * k, ut = 0, uv = 2816 + 2048 * k } end
local tall, down, up = P.extendLevels(game, 10)
check(down == -1536 and up == 2048 and #tall == 11, 'up to level 10: 11 ranges, by the game\'s own step')
check(tall[7].lv == -11520 and tall[7].uv == 15104 and tall[11].lv == -17664 and tall[11].uv == 23296, 'levels 6 and 10')
for i = 1, 6 do
    check(tall[i].lv == game[i].lv and tall[i].uv == game[i].uv, 'the game\'s own levels unchanged: ' .. (i - 1))
end
check(tall[11].lt == 0 and tall[11].ut == 0, 'bound types copied from the game\'s')
check(#game == 6, 'the game\'s list itself is not changed')
check(#P.extendLevels(game, 5) == 6 and #P.extendLevels(game, 3) == 6, 'never shorter than the game\'s own')
check(#P.extendLevels(game, 20) == 21, 'up to level 20')
check(P.extendLevels({ game[1] }, 10) == nil, 'one level (the small console): left alone')
check(P.extendLevels({}, 10) == nil and P.extendLevels(nil, 10) == nil, 'no levels: left alone')
check(P.extendLevels({ game[2], game[1] }, 10) == nil, 'a range that narrows: left alone')
check(P.reachText(game) == 'up to 131 m above the console and 100 m below it', 'the game\'s reach')
check(P.reachText(tall) == 'up to 233 m above the console and 177 m below it', 'level 10\'s reach')
check(P.reachText(P.extendLevels(game, 20)) == 'up to 438 m above the console and 330 m below it', 'level 20\'s reach')

-- the limit written: the setting, never below the game's own
check(P.target(12, 6) == 12, 'the setting over the game\'s 6')
check(P.target(6, 6) == 6, 'the game\'s own: nothing to raise')
check(P.target(6, 8) == 8 and P.target(9, 10) == 10, 'a game limit raised past the setting stands')
check(P.target(12, nil) == 12 and P.target(12, 20.0) == 12 and P.target(12, '20') == 12, 'an unknown own limit: the setting')

-- the squarest rectangle, for the log
check(pair(P.rectangle(6)) == '2x3', 'the game\'s 6: a 2x3 (the user\'s complaint)')
check(pair(P.rectangle(7)) == '2x3' and pair(P.rectangle(8)) == '2x3', '7 and 8: still a 2x3 (plus loose plots)')
check(pair(P.rectangle(9)) == '3x3' and pair(P.rectangle(12)) == '3x4' and pair(P.rectangle(16)) == '4x4', '9, 12, 16')
check(pair(P.rectangle(20)) == '4x5' and pair(P.rectangle(25)) == '5x5' and pair(P.rectangle(30)) == '5x6', '20, 25, 30')
check(pair(P.rectangle(42)) == '6x7' and pair(P.rectangle(48)) == '6x7' and pair(P.rectangle(49)) == '7x7', '42, 48, 49')
for n = 1, 60 do
    local w, h = P.rectangle(n)
    check(w * h <= n and (h == w or h == w + 1), n .. ': fits, and square or nearly')
    check(not ((w + 1) * (w + 1) <= n and (h ~= w + 1)) or (w * (w + 1) <= n), n .. ': nothing squarer and bigger fits')
end

-- the bases' text for the log
check(P.basesText({}) == 'no bases', 'no bases')
check(P.basesText({ { x = 128424, y = 50907, plots = 6 } }) == '1 base: 6 plots at (1284, 509) m', 'one base, in meters')
check(P.basesText({ { x = 254066, y = -183668, plots = 7 }, { x = 128424, y = 50907, plots = 6 } }) ==
    '2 bases: 6 plots at (1284, 509) m, 7 plots at (2541, -1837) m', 'two bases, sorted: the same bases give the same text')
check(P.basesText({ { x = 0, y = 49, plots = 1 } }) == '1 base: 1 plot at (0, 0) m', 'one plot')
check(P.basesText({ { x = 254066, y = -183668, plots = 16 }, { x = 128424, y = 50907, plots = 6 } }) ==
    '2 bases: 6 plots at (1284, 509) m, 16 plots at (2541, -1837) m', 'by position: 16 plots does not jump ahead of 6')

check(P.settings({}).bases == 3 and P.settings({}).basesPolar == 1, 'bases: the game\'s 3 and 1 by default')
check(P.settings({ MaxBases = '8', MaxBasesPolarCap = '2' }).bases == 8 and P.settings({ MaxBases = '8', MaxBasesPolarCap = '2' }).basesPolar == 2, 'bases: read')
check(P.settings({ MaxBases = '99', MaxBasesPolarCap = '0' }).bases == 20 and P.settings({ MaxBasesPolarCap = '0' }).basesPolar == 1
    and P.settings({ MaxBases = 'x' }).bases == 3, 'bases: kept within 1..20, junk is the default')
local raised = P.raiseMax({ { target = 1, max = 3 } }, 8)
check(raised[1].max == 8 and raised[1].target == 1 and P.raiseMax({ { target = 1, max = 3 } }, 2)[1].max == 3, 'raiseMax: only up')
print(passed .. ' checks passed')
