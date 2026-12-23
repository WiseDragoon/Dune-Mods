-- Storage Sorter: the vehicle service's rules (pure Lua, no game calls: tests/service_test.lua). A base with a Vehicle
-- Service Crane keeps its parked vehicles repaired, fuelled and their guns loaded after each trip, from the base's
-- storage. Scripts/main.lua runs it, Scripts/game.lua does what the game needs.
-- The user's rules (2026-12-08): repair spends ONE wire at a time on the most damaged part, until the wires or the damage
-- run out, so that if the storage runs out of wires every part at least works; a wrecked part (0%) counts as the most
-- damaged; how it is restored is nobody's business, only the wires it costs.
local S = {}

S.WIRE_RAW = 25 -- raw durability one Welding Wire restores (the torch's own use; the user agreed, 2026-12-08)

-- The repair of a vehicle's modules with `wires` Welding Wires. modules: { { uid, max (raw), rel (0..1) } }. Returns
-- the changed modules { { uid, rel (the new value; exactly 1 when it is whole) } } and the wires used (every wire
-- restores up to S.WIRE_RAW of the part it goes to; the last wire of a part may restore less).
function S.repair(modules, wires)
    local parts = {}
    for _, m in ipairs(modules) do
        if m.max and m.max > 0 and m.rel then
            local rel = math.max(0, math.min(1, m.rel))
            parts[#parts + 1] = { uid = m.uid, max = m.max, raw = rel * m.max, start = rel }
        end
    end
    local used = 0
    while used < wires do
        local worst
        for _, p in ipairs(parts) do
            if p.max - p.raw > 0.5 and (not worst or p.raw / p.max < worst.raw / worst.max) then worst = p end
        end
        if not worst then break end -- everything is whole
        worst.raw = math.min(worst.max, worst.raw + S.WIRE_RAW)
        used = used + 1
    end
    local changed = {}
    for _, p in ipairs(parts) do
        local rel = (p.max - p.raw <= 0.5) and 1 or p.raw / p.max
        if rel ~= p.start then changed[#changed + 1] = { uid = p.uid, rel = rel } end
    end
    return changed, used
end

-- Whether any part of the vehicle needs a wire (the same half raw point `repair` ignores).
function S.damaged(modules)
    for _, m in ipairs(modules) do
        if m.max and m.max > 0 and m.rel and (1 - math.min(1, m.rel)) * m.max > 0.5 then return true end
    end
    return false
end

-- What each vehicle gun is loaded with: the item's template, the setting (a field of main.lua's cfg) that says how many, and its
-- name in the log. The game's own weapon rows say so (DT_WeaponsAndMods_Vehicle's m_AmmoInventoryItem, read live 2026-12-23).
local ROCKETS = { template = 'RocketAmmo', limit = 'rockets', name = 'rockets' }
local GEL = { template = 'Napalm', limit = 'gel', name = 'Incendiary Gel' }
local DARTS = { template = 'HeavyAmmo', limit = 'darts', name = 'Heavy Darts' }

-- The ammunition of a gun, by the name of the part it is: TankFire_6 (the Regis Tank's flamethrower), TankDart_6 and
-- TankDart_Unique_DmgIncrease_06 (its two dart guns), BuggyLauncher_6, OrnithopterMediumLauncher_6... Every gun but the tank's
-- is a rocket launcher. nil for another gun of the tank: nothing is put in it.
function S.ammoFor(part)
    if part:find('^TankFire_') then return GEL end
    if part:find('^TankDart_') then return DARTS end
    if not part:find('^Tank') then return ROCKETS end
end

-- Which stacks to take `need` items from. stacks: { { id, count } } (any order). Returns { { stack, take } } covering
-- as much of `need` as the stacks hold, with the fewest moves: the smallest stack that holds all of it, else the
-- biggest stacks first. The second result is how many could not be covered.
function S.take(stacks, need)
    local plan = {}
    if need <= 0 then return plan, 0 end
    local fit
    for _, s in ipairs(stacks) do
        if s.count >= need and (not fit or s.count < fit.count) then fit = s end
    end
    if fit then return { { stack = fit, take = need } }, 0 end
    local sorted = {}
    for _, s in ipairs(stacks) do if s.count > 0 then sorted[#sorted + 1] = s end end
    table.sort(sorted, function(a, b) return a.count > b.count end)
    for _, s in ipairs(sorted) do
        if need <= 0 then break end
        local n = math.min(s.count, need)
        plan[#plan + 1] = { stack = s, take = n }
        need = need - n
    end
    return plan, need
end

-- ---- which vehicles are waiting for the service -------------------------------------------------------------------
-- A vehicle that finished a trip (Scripts/vehicles.lua says so) waits until what it needs is done: repaired, fuelled and
-- stocked, or nothing more the base can give (the next round looks again: stock that arrives is used).
function S.newState() return { waiting = {} } end

-- vehicles due after a trip: { [key] = totem }. A vehicle already waiting keeps its place.
function S.arrive(state, due)
    for key, totem in pairs(due or {}) do
        if not state.waiting[key] then state.waiting[key] = { totem = totem } end
    end
end

-- The waiting vehicles that are in the list of vehicles seen now ({ { key } }), in the order of that list.
function S.waitingIn(state, list)
    local out = {}
    for _, v in ipairs(list) do
        if state.waiting[v.key] then out[#out + 1] = v end
    end
    return out
end

-- The service for the vehicle is complete (or the vehicle took a trip again: it is due again later).
function S.finish(state, key) state.waiting[key] = nil end

return S
