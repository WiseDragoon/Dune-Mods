-- What stands round each Portal Console: its frame, whether the opening is clear, whether it has power, and the shield that follows.
-- Every second consoles.lua hands over the placed consoles ({ actor, key, id, x, y, z, yaw, ... }) and this fills in, for each:
--   frame, gate   the portal frame it belongs to (frame.lua: two stacks of pillars with an arc over each tile of the gap, the nearest to the
--                 console, one console to a frame) and its gate, whose FRONT is the side the console points to (the build arrow: frame.facing);
--   built, why    the frame stands and its opening is clear; otherwise why not, in a sentence for the title and the log;
--   enabled, powered   the console is switched on (IsPlaceableOn) and its base's power circuits produce at least what they consume
--                 (BP_Totem_C.m_PowerCircuits: TotemCircuitPower { m_TotalPowerProduction, m_TotalPowerConsumption }, read 2026-12-11);
--   fuel, fuelWhy the Spice Residue in the console's storage (stock.lua; W.fuelOf reads it), or 0 and the reason it could not be read;
--   colour        what the shield shows: 'off', 'red' or 'green' (network.lua shield), which is applied to the spawned shield (shield.lua).
-- The numbers of cfg are the pieces' own (PLAN: Probe 2, the arc and pillar sections), not guesses of the portal's.
--
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes UE4SS; pcall cannot catch it).
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local N = dofile(ROOT .. '/Scripts/network.lua')
local settings = dofile(ROOT .. '/Scripts/settings.lua').new(ROOT .. '/mod.ini')
local frame = dofile(ROOT .. '/Scripts/frame.lua')
local placed = dofile(ROOT .. '/Scripts/placed.lua')
local opening = dofile(ROOT .. '/Scripts/opening.lua')
local shield = dofile(ROOT .. '/Scripts/shield.lua')
local stock = dofile(ROOT .. '/Scripts/stock.lua')

local W = {}

W.CFG = {
    pillarHeight = 384,   -- one pillar piece, one storey (spots.lua)
    tile = 512,           -- an arc's length: the step of the grid
    arcRise = 0,          -- the arc's origin is the middle of its top face, at the stack's top (WiseCore arc piece)
    tol = 15,             -- cm a piece may be off its spot (the built pieces were 0.0 cm off)
    yawTol = 6,           -- degrees
    maxSpan = 16,         -- tiles between the two stacks, at most (only a bound on the search: a Carrier Ornithopter needs a frame of 6 tiles or more)
    maxPillars = 10,      -- pillars in a stack, at most (the most spots.lua lets you build; a taller column would be cut into two stacks)
    pillarWidth = 121,    -- the sheath's width (the column is 118 x 115)
    arcThickness = 112,   -- what the arc takes from the opening's height: 118 thick, 5.5 cm over the pillars' top
    consoleReach = 800,   -- the console stands at most this far (cm) from the line between the stacks...
    consoleDz = 250,      -- ...and at most this far above or below the frame's floor
}
W.FUEL = 'SpiceResidue'
-- The Spice Residue the console's storage holds: a number, or nil and a sentence. A field so that tests can stand in for the game.
function W.fuelOf(p) return stock.count(p.actor, W.FUEL) end
-- Takes `amount` of it out: how many went, and a sentence when not all did. Here and not in consoles.lua: stock.lua remembers the items by their ids, which last
-- one map, and W.forget clears only this copy of it (consoles.lua had its own, never cleared, and the game refused some payments after map trips, 2026-12-24).
function W.take(p, amount)
    local ctx, why = stock.context()
    if not ctx then return 0, why end
    return stock.take(ctx, p.actor, W.FUEL, amount)
end

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

