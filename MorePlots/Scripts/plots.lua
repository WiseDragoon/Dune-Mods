-- More Plots: the rules, kept apart from the game so they can be tested offline (tests/plots_test.lua).
local P = {}

P.VANILLA = 6               -- the game's own limit (its config; build 26983797): the console's plot plus 5 Staking Units
P.MIN, P.MAX = 6, 49        -- the setting's range: never under the game's own; 49 is a 7x7 square
P.DEFAULT = 12              -- room for a 3x4, or a 3x3 and three more
P.POLAR_MIN, P.POLAR_DEFAULT = 1, 1 -- the Polar Cap's own limit (the game's per-map table): one plot, the console's
P.POLAR_VMIN, P.POLAR_VDEFAULT = 2, 2 -- its vertical limit: 2 Vertical Staking Units (the map's number is 3: level 0 counts)
P.BASES_MIN, P.BASES_MAX = 1, 20 -- the bases setting's range (the game's own is the floor at run time: 3 on Hagga Basin, 1 on the Polar Cap)
P.BASES_DEFAULT, P.BASES_POLAR_DEFAULT = 3, 1 -- the game's own, so an update changes nothing until the setting is raised
P.VGAME = 5                 -- the game's top vertical level (the console's row has 6 level ranges, 0 to 5)
P.VMIN, P.VMAX = 5, 20      -- the vertical setting's range: never under the game's own
P.VDEFAULT = 10             -- twice the game's: 233 m above the console and 177 m below it
P.TABLE_TOP = P.MAX + P.VMAX -- building limits are written up to this many claims (plots + vertical levels)

-- The settings from mod.ini's values (text). Plots: a whole number, kept within MIN..MAX; anything that is not a number
-- is the default. Growing building limits: on unless the value says otherwise.
function P.settings(values)
    values = values or {}
    local n = tonumber(values.MaxPlots)
    if not n or n ~= n or n == math.huge or n == -math.huge then n = P.DEFAULT end
    n = math.floor(n + 0.5)
    if n < P.MIN then n = P.MIN elseif n > P.MAX then n = P.MAX end
    local grow = true
    local g = values.GrowBuildingLimits
    if type(g) == 'string' and g:match('%S') then
        g = g:lower():match('^%s*(.-)%s*$')
        grow = g == 'true' or g == '1' or g == 'yes' or g == 'on'
    end
    local v = tonumber(values.MaxVerticalLevels)
    if not v or v ~= v or v == math.huge or v == -math.huge then v = P.VDEFAULT end
    v = math.floor(v + 0.5)
    if v < P.VMIN then v = P.VMIN elseif v > P.VMAX then v = P.VMAX end
    local pc = tonumber(values.MaxPlotsPolarCap)
    if not pc or pc ~= pc or pc == math.huge or pc == -math.huge then pc = P.POLAR_DEFAULT end
    pc = math.floor(pc + 0.5)
    if pc < P.POLAR_MIN then pc = P.POLAR_MIN elseif pc > P.MAX then pc = P.MAX end
    local pl = tonumber(values.MaxVerticalLevelsPolarCap)
    if not pl or pl ~= pl or pl == math.huge or pl == -math.huge then pl = P.POLAR_VDEFAULT end
    pl = math.floor(pl + 0.5)
    if pl < P.POLAR_VMIN then pl = P.POLAR_VMIN elseif pl > P.VMAX then pl = P.VMAX end
    local function bases(key, default)
        local b = tonumber(values[key])
        if not b or b ~= b or b == math.huge or b == -math.huge then b = default end
        b = math.floor(b + 0.5)
        if b < P.BASES_MIN then b = P.BASES_MIN elseif b > P.BASES_MAX then b = P.BASES_MAX end
        return b
    end
    return { plots = n, grow = grow, levels = v, polar = pc, polarLevels = pl,
        bases = bases('MaxBases', P.BASES_DEFAULT), basesPolar = bases('MaxBasesPolarCap', P.BASES_POLAR_DEFAULT) }
end

