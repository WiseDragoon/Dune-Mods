-- Storage Sorter: the Trash Bin's rules (pure Lua; tests/bin_test.lua). What is put in a bin is recycled by a Recycler
-- of its base once the bin is closed: not while its window is open, and as fast as the game allows (the user,
-- 2026-11-29: "to not have to deal with the recycler's terrible UI"; "as instant as possible"). The game recycles only
-- from the player's backpack, and only for a player standing a few metres from the Recycler (verified live 2026-11-29:
-- from 4.3 and 7.1 m; never from 12 m or more, even with every interaction distance raised for the request). So while
-- a bin is closed and the player is within REACH_CM of one of its base's Recyclers, its stacks go one after another
-- into the backpack and the Recycler is asked to recycle each. What it refuses (it doesn't take everything) goes back
-- into the bin and stays: it is offered again once the bin has been opened, or after RETRY_S (a Recycler without power
-- refuses everything for a while).
--
-- Only what the bin held when the player closed its window is recycled (B.observe): the stacks they saw there (and
-- scrap, while the sorter sends it there: state.always). Other
-- mods put items in a base's storages too (NBS's Stash deposits, vehicle pads unloading), and the Storage Sorter's own
-- hidden storage got an item that way; such stacks, and anything left in a bin from before a reload (item ids change),
-- wait until the bin has been opened and closed again.
--
-- Timing: main.lua looks at the bins every TICK_MS. The game doesn't answer a request: a stack gone from the backpack
-- was recycled. Once one is seen gone at once (the request is handled when sent), a stack still there at once was
-- refused; until then a request gets CONFIRM_TICKS.
local B = {}

B.TICK_MS = 100        -- main.lua's bin loop: closing a bin is noticed within this
B.CONFIRM_TICKS = 15   -- ticks a request may take before it counts as refused (until requests are seen handled at once)
B.REACH_CM = 600       -- the player within this of a Recycler (actor to actor): the game took 7.1 m, refused 12.2 m
B.NEAR_BIN_CM = 450    -- a Recycler this close to a bin is next to it: standing at the bin puts the player in reach
B.MIN_FREE_SLOTS = 3   -- fewer free output slots than this and the Recycler is full (one item gave three kinds of part)
B.MIN_FREE_VOLUME = 20 -- the same for its output's free volume (300 in all)
B.TIGHT_SLOTS = 6      -- a refusal with the output this close to full is the output's fault, not the stack's
B.TIGHT_VOLUME = 60
B.FULL_WAIT_S = 5      -- a Recycler whose output was too full is asked again after this (a sort is asked for meanwhile)
B.RETRY_S = 600        -- a refused stack is offered again after this long, or once its bin has been opened

function B.newState()
    -- pending: the request waiting for its outcome; approved[bin key][item id] = its count when the bin was closed;
    -- wasOpen[bin key]; refused[bin key][template] = when; lastRecycled[recycler key] = when; busy[recycler key] = until
    -- when; noRoom = when the backpack last had no room; instant = requests were seen handled when sent; always[template]
    -- = recycled without the bin being closed on it (main.lua sets it)
    return { pending = nil, approved = {}, wasOpen = {}, refused = {}, lastRecycled = {}, busy = {}, noRoom = nil,
        instant = false, always = nil }
end

-- Once a tick, before B.next: notes which bins were just closed, approving what they hold then, and forgets what was
-- approved or refused for a bin while its window is open (the player is changing it).
-- bins = { { key, open, items = { { id, template, count } } } }
function B.observe(state, bins)
    for _, bin in ipairs(bins) do
        if bin.open then
            state.approved[bin.key], state.refused[bin.key] = nil, nil
        elseif state.wasOpen[bin.key] then
            local ok = {}
            for _, it in ipairs(bin.items) do ok[it.id] = it.count end
            state.approved[bin.key] = ok
        end
        state.wasOpen[bin.key] = bin.open
    end
end

-- Whether a stack was in its bin when the bin was last closed (no bigger since: nothing was added to it), or is of an
-- item always recycled (state.always[template]: the scrap the sorter sends to bins, while "Recycle scrap" is on).
local function isApproved(state, bin, it)
    if state.always and state.always[it.template] then return true end
    local ok = state.approved[bin.key]
    local count = ok and ok[it.id]
    return count ~= nil and it.count <= count
end

local function isRefused(state, bin, template, now)
    local list = state.refused[bin.key]
    local at = list and list[template]
    if not at then return false end
    if now - at >= B.RETRY_S then
        list[template] = nil
        return false
    end
    return true
end

local function plural(n, word) return n == 1 and ('1 ' .. word) or (n .. ' ' .. word .. 's') end

-- r = { key, totem, on, free (free output slots), freeVolume (nil if unknown), duration (s), dist (cm from the player) }
function B.full(r) return r.free < B.MIN_FREE_SLOTS or (r.freeVolume ~= nil and r.freeVolume < B.MIN_FREE_VOLUME) end
function B.tight(r) return r.free < B.TIGHT_SLOTS or (r.freeVolume ~= nil and r.freeVolume < B.TIGHT_VOLUME) end

-- A Recycler that can take a request now: switched on, room in its output, not waited for.
function B.usable(state, r, now)
    return r.on and not B.full(r) and (state.busy[r.key] or 0) <= now