-- The power of every base: totem entity id -> { produced, consumed } over its circuits.
local function circuits()
    local by = {}
    for _, t in ipairs(call(function() return FindAllOf('DunePlaceableTotem') end) or {}) do
        local id = valid(t) and call(function() return t.EntityId.m_Id end)
        local arr = id and call(function() return t.m_PowerCircuits end)
        local n = arr and call(function() return #arr end)
        if id and n then
            local produced, consumed = 0, 0
            for i = 1, n do
                produced = produced + (call(function() return arr[i].m_TotalPowerProduction end) or 0)
                consumed = consumed + (call(function() return arr[i].m_TotalPowerConsumption end) or 0)
            end
            by[id] = { produced = produced, consumed = consumed }
        end
    end
    return by
end

-- Updates every console record (see the head of the file); `told` is the caller's table of what was logged for each console,
-- log(text) writes a line. `remote` (optional) lists the portals of the other maps (maps.lua), which a console may go to: they only count
-- as destinations for the shields. Returns nothing: the records are changed.
function W.update(list, told, log, remote)
    local pillars, arcs = placed.list()
    local frames = frame.find(pillars, arcs, W.CFG)
    local owner = frame.assign(frames, list, W.CFG)
    local power = circuits()
    for i, p in ipairs(list) do
        -- power
        local on = call(function() return p.actor:IsPlaceableOn() end)
        p.enabled = on ~= false
        local totem = call(function() return p.actor.m_TotemOwnerEntityId.m_Id end)
        local c = totem and power[totem]
        p.powered = p.enabled and not (c and c.produced < c.consumed)
        p.fuel, p.fuelWhy = W.fuelOf(p)
        p.fuel = p.fuel or 0
        -- the frame, and what stands in its opening
        local f = owner[i]
        p.frame, p.gate, p.built, p.why = f, nil, false, 'No portal frame'
        if f then
            local fx, fy = frame.facing(p.yaw)
            p.gate = frame.gate(f, W.CFG, { x = fx, y = fy })
            local ignore = { p.actor, shield.actor(p.key) }
            local blocker = opening.blocker(p.actor, p.gate, ignore)
            if blocker then
                p.why = 'Something stands in the portal'
                p.blocker = blocker
            else
                p.built, p.why, p.blocker = true, nil, nil
            end
        end
    end
    -- the shield, now that every console's state is known (the colour depends on the destination's)
    local all = list
    if remote and #remote > 0 then
        all = {}
        for _, p in ipairs(list) do all[#all + 1] = p end
        for _, p in ipairs(remote) do all[#all + 1] = p end
    end
    local keep = {}
    for _, p in ipairs(list) do
        keep[p.key] = true
        p.colour, p.reason = N.status(all, p, N.cost('player', settings.fuelMultiplier()))
        if p.gate and p.built and p.colour ~= 'off' then
            local ok, why = shield.show(p.actor, p.key, p.gate, p.colour)
            if not ok then p.colour, p.shieldWhy = 'off', why end
        else
            shield.hide(p.key)
        end
        local state = string.format('%s|%s|%s|%s|%s', tostring(p.built), tostring(p.why), tostring(p.colour) .. tostring(p.reason), tostring(p.powered),
            p.gate and string.format('%.0f', p.gate.yaw) or '-') -- a console turned round changes the front: told again
        local fuelNow = p.fuelWhy and ('unread: ' .. p.fuelWhy) or tostring(p.fuel)
        if told[p.key .. '#fuel'] ~= fuelNow then
            told[p.key .. '#fuel'] = fuelNow
            log(string.format('%s: %s', N.title(p), p.fuelWhy and ('its Spice Residue cannot be read (' .. p.fuelWhy .. ')') or
                (tostring(p.fuel) .. ' Spice Residue in its storage')))
        end
        if told[p.key] ~= state then
            told[p.key] = state
            if p.frame then
                local f = p.frame
                log(string.format('%s: portal frame of %d tile%s, %.0f cm high, front toward %.0f degrees (console at yaw %.0f); %s; power %s; shield %s%s',
                    N.title(p), f.tiles, f.tiles == 1 and '' or 's', f.height, p.gate.yaw, p.yaw, p.built and 'the opening is clear' or
                    ('something stands in the opening (' .. tostring(p.blocker) .. ')'), p.powered and 'on' or 'off', p.colour .. (p.reason and (' (' .. p.reason .. ')') or ''),
                    p.shieldWhy and (' (' .. p.shieldWhy .. ')') or ''))
            else
                log(string.format('%s: no portal frame within reach (%d pillar%s and %d arc%s standing); power %s; shield %s', N.title(p), #pillars,
                    #pillars == 1 and '' or 's', #arcs, #arcs == 1 and '' or 's', p.powered and 'on' or 'off', p.colour .. (p.reason and (' (' .. p.reason .. ')') or '')))
            end
        end
    end
    shield.keepOnly(keep)
end

-- The world changed: the shields went with it.
function W.forget()
    shield.forget()
    stock.forget()
end

return W
