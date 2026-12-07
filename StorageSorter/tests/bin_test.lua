-- Offline checks for the Trash Bin's rules (Scripts/bin.lua): what is approved for recycling (what a bin held when it
-- was closed), which stack goes to which Recycler and when, what a request's outcome means, and the bin's status line.
--   lua5.4 StorageSorter/tests/bin_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local B = dofile(here .. '/Scripts/bin.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

local NOW = 1000
local function recycler(key, opts)
    opts = opts or {}
    return { key = key, totem = opts.totem or 7, on = opts.on ~= false, free = opts.free or 25, duration = 5,
        dist = opts.dist or 300, freeVolume = opts.freeVolume }
end
local function bin(key, items, opts)
    opts = opts or {}
    local list = {}
    for i, t in ipairs(items) do list[i] = { id = key .. ':' .. t, template = t, count = opts.count or 1 } end
    local b = { key = key, totem = 7, open = opts.open or false, items = list }
    if opts.totem == false then b.totem = nil end
    return b
end
-- The player opens the bin and closes it again: what it holds then is approved.
local function closed(s, b)
    b.open = true
    B.observe(s, { b })
    b.open = false
    B.observe(s, { b })
    return b
end

do -- a bin closed with stacks in it, a Recycler of its base in reach: its first stack goes there
    local s = B.newState()
    local b = closed(s, bin('b', { 'Latticing', 'Scrap' }))
    local job = B.next(s, { b }, { recycler('r') }, NOW)
    check('job', job and job.item.template == 'Latticing' and job.recycler.key == 'r' and job.bin.key == 'b')
end
do -- only what the bin held when it was closed
    local s = B.newState()
    check('never opened', B.next(s, { bin('b', { 'X' }) }, { recycler('r') }, NOW) == nil)
    local b = closed(s, bin('b', { 'X' }))
    b.items[#b.items + 1] = { id = 'b:Stash', template = 'Stash', count = 1 } -- another mod put it there afterwards
    b.items[1].count = 2                                                     -- and topped up the approved stack
    check('added later', B.next(s, { b }, { recycler('r') }, NOW) == nil)
    closed(s, b)
    check('seen and closed', B.next(s, { b }, { recycler('r') }, NOW) ~= nil)
    b.open = true
    B.observe(s, { b })
    check('open again', s.approved.b == nil and B.next(s, { b }, { recycler('r') }, NOW) == nil)
end
do -- nothing with no Recycler of its base in reach and working, or outside a base
    local s = B.newState()
    local b = closed(s, bin('b', { 'X' }))
    check('far', B.next(s, { b }, { recycler('r', { dist = 700 }) }, NOW) == nil)
    check('other base', B.next(s, { b }, { recycler('r', { totem = 8 }) }, NOW) == nil)
    check('switched off', B.next(s, { b }, { recycler('r', { on = false }) }, NOW) == nil)
    check('output full', B.next(s, { b }, { recycler('r', { free = 2 }) }, NOW) == nil)
    local nb = closed(s, bin('nb', { 'X' }, { totem = false }))
    check('not in a base', B.next(s, { nb }, { recycler('r') }, NOW) == nil)
    check('empty', B.next(s, { closed(s, bin('e', {})) }, { recycler('r') }, NOW) == nil)
end
do -- the nearest working Recycler in reach
    local s = B.newState()
    local job = B.next(s, { closed(s, bin('b', { 'X' })) }, { recycler('far', { dist = 500 }),
        recycler('near', { dist = 200 }), recycler('off', { dist = 100, on = false }) }, NOW)
    check('nearest', job and job.recycler.key == 'near')
end
do -- outcomes: recycled once the stack left the backpack; refused once answered with it still there
    local s = B.newState()
    local b = closed(s, bin('b', { 'Latticing' }))
    B.sent(s, B.next(s, { b }, { recycler('r') }, NOW), 1)
    check('waiting a tick', B.check(s, true, NOW, 1) == nil and s.pending ~= nil and not s.instant)
    local outcome, p = B.check(s, false, NOW + 1, 2)
    check('recycled later', outcome == 'recycled' and p.template == 'Latticing' and s.pending == nil
        and s.lastRecycled.r == NOW + 1 and not s.instant)

    s = B.newState()
    b = closed(s, bin('b', { 'Latticing' }))
    B.sent(s, B.next(s, { b }, { recycler('r') }, NOW), 4)
    check('recycled at once', B.check(s, false, NOW, 4) == 'recycled' and s.instant)

    s = B.newState()
    b = closed(s, bin('b', { 'Granite', 'Latticing' }))
    B.sent(s, B.next(s, { b }, { recycler('r') }, NOW), 1)
    check('not answered yet', B.check(s, true, NOW, 1) == nil and B.check(s, true, NOW + 1, 10) == nil)
    outcome = B.check(s, true, NOW + 2, 1 + B.CONFIRM_TICKS)
    check('refused', outcome == 'refused' and s.pending == nil and s.refused.b.Granite == NOW + 2)
    -- the refused stack (back in the bin, same id) is passed over: the next one is offered
    local nextJob = B.next(s, { b }, { recycler('r') }, NOW + 3)
    check('next one', nextJob and nextJob.item.template == 'Latticing')
    -- offered again after RETRY_S, or once the bin was opened and closed
    local g = bin('b', { 'Granite' })
    check('still refused', B.next(s, { g }, { recycler('r') }, NOW + 3) == nil)
    local later = B.next(s, { g }, { recycler('r') }, NOW + 2 + B.RETRY_S)
    check('retried later', later and later.item.template == 'Granite')
    s.refused.b = { Granite = NOW }
    closed(s, g)
    local reopened = B.next(s, { g }, { recycler('r') }, NOW + 5)
    check('opened again', reopened and reopened.item.template == 'Granite')

    -- once requests are known to be handled when sent, a stack still there at once was refused: no waiting
    s = B.newState()
    s.instant = true
    b = closed(s, bin('b', { 'Granite' }))
    B.sent(s, B.next(s, { b }, { recycler('r') }, NOW), 7)
    check('refused at once', B.check(s, true, NOW, 7) == 'refused')
end
do -- refused right after a recycle: the Recycler is busy, not the stack unwanted
    local s = B.newState()
    local b = closed(s, bin('b', { 'A', 'B' }))
    B.sent(s, B.next(s, { b }, { recycler('r') }, NOW), 1)
    B.check(s, false, NOW + 1, 1) -- A recycled, at once
    table.remove(b.items, 1)
    B.sent(s, B.next(s, { b }, { recycler('r') }, NOW + 1), 1)
    local outcome = B.check(s, true, NOW + 1, 1)
    check('busy', outcome == 'busy' and (s.refused.b == nil or s.refused.b.B == nil) and s.busy.r == NOW + 1 + 6)
    check('busy waits', B.next(s, { b }, { recycler('r') }, NOW + 4) == nil)
    local again = B.next(s, { b }, { recycler('r') }, NOW + 7)
    check('busy over', again and again.item.template == 'B')
end
do -- refused with the Recycler's output nearly full: the output's fault; it is asked again a little later
    local s = B.newState()
    s.instant = true
    local b = closed(s, bin('b', { 'A' }))
    B.sent(s, B.next(s, { b }, { recycler('r') }, NOW), 1)
    local outcome = B.check(s, true, NOW, 1, true)
    check('full', outcome == 'full' and s.refused.b == nil and s.busy.r == NOW + B.FULL_WAIT_S)
    check('full waits', B.next(s, { b }, { recycler('r') }, NOW + 1) == nil)
    check('full over', B.next(s, { b }, { recycler('r') }, NOW + B.FULL_WAIT_S) ~= nil)
    -- an output short of volume counts as full
    check('volume full', B.next(s, { b }, { recycler('v', { freeVolume = 10 }) }, NOW + B.FULL_WAIT_S) == nil)
    check('tight', B.tight(recycler('t', { free = 5 })) and B.tight(recycler('t', { freeVolume = 50 }))
        and not B.tight(recycler('t', { freeVolume = 200 })))
end
do -- work to do: approved stacks in closed bins, not refused
    local s = B.newState()
    check('no work unseen', not B.hasWork(s, { bin('b', { 'X' }) }, NOW))
    local b = closed(s, bin('b', { 'X' }))
    check('work', B.hasWork(s, { b }, NOW))
    s.refused.b = { X = NOW }
    check('no work refused', not B.hasWork(s, { b }, NOW))
    s.refused.b = nil
    b.open = true
    check('no work open', not B.hasWork(s, { b }, NOW))
end
do -- the status line
    local near = recycler('r')
    local function status(items, opts, nearest, setup)
        local s = B.newState()
        local b = bin('b', items, opts)
        if not (opts and opts.unseen) then
            local open = b.open
            closed(s, b)
            b.open = open
        end
        if nearest ~= false then b.nearest = nearest or { recycler = near, dist = 300 } end
        if setup then setup(s) end
        return B.status(s, b, NOW)
    end
    check('status empty', status({}) == 'Recycles what you put in once you close it')
    check('status far', status({}, nil, { recycler = near, dist = 900 }):find('^Build it next to a Recycler') ~= nil)
    check('status no recycler', status({ 'X' }, nil, false) == '1 stack waiting: no Recycler in this base')
    check('status no base', status({ 'X' }, { totem = false }) == 'Not in a base: build it inside one')
    check('status open', status({ 'X', 'Y' }, { open = true }) == '2 stacks waiting: recycled once you close the bin')
    check('status off', status({ 'X' }, nil, { recycler = recycler('r', { on = false }), dist = 300 }) ==
        '1 stack waiting: the Recycler is switched off')
    check('status full', status({ 'X' }, nil, { recycler = recycler('r', { free = 1 }), dist = 300 }) ==
        '1 stack waiting: the Recycler\'s output is full')
    check('status full volume', status({ 'X' }, nil, { recycler = recycler('r', { freeVolume = 5 }), dist = 300 }) ==
        '1 stack waiting: the Recycler\'s output is full')
    check('status recycling', status({ 'X', 'Y' }) == 'Recycling: 2 stacks to go')
    check('status some refused', status({ 'X', 'Y' }, nil, nil, function(s) s.refused.b = { X = NOW } end) ==
        'Recycling: 1 stack to go, 1 the Recycler won\'t take')
    check('status all refused', status({ 'X' }, nil, nil, function(s) s.refused.b = { X = NOW } end) ==
        '1 stack the Recycler won\'t take')
    check('status no room', status({ 'X' }, nil, nil, function(s) s.noRoom = NOW - 2 end) ==
        '1 stack waiting: no room in your backpack')
    check('status waiting far', status({ 'X' }, nil, { recycler = near, dist = 900 }) ==
        '1 stack waiting: recycled when you are next to the Recycler')
    check('status unseen', status({ 'X', 'Y' }, { unseen = true }) ==
        '2 stacks waiting: open and close the bin to have them recycled')
end

do -- scrap (state.always, while "Recycle scrap" is on): recycled without the bin being opened and closed on it
    local s = B.newState()
    local b = bin('b', { 'ScrapIron', 'Latticing' })
    B.observe(s, { b })
    check('never closed: nothing approved', B.next(s, { b }, { recycler('r') }, NOW) == nil)
    s.always = { ScrapIron = true }
    local job = B.next(s, { b }, { recycler('r') }, NOW)
    check('scrap goes without a close', job and job.item.template == 'ScrapIron')
    check('scrap is work for the tick', B.hasWork(s, { b }, NOW))
    b.items[1].count = 50 -- the sorter merged more onto it
    check('a bigger scrap stack still goes', (B.next(s, { b }, { recycler('r') }, NOW) or {}).item == b.items[1])
    table.remove(b.items, 1)
    check('other items still wait for a close', B.next(s, { b }, { recycler('r') }, NOW) == nil)
    b.open = true
    b.items = { { id = 'b:x', template = 'ScrapIron', count = 1 } }
    check('not while the bin is open', B.next(s, { b }, { recycler('r') }, NOW) == nil)
end

print(string.format('bin_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