end

-- The Recycler for a bin's stacks: the nearest usable one of the bin's base within reach of the player, or nil.
function B.recyclerFor(state, bin, recyclers, now)
    local best
    for _, r in ipairs(recyclers) do
        if r.totem == bin.totem and r.dist <= B.REACH_CM and B.usable(state, r, now) and (not best or r.dist < best.dist) then
            best = r
        end
    end
    return best
end

-- Whether any closed bin holds an approved stack not refused (cheap: no Recyclers needed).
function B.hasWork(state, bins, now)
    for _, bin in ipairs(bins) do
        if not bin.open and bin.totem then
            for _, it in ipairs(bin.items) do
                if isApproved(state, bin, it) and not isRefused(state, bin, it.template, now) then return true end
            end
        end
    end
    return false
end

-- The next stack to recycle: { bin, item, recycler }, or nil. Only approved stacks (B.observe) of closed bins.
-- bins = { { key, totem, open, items = { { id, template, count } } } }
function B.next(state, bins, recyclers, now)
    for _, bin in ipairs(bins) do
        if not bin.open and bin.totem and #bin.items > 0 then
            local r = B.recyclerFor(state, bin, recyclers, now)
            if r then
                for _, it in ipairs(bin.items) do
                    if isApproved(state, bin, it) and not isRefused(state, bin, it.template, now) then
                        return { bin = bin, item = it, recycler = r }
                    end
                end
            end
        end
    end
    return nil
end

-- A request was sent for job (B.next's) in loop tick `tick`: wait for its outcome.
function B.sent(state, job, tick)
    state.pending = { id = job.item.id, template = job.item.template, count = job.item.count, bin = job.bin.key,
        recycler = job.recycler.key, duration = job.recycler.duration, sentTick = tick }
end

-- The pending request's outcome, given whether its stack is still in the backpack and whether its Recycler's output is
-- nearly full (B.tight): 'recycled' once it left; else, once answered (at once if requests are handled when sent,
-- otherwise after CONFIRM_TICKS): 'busy' right after another recycle (the Recycler may still be working on it:
-- m_RecyclingDurationInSec), 'full' with its output nearly full, or 'refused' (the stack's own). The caller puts a stack
-- that wasn't recycled back in its bin. nil while waiting. Also returns the request.
function B.check(state, inBackpack, now, tick, tight)
    local p = state.pending
    if not p then return nil end
    if not inBackpack then
        state.pending = nil
        state.lastRecycled[p.recycler] = now
        if tick == p.sentTick then state.instant = true end
        return 'recycled', p
    end
    local answered = (state.instant and tick == p.sentTick) or tick - p.sentTick >= B.CONFIRM_TICKS
    if not answered then return nil end
    state.pending = nil
    local last, duration = state.lastRecycled[p.recycler], (p.duration or 5) + 1
    if last and now - last <= duration then
        state.busy[p.recycler] = last + duration
        return 'busy', p
    end
    if tight then
        state.busy[p.recycler] = now + B.FULL_WAIT_S
        return 'full', p
    end
    state.refused[p.bin] = state.refused[p.bin] or {}
    state.refused[p.bin][p.template] = now
    return 'refused', p
end

-- The bin's status line (its prompt's title). bin.nearest = { recycler, dist (cm from the bin) }: the nearest Recycler
-- of its base, or nil.
function B.status(state, bin, now)
    if not bin.totem then return 'Not in a base: build it inside one' end
    local n, near = #bin.items, bin.nearest
    local waiting = plural(n, 'stack') .. ' waiting'
    if not near then return n > 0 and (waiting .. ': no Recycler in this base') or 'No Recycler in this base' end
    local far = near.dist > B.NEAR_BIN_CM
    if n == 0 then
        if far then return 'Build it next to a Recycler: what you put in is recycled once you close it' end
        return 'Recycles what you put in once you close it'
    end
    if bin.open then return waiting .. ': recycled once you close the bin' end
    local refused, unseen = 0, 0
    for _, it in ipairs(bin.items) do
        if not isApproved(state, bin, it) then unseen = unseen + 1
        elseif isRefused(state, bin, it.template, now) then refused = refused + 1 end
    end
    local left = n - refused - unseen
    if left == 0 then
        if unseen > 0 then
            return plural(unseen, 'stack') .. ' waiting: open and close the bin to have '
                .. (unseen == 1 and 'it' or 'them') .. ' recycled'
                .. (refused > 0 and (' (' .. refused .. ' the Recycler won\'t take)') or '')
        end
        return plural(n, 'stack') .. ' the Recycler won\'t take'
    end
    local r = near.recycler
    waiting = plural(left, 'stack') .. ' waiting'
    if not r.on then return waiting .. ': the Recycler is switched off' end
    if B.full(r) then return waiting .. ': the Recycler\'s output is full' end
    if state.noRoom and now - state.noRoom < 10 then return waiting .. ': no room in your backpack' end
    if far then return waiting .. ': recycled when you are next to the Recycler' end
    return 'Recycling: ' .. plural(left, 'stack') .. ' to go'
        .. (refused > 0 and (', ' .. refused .. ' the Recycler won\'t take') or '')
end

return B
