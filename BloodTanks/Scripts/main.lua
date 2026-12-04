-- Blood Tanks: a buildable Blood Tank (WiseCore/pieces.lua) that holds 100,000 ml of blood. It is the game's Improved Blood
-- Purifier with another model and its conversion turned off, so blood goes in through the purifier's own window
-- (Deposit / Deposit All, from the blood sacks the player carries). This script, every few seconds and per base:
--   - makes the base's tanks one pool (Scripts/blood.lua): every tank holds the pool and the base's whole capacity,
--     so its window shows the total and one Deposit All fills them all;
--   - tops up the base's blood purifiers from the pool, by setting their blood amounts, and starts the idle ones: an
--     amount set so is processed, but only once the purifier starts, which the game does on its own events (a deposit,
--     switching it on). Its native TurnedOnStateChanged, called as if it had just been switched on, starts it (live,
--     2026-11-29: nine idle purifiers full of blood started at once; setting m_ProcessingIsRunning did nothing, and the
--     game refuses the power toggle action from a mod).
local TAG = '[BloodTanks] '
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local blood = dofile(ROOT .. '/Scripts/blood.lua')

-- A tank is a WiseCore piece (WiseCore/pieces.lua): an Improved Blood Purifier whose building type (row) is ours. The
-- row is written into saves: never change it once tanks are placed.
local TANK_ROW = 'WC_BloodTank'
local PURIFIERS = 'BloodWaterExtractorPlaceable' -- the game's class of both blood purifiers, and so of the tanks
local CAPACITY = 100000                         -- one tank's capacity, millilitres
local EVERY_MS = 2000
-- The bases whose tanks hold the pool (0.2.0 and later), by totem, one per line. A base not listed yet holds 0.1.0's
-- shares, added up once (the launcher keeps this file on updates).
local CONVERTED_FILE = ROOT .. '/converted.txt'

local function log(text) print(TAG .. text .. '\n') end
local function call(f)
    local ok, v = pcall(f)
    if ok then return v end
    return nil
end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local converted = {}
do
    local f = io.open(CONVERTED_FILE, 'r')
    if f then
        for line in f:lines() do
            local totem = line:match('^%s*(%d+)%s*$')
            if totem then converted[totem] = true end
        end
        f:close()
    end
end
local function markConverted(totem)
    converted[totem] = true
    local f = io.open(CONVERTED_FILE, 'w')
    if not f then return log('could not write converted.txt') end
    f:write('; Blood Tanks: the bases whose tanks hold the whole pool (written by the mod)\n')
    for t in pairs(converted) do f:write(t .. '\n') end
    f:close()
end

-- The placed tanks and purifiers, by base: { [totem] = { tanks = { piece }, purifiers = { piece } } }, a piece being
-- { id (its entity), actor, amount, capacity }. Placed means an entity and a base: the game keeps hidden copies with
-- neither.
local function bases()
    local out = {}
    for _, a in ipairs(FindAllOf(PURIFIERS) or {}) do
        if valid(a) and not call(function() return a.bHidden end) and not call(function() return a.m_bIsHologram end) then
            local totem = call(function() return a.m_TotemOwnerEntityId.m_Id end)
            local entity = call(function() return a.EntityId.m_Id end)
            if totem and totem ~= 0 and entity and entity ~= 0 then
                local key = tostring(totem)
                local base = out[key] or { tanks = {}, purifiers = {} }
                out[key] = base
                local tank = call(function() return a.m_BuildingType.Name:ToString() end) == TANK_ROW
                local list = tank and base.tanks or base.purifiers
                list[#list + 1] = { id = tostring(entity), actor = a, amount = call(function() return a.m_CurrentAmount end) or 0,
                    capacity = tank and CAPACITY or (call(function() return a.m_Capacity end) or 0) }
            end
        end
    end
    return out
end

local state = {}   -- totem -> { last (the pool written), seen = { [tank id] = true } }, since loading
local started = {} -- purifier id -> when it was last started (os.time)

local function tick()
    for totem, base in pairs(bases()) do
        if #base.tanks > 0 then
            local s = state[totem]
            local pool, capacity, fed = blood.step(base.tanks, base.purifiers, s and s.last, s and s.seen or {},
                not s and not converted[totem])
            local now = os.time()
            for _, p in ipairs(base.purifiers) do
                if fed[p.id] then call(function() p.actor.m_CurrentAmount = fed[p.id] end) end
                local on = call(function() return p.actor:IsPlaceableOn() end) == true
                local processing = call(function() return p.actor.m_ProcessingIsRunning end) == true
                if blood.shouldStart(on, processing, fed[p.id] or p.amount, now, started[p.id]) then
                    call(function() p.actor:TurnedOnStateChanged(false) end)
                    started[p.id] = now
                end
            end
            for _, t in ipairs(base.tanks) do
                if call(function() return t.actor.m_Capacity end) ~= capacity then
                    call(function() t.actor.m_Capacity = capacity end)
                end
                if math.abs(t.amount - pool) >= 0.01 then call(function() t.actor.m_CurrentAmount = pool end) end
            end
            s = s or { seen = {} }
            s.last = pool
            for _, t in ipairs(base.tanks) do s.seen[t.id] = true end
            state[totem] = s
            if not converted[totem] then markConverted(totem) end
        end
    end
end

-- World loads (the game's LoadMap: going back to the main menu and continuing, travelling). The tanks then hold what
-- the game loaded, which need not be the pool written last (a save from before it), and `state` (the pool written,
-- since loading) would count the difference once per tank: losing blood, or making it. So a world load starts over
-- from the tanks, and nothing runs while a world loads.
local loading = false
if type(RegisterLoadMapPreHook) == 'function' and type(RegisterLoadMapPostHook) == 'function' then
    RegisterLoadMapPreHook(function() loading = true end)
    RegisterLoadMapPostHook(function()
        state, started = {}, {}
        loading = false
    end)
else
    log('this UE4SS has no map load hooks: restart the game after loading another world, or tanks may misread the pool')
end

local failed = false
LoopInGameThreadWithDelay(EVERY_MS, function()
    if loading then return end
    local ok, err = pcall(tick)
    if not ok and not failed then
        failed = true
        log('error: ' .. tostring(err))
    end
end)

local f = io.open(ROOT .. '/mod.json', 'r')
local version = f and f:read('a'):match('"version"%s*:%s*"([^"]*)"') or '?'
if f then f:close() end
log('ready (' .. version .. '): tanks of ' .. CAPACITY .. ' ml, one pool per base, feeding its blood purifiers')
