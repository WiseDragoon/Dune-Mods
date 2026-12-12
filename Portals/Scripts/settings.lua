-- Portals' settings: [Portals] in mod.ini, which the launcher's gear and the settings menus edit (tests/settings_test.lua; no UE4SS calls).
--   ConsolePower  0 to 1000, default 500: the power a Portal Console draws. WiseCore writes it into the console's row when the game
--                 starts (WiseCore/pieces.lua: setting('ConsolePower', ...)), so a change applies at the next start; this file reads it
--                 only to say in the log what mod.ini holds.
--   FuelMultiplier  0.5 to 5, default 1: what a trip costs, as a multiple of the standard price (the user's request, 2026-12-12). The type is
--                 `number`: the launcher's gear (its parser lists integer, number, boolean, string, keybind, enum) and Mod Settings (a decimal
--                 slider, at most three decimal places) both take it.
-- A reader keeps what it read for a few seconds and then looks at the file again, so a change made in a menu reaches the next trip
-- without a restart. Every module that needs a setting makes its own reader (a dofile of a module gives a fresh copy of it).
local S = {}

S.CONSOLE_POWER = { min = 0, max = 1000, default = 500, whole = true }
S.FUEL_MULTIPLIER = { min = 0.5, max = 5, default = 1 }
S.REREAD_S = 5

local function number(values, name, range)
    local v = tonumber(values[name])
    if not v or v ~= v or v == math.huge or v == -math.huge then return range.default end
    v = math.max(range.min, math.min(range.max, v))
    return range.whole and math.floor(v) or v
end

-- The settings in the text of a mod.ini: { consolePower (a whole number), fuelMultiplier }, kept in range; a default for anything missing.
function S.parse(text)
    local values, section = {}, nil
    for line in (text or ''):gmatch('[^\r\n]+') do
        line = line:match('^%s*(.-)%s*$')
        local name = line:match('^%[(.-)%]$')
        if name then
            section = name
        elseif section == 'Portals' and not line:match('^[;#]') then
            local k, v = line:match('^(.-)%s*=%s*(.-)$')
            if k then values[k] = v end
        end
    end
    return { consolePower = number(values, 'ConsolePower', S.CONSOLE_POWER), fuelMultiplier = number(values, 'FuelMultiplier', S.FUEL_MULTIPLIER) }
end

-- A reader of the file at `path`. now() gives seconds (default os.time); read(path) gives the file's text or nil (default io.open).
function S.new(path, now, read)
    now = now or os.time
    read = read or function(p)
        local f = io.open(p, 'r')
        if not f then return nil end
        local text = f:read('a')
        f:close()
        return text
    end
    local reader, last, current = {}, nil, nil
    -- every setting, read again when the last reading is older than REREAD_S (or now when `fresh`)
    function reader.all(fresh)
        local t = now()
        if fresh or not current or not last or t - last >= S.REREAD_S or t < last then
            current, last = S.parse(read(path)), t
        end
        return current
    end
    function reader.fuelMultiplier() return reader.all().fuelMultiplier end
    return reader
end

return S
