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

-- The amount to show: whole, rounded half up. Amounts under 1 (heat, thirst) keep their decimals: rounded they would read
-- 0 or 1.
function R.whole(amount)
    if amount < 0 then return -R.whole(-amount) end
    return amount < 1 and amount or math.floor(amount + 0.5) + 0.0
end

-- A color of 0 to 255 as the number widget takes it (the game divides by 255, no gamma: read live, 2026-12-23), white
-- without one. UE4SS looks a struct's fields up by their names' spelling, which depends on what the game loaded first
-- (seen: r, G, B, A), so both spellings are given.
R.SHIELD = { r = 0, g = 0, b = 255 }
function R.color(c)
    c = c or { r = 255, g = 255, b = 255 }
    local r, g, b = c.r / 255, c.g / 255, c.b / 255
    return { SpecifiedColor = { r = r, R = r, g = g, G = g, b = b, B = b, a = 1.0, A = 1.0 }, ColorUseRule = 0 }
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

return R
