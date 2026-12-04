-- Blood Tanks: how blood moves between a base's tanks and blood purifiers. Pure Lua (no game calls), so
-- tests/blood_test.lua runs it with lua5.4.
local B = {}

B.STEP = 1 -- millilitres: a purifier top-up smaller than this is not written

-- One pass over a base. Its tanks are one pool, like its water storage (the user, 2026-11-29): every tank holds and
-- shows the whole pool and the whole capacity, so one Deposit All in any tank fills all of them, and each window shows
-- the base's total. The pool lives in the tanks' amounts, which the game saves, so it survives a reload.
--   tanks: { { id (stable: the piece's entity), amount (as read now), capacity (the tank's own) } };
--   purifiers: { { id, amount, capacity } };
--   last: the pool written to the tanks at the previous pass (nil: the first pass over this base since loading);
--   seen: { [id] = true }: the tanks seen since loading (they hold `last`);
--   shares: at a first pass, the tanks hold shares of the pool (Blood Tanks 0.1.0 split it) instead of the pool.
-- Returns the pool to write to every tank, the base's tank capacity, and { [purifier id] = amount } to write.
function B.step(tanks, purifiers, last, seen, shares)
    local capacity, pool = 0, 0
    for _, t in ipairs(tanks) do capacity = capacity + t.capacity end
    if last == nil then
        -- each tank holds the pool; a deposit since the last write is in one of them, so the most is the pool
        for _, t in ipairs(tanks) do pool = shares and pool + t.amount or math.max(pool, t.amount) end
    else
        -- a deposit shows as a tank holding more than was written. A tank first seen now adds nothing: built, it
        -- is empty; loaded late, it holds an older copy of the pool.
        pool = last
        for _, t in ipairs(tanks) do
            if seen[t.id] then pool = pool + t.amount - last end
        end
    end
    pool = math.max(0, math.min(pool, capacity)) -- a dismantled tank takes the blood beyond what is left
    local fed = {}
    for _, p in ipairs(purifiers) do
        local take = math.min(math.max(0, p.capacity - p.amount), pool)
        if take >= B.STEP then
            fed[p.id] = p.amount + take
            pool = pool - take
        end
    end
    return pool, capacity, fed
end

-- A purifier given blood by the mod doesn't start by itself: the game starts processing on its own events (a
-- deposit, switching it on), and an amount set from outside isn't one (live 2026-11-29: purifiers filled from the
-- tanks stayed idle until switched off and on). Should an idle one be started now? It must be on, hold blood and be
-- idle; one that didn't start is tried again only after RESTART_EVERY_S (a purifier that can't run, say for lack of
-- power, isn't started every pass). now and last: seconds (last nil: never tried).
B.RESTART_EVERY_S = 30
function B.shouldStart(on, processing, amount, now, last)
    return on and not processing and amount > 0 and (last == nil or now - last >= B.RESTART_EVERY_S)
end

return B