-- The console row's vertical levels, { { lt, lv, ut, uv } } (level k at index k + 1: each a range around the console,
-- lower and upper bound types and values in cm), continued past its last level with its own last step (down and up)
-- up to level `top`. Never shorter than the game's own. Nil and why for a row that does not grow that way (fewer than
-- two levels, or a last step that does not widen the range).
function P.extendLevels(levels, top)
    if type(levels) ~= 'table' or #levels < 2 then return nil, 'fewer than two levels' end
    local last, prev = levels[#levels], levels[#levels - 1]
    local down, up = last.lv - prev.lv, last.uv - prev.uv
    if down >= 0 or up <= 0 then return nil, 'does not widen' end
    local out = {}
    for i, e in ipairs(levels) do out[i] = { lt = e.lt, lv = e.lv, ut = e.ut, uv = e.uv } end
    for k = #levels, top do -- level k is index k + 1
        local n = k - (#levels - 1)
        out[k + 1] = { lt = last.lt, lv = last.lv + down * n, ut = last.ut, uv = last.uv + up * n }
    end
    return out, down, up
end

-- "up to 233 m above the console and 177 m below it": the top level's reach, for the log.
function P.reachText(levels)
    local top = levels[#levels]
    return string.format('up to %d m above the console and %d m below it', math.floor(top.uv / 100 + 0.5),
        math.floor(-top.lv / 100 + 0.5))
end

-- A row of the game's building limits per base, { { target = claims, max = buildables } } (the game picks the first
-- entry with at least the base's claims, else the last one), continued past its last entry with its own last step, up
-- to `top` claims. Nil and why for a row that does not grow (one entry, a flat or falling last step) or does not look
-- like the game's (claims not counting up one at a time).
function P.extendLimits(entries, top)
    if type(entries) ~= 'table' or #entries < 2 then return nil, 'one entry' end
    for i = 2, #entries do
        if entries[i].target ~= entries[i - 1].target + 1 then return nil, 'claims not one at a time' end
    end
    local last, prev = entries[#entries], entries[#entries - 1]
    local step = last.max - prev.max
    if step <= 0 then return nil, 'does not grow' end
    local out = {}
    for i, e in ipairs(entries) do out[i] = { target = e.target, max = e.max } end
    for claims = last.target + 1, top do
        out[#out + 1] = { target = claims, max = last.max + step * (claims - last.target) }
    end
    return out, step
end

-- The limit a row gives a base with `claims` claims, as the game reads it: the first entry with at least that many
-- claims, else the last (the game's own multiplier and bonus come on top).
function P.limitFor(entries, claims)
    for _, e in ipairs(entries) do
        if claims <= e.target then return e.max end
    end
    return entries[#entries] and entries[#entries].max
end

-- The limit to write: the setting, but never below the game's own value (if a patch raises the game's limit past the
-- setting, the game's stands).
function P.target(plots, own)
    if math.type(own) == 'integer' and own > plots then return own end
    return plots
end

-- A building limits row with every entry's max at least `n` (the console row: one entry, the game's 3). A copy.
function P.raiseMax(entries, n)
    local out = {}
    for i, e in ipairs(entries) do out[i] = { target = e.target, max = math.max(e.max, n) } end
    return out
end

-- The biggest square, or nearly square (one side one plot longer), a number of plots can make: 6 -> 2, 3; 7 -> 2, 3;
-- 9 -> 3, 3; 12 -> 3, 4. For the log only; any shape of adjacent plots is allowed.
function P.rectangle(n)
    local k = math.floor(math.sqrt(n))
    while (k + 1) * (k + 1) <= n do k = k + 1 end -- guard against sqrt rounding
    while k * k > n do k = k - 1 end
    if k * (k + 1) <= n then return k, k + 1 end
    return k, k
end

-- A short description of the bases found in a world, to log when it changes: { { x, y, plots } } (x, y in cm) ->
-- "2 bases: 6 plots at (1284, 509) m, 6 plots at (2541, -1837) m". In order of position, so a base keeps its place
-- in the text as its plots change, and the same bases give the same text.
function P.basesText(bases)
    if #bases == 0 then return 'no bases' end
    local sorted = {}
    for i, b in ipairs(bases) do sorted[i] = b end
    table.sort(sorted, function(a, b) if a.x ~= b.x then return a.x < b.x end return a.y < b.y end)
    local parts = {}
    for _, b in ipairs(sorted) do
        parts[#parts + 1] = string.format('%d plot%s at (%d, %d) m', b.plots, b.plots == 1 and '' or 's',
            math.floor(b.x / 100 + 0.5), math.floor(b.y / 100 + 0.5))
    end
    return string.format('%d base%s: %s', #bases, #bases == 1 and '' or 's', table.concat(parts, ', '))
end

return P
