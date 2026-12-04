-- DragBuild: its settings (mod.ini, edited in the launcher's gear or in Mod Settings, the game's Settings page). Pure:
-- tests/plan_test.lua runs it offline. Every value is checked and clamped; anything missing or unreadable is its default.
local S = {}

S.DEFAULTS = { oneClick = true, dragging = true, holdMs = 250, vertical = true, flyKey = 'F7', fastKey = 'LeftShift',
    flySpeed = 15, fastSpeed = 30 }
S.LIMITS = { holdMs = { 100, 1000 }, flySpeed = { 5, 60 }, fastSpeed = { 5, 100 } }

-- The [DragBuild] section of an ini file: { key = text }; {} when the file can't be read.
function S.read(path)
    local values = {}
    local f = path and io.open(path, 'r')
    if not f then return values end
    local section = ''
    for line in f:lines() do
        line = line:match('^%s*(.-)%s*$')
        local name = line:match('^%[(.-)%]$')
        if name then
            section = name
        elseif section == 'DragBuild' and line ~= '' and not line:match('^[;#]') then
            local k, v = line:match('^(.-)%s*=%s*(.-)$')
            if k then values[k] = v end
        end
    end
    f:close()
    return values
end

local function bool(text, default)
    if type(text) ~= 'string' or not text:match('%S') then return default end
    local t = text:lower():match('^%s*(.-)%s*$')
    if t == 'true' or t == '1' or t == 'yes' or t == 'on' then return true end
    if t == 'false' or t == '0' or t == 'no' or t == 'off' then return false end
    return default
end

local function int(text, default, limits)
    local n = tonumber(text)
    if not n or n ~= n or n == math.huge or n == -math.huge then return default end
    n = math.floor(n + 0.5)
    return math.max(limits[1], math.min(limits[2], n))
end

-- An Unreal key name (the launcher's keybind type stores them: F7, LeftShift, SpaceBar...).
local function keyName(text, default)
    if type(text) ~= 'string' then return default end
    local k = text:match('^%s*(.-)%s*$')
    if k == '' or k == 'None' or not k:match('^[%w_]+$') then return default end
    return k
end

-- The settings from the ini's values: { oneClick, dragging, holdMs, vertical, flyKey, fastKey, flySpeed, fastSpeed }.
function S.parse(values)
    values = values or {}
    local d = S.DEFAULTS
    return {
        oneClick = bool(values.OneClick, d.oneClick),
        dragging = bool(values.Dragging, d.dragging),
        holdMs = int(values.DragHoldMs, d.holdMs, S.LIMITS.holdMs),
        vertical = bool(values.VerticalFoundations, d.vertical),
        flyKey = keyName(values.FlyKey, d.flyKey),
        fastKey = keyName(values.FastKey, d.fastKey),
        flySpeed = int(values.FlySpeed, d.flySpeed, S.LIMITS.flySpeed),
        fastSpeed = int(values.FastFlySpeed, d.fastSpeed, S.LIMITS.fastSpeed),
    }
end

-- One line for the log.
function S.describe(c)
    return string.format('one click %s, dragging %s (hold %d ms, vertical foundations %s), fly %s (fast %s), %d m/s (fast %d m/s)',
        c.oneClick and 'on' or 'off', c.dragging and 'on' or 'off', c.holdMs, c.vertical and 'on' or 'off', c.flyKey,
        c.fastKey, c.flySpeed, c.fastSpeed)
end

-- A key's name as players read it: SpaceBar -> Space, LeftControl -> Left Ctrl, LeftShift -> Left Shift.
local SHOWN = { SpaceBar = 'Space', LeftControl = 'Left Ctrl', RightControl = 'Right Ctrl', LeftMouseButton = 'Left Mouse',
    RightMouseButton = 'Right Mouse', MiddleMouseButton = 'Middle Mouse' }
function S.keyText(k)
    if SHOWN[k] then return SHOWN[k] end
    return (tostring(k):gsub('(%l)(%u)', '%1 %2'))
end

return S
