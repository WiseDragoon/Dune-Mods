-- Damage Numbers: the rules, apart from the game. Scripts/main.lua does the game's side; tests/numbers_test.lua runs
-- these offline.
local R = {}

-- The size setting, in percent of the game's own size. The game draws a number 1.5 to 4 times its 14 pt font: 4 up
-- close, falling to 1.5 at 30 m (read live, 2026-11-29). The user found that "rather big".
R.SIZE = { min = 25, max = 200, default = 50 }

-- The training dummies' armor, in percent of damage taken off. 0 shows the raw damage; the soldier the dummy is built
-- on has 44% (read live, 2026-11-30).
R.ARMOR = { min = 0, max = 100, default = 0 }

-- The settings, from mod.ini's [DamageNumbers] values (strings, as the launcher and the NBS Settings menu write them).
function R.settings(values)
    local function flag(v, default)
        if v == nil then return default end
        v = tostring(v):lower()
        return v == 'true' or v == '1' or v == 'yes'
    end
    local function percent(v, range)
        v = tonumber(v)
        return v and math.floor(math.max(range.min, math.min(range.max, v)) + 0.5) or range.default
    end
    return { dealt = flag(values.ShowDamageDealt, true), taken = flag(values.ShowDamageTaken, false),
        size = percent(values.Size, R.SIZE), armor = percent(values.DummyArmor, R.ARMOR) }
end

-- A number's text as a whole number, or nil to leave it: the game shows up to three decimals ("2,509.04", "9,102.145!"
-- on a crit; read live, 2026-11-30), and the user wants none. The value is read from the text itself, rounded half up,
-- and grouped like the game's; what follows the number ("!", a space) is kept. Amounts under 1 (heat, thirst) keep
-- their decimals: rounded they would read 0 or 1. A text whose last separator is a comma after a dot is taken as
-- European (1.234,5).
function R.wholeText(s)
    if type(s) ~= 'string' then return nil end
    local sign, num, rest = s:match('^([%-%+]?)([%d%.,]+)(.*)$')
    if not num then return nil end
    local dec, group = '.', ','
    local dot, comma = num:find('%.[^%.]*$'), num:find(',[^,]*$')
    if dot and comma and comma > dot then dec, group = ',', '.' end
    local int, frac = num:match('^(.-)%' .. dec .. '(%d+)$')
    if not int or int == '' then return nil end -- no decimals shown
    local v = tonumber((int:gsub('%' .. group, '')) .. '.' .. frac)
    if not v or v < 1 then return nil end
    local grouped = tostring(math.floor(v + 0.5)):reverse():gsub('(%d%d%d)', '%1' .. group):reverse()
    if grouped:sub(1, 1) == group then grouped = grouped:sub(2) end
    return sign .. grouped .. rest
end

-- The scales a new number gets: the game's own, times the size setting.
function R.scales(own, size)
    return { min = own.min * size / 100, max = own.max * size / 100 }
end

-- The game's own scales, as read from the number's class default: used only if they look like scales (a positive
-- range), so a value this mod wrote is never taken as the game's own.
function R.own(min, max)
    if type(min) == 'number' and type(max) == 'number' and min > 0 and max >= min then return { min = min, max = max } end
end

-- Which of the game's two switches to flip on a number widget. `on` is what this mod has switched on there so far
-- ({ dealt, taken }); the game builds every widget with both off. `want` is the settings.
function R.flips(on, want)
    local out = {}
    if on.dealt ~= want.dealt then out[#out + 1] = 'dealt' end
    if on.taken ~= want.taken then out[#out + 1] = 'taken' end
    return out
end

return R
