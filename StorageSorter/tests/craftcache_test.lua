-- Offline checks for Scripts/craftcache.lua (the crafting window's count table), against a simulated memory holding a
-- TSet laid out as the game's (found live 2026-12-03), built and rehashed the way UE's TSet does with a stand-in hash.
--   lua5.4 StorageSorter/tests/craftcache_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local C = dofile(here .. '/Scripts/craftcache.lua')
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

-- ---- a simulated memory: bytes by address ---------------------------------------------------------------------------
local function memory()
    local bytes = {}
    local m = { writes = 0 }
    function m.read(at, len)
        local out = {}
        for i = 0, len - 1 do
            local b = bytes[at + i]
            if not b then return nil end
            out[#out + 1] = string.char(b)
        end
        return table.concat(out)
    end
    function m.write(at, s)
        m.writes = m.writes + 1
        for i = 1, #s do bytes[at + i - 1] = s:byte(i) end
        return true
    end
    function m.fill(at, len) for i = 0, len - 1 do bytes[at + i] = 0 end end
    return m
end

-- item names as FNames: comparison index by name, number 0
local NAMES, BYCI, count = {}, {}, 0
local function ci(name)
    if not NAMES[name] then
        count = count + 1
        NAMES[name] = 1000 + count
        BYCI[1000 + count] = name
    end
    return NAMES[name]
end
local function decode(c, n) if n ~= 0 then return nil end return BYCI[c] end
local function key(name) return string.pack('<I4I4', ci(name), 0) end
local function hash(name) return (ci(name) * 2654435761) & 0xffffffff end -- the stand-in for the game's hash

local AT, DATA, HASH = 0x100000, 0x200000, 0x300000
-- A set as the game builds it: elements 0..n-1, linked into hashSize buckets by hash.
local function gameSet(items, max, hashSize, opts)
    opts = opts or {}
    local mem = memory()
    mem.fill(AT, C.HEADER)
    mem.fill(DATA, max * C.ELEM)
    mem.fill(HASH, hashSize * 4)
    local buckets = {}
    for b = 0, hashSize - 1 do buckets[b] = -1 end
    local words = { 0, 0, 0, 0 }
    for i, it in ipairs(items) do
        local idx = i - 1
        local b = hash(it[1]) & (hashSize - 1)
        mem.write(DATA + idx * C.ELEM, key(it[1]) .. string.pack('<i4i4i4', it[2], buckets[b], b))
        buckets[b] = idx
        words[idx // 32 + 1] = words[idx // 32 + 1] | (1 << (idx % 32))
    end
    for b = 0, hashSize - 1 do mem.write(HASH + b * 4, string.pack('<i4', buckets[b])) end
    local n = #items
    mem.write(AT, string.pack('<I8i4i4', DATA, n, max))
    mem.write(AT + 16, string.pack('<I4I4I4I4', words[1], words[2], words[3], words[4]))
    mem.write(AT + 32, string.pack('<I8i4i4i4i4', opts.bitsPtr or 0, n, opts.maxBits or 128, -1, 0))
    mem.write(AT + 56, string.pack('<I8I8i4', 0, HASH, hashSize))
    return mem
end
-- The game's TSet::Rehash: every allocated element relinked by its hash into size buckets.
local function gameRehash(mem, size)
    local h = mem.read(AT, C.HEADER)
    local n = string.unpack('<i4', h, 9)
    local w = { string.unpack('<I4I4I4I4', h, 17) }
    local buckets = {}
    for b = 0, size - 1 do buckets[b] = -1 end
    for i = 0, n - 1 do
        if (w[i // 32 + 1] >> (i % 32)) & 1 == 1 then
            local name = decode(string.unpack('<I4I4', mem.read(DATA + i * C.ELEM, 8)))
            local b = hash(name) & (size - 1)
            mem.write(DATA + i * C.ELEM + 12, string.pack('<i4i4', buckets[b], b))
            buckets[b] = i
        end
    end
    for b = 0, size - 1 do mem.write(HASH + b * 4, string.pack('<i4', buckets[b])) end
    mem.write(AT + 72, string.pack('<i4', size))
end
local function find(mem, name) return C.lookup(mem, decode, AT, name, hash) end

-- ---- reading ---------------------------------------------------------------------------------------------------------
local live = { { 'Silicone', 30 }, { 'T6Machinery', 8 }, { 'PlantFiber', 10 }, { 'FremenComponent2', 3 }, { 'T3VendorComponent1', 1 } }
local mem = gameSet(live, 8, 8)
local counts = C.read(mem, decode, AT)
check('read: the counts as the game holds them', counts and counts.Silicone == 30 and counts.PlantFiber == 10
    and counts.T3VendorComponent1 == 1)
check('read: the game\'s own lookup finds them (the stand-in hash)', find(mem, 'FremenComponent2') == 3 and find(mem, 'Nothing') == nil)

-- ---- existing entries written in place: the hash left alone -------------------------------------------------------------
local n, missing = C.apply(mem, decode, key, AT, { PlantFiber = 40, FremenComponent2 = 12, T3VendorComponent1 = 4 })
check('apply: existing entries written', n == 3 and #missing == 0 and find(mem, 'PlantFiber') == 40 and find(mem, 'T3VendorComponent1') == 4)
check('apply: the hash untouched (no new key)', string.unpack('<i4', mem.read(AT + 72, 4)) == 8 and find(mem, 'Silicone') == 30)
local writes = mem.writes
C.apply(mem, decode, key, AT, { PlantFiber = 40 })
check('apply: nothing written when already right', mem.writes == writes)

-- ---- new keys: into spare room, the set in one bucket, every key still found ----------------------------------------------
n, missing = C.apply(mem, decode, key, AT, { PlantFiber = 40, T6PlasteelComponent = 7, InsulatedFabric = 2 })
check('insert: both new keys written', n == 2 and #missing == 0)
check('insert: one bucket now', string.unpack('<i4', mem.read(AT + 72, 4)) == 1)
check('insert: new keys found', find(mem, 'T6PlasteelComponent') == 7 and find(mem, 'InsulatedFabric') == 2)
check('insert: old keys still found', find(mem, 'Silicone') == 30 and find(mem, 'T6Machinery') == 8 and find(mem, 'PlantFiber') == 40
    and find(mem, 'FremenComponent2') == 12)
local h = mem.read(AT, C.HEADER)
local num, numBits = string.unpack('<i4', h, 9), string.unpack('<i4', h, 41)
local word = string.unpack('<I4', h, 17)
check('insert: count, bits and allocation flags follow', num == 7 and numBits == 7 and word == 0x7f)
-- the game adds an element later and rehashes with its own hash: everything, ours included, found by it
gameRehash(mem, 16)
check('game rehash afterwards: every key found by the game\'s hash', find(mem, 'Silicone') == 30 and find(mem, 'InsulatedFabric') == 2
    and find(mem, 'T6PlasteelComponent') == 7 and find(mem, 'PlantFiber') == 40 and find(mem, 'T3VendorComponent1') == 4)

-- ---- a full set: nothing written over (the window counts other things from it too: "Owned") ------------------------------
mem = gameSet(live, 5, 8) -- 5 of 5
n, missing = C.apply(mem, decode, key, AT, { PlantFiber = 20, FremenComponent2 = 6, T3VendorComponent1 = 2, T6PlasteelComponent = 1 })
check('full: the new key reported as having no place', n == 3 and missing[1] == 'T6PlasteelComponent' and find(mem, 'T6PlasteelComponent') == nil)
check('full: every other entry kept', find(mem, 'Silicone') == 30 and find(mem, 'T6Machinery') == 8 and find(mem, 'PlantFiber') == 20)

-- ---- removed elements (free slots, as the game leaves them): a new key takes the free list's head ----------------------------
-- Removing as TSet does: unlink from its bucket, clear its bit, push it on the free list (PrevFreeIndex +0, NextFreeIndex +4).
local function gameRemove(mem0, name)
    local h0 = mem0.read(AT, C.HEADER)
    local n0 = string.unpack('<i4', h0, 9)
    local size = string.unpack('<i4', h0, 73)
    local idx
    for i = 0, n0 - 1 do
        local e = mem0.read(DATA + i * C.ELEM, 8)
        if decode(string.unpack('<I4I4', e)) == name then idx = i end
    end
    local b = string.unpack('<i4', mem0.read(DATA + idx * C.ELEM + 16, 4))
    local head = string.unpack('<i4', mem0.read(HASH + b * 4, 4))
    local nextOfIdx = string.unpack('<i4', mem0.read(DATA + idx * C.ELEM + 12, 4))
    if head == idx then
        mem0.write(HASH + b * 4, string.pack('<i4', nextOfIdx))
    else
        local i = head
        while i >= 0 do
            local nxt = string.unpack('<i4', mem0.read(DATA + i * C.ELEM + 12, 4))
            if nxt == idx then mem0.write(DATA + i * C.ELEM + 12, string.pack('<i4', nextOfIdx)) break end
            i = nxt
        end
    end
    local firstFree, numFree = string.unpack('<i4i4', h0, 49)
    mem0.write(DATA + idx * C.ELEM, string.pack('<i4i4', -1, firstFree))
    if numFree > 0 then mem0.write(DATA + firstFree * C.ELEM, string.pack('<i4', idx)) end
    local w = string.unpack('<I4', mem0.read(AT + 16 + (idx // 32) * 4, 4)) & ~(1 << (idx % 32))
    mem0.write(AT + 16 + (idx // 32) * 4, string.pack('<I4', w & 0xffffffff))
    mem0.write(AT + 48, string.pack('<i4i4', idx, numFree + 1))
    return idx
end
-- The game adding an element later into a free slot (TSparseArray::AddUninitialized, then the element and its bit), to
-- check the list we leave.
local function gameTakeFree(mem0, name, value)
    local h0 = mem0.read(AT, C.HEADER)
    local firstFree, numFree = string.unpack('<i4i4', h0, 49)
    if numFree == 0 then return nil end
    local nextFree = string.unpack('<i4', mem0.read(DATA + firstFree * C.ELEM + 4, 4))
    mem0.write(AT + 48, string.pack('<i4i4', nextFree, numFree - 1))
    if numFree - 1 > 0 then mem0.write(DATA + nextFree * C.ELEM, string.pack('<i4', -1)) end
    mem0.write(DATA + firstFree * C.ELEM, key(name) .. string.pack('<i4i4i4', value, -1, 0))
    local w = string.unpack('<I4', mem0.read(AT + 16 + (firstFree // 32) * 4, 4)) | (1 << (firstFree % 32))
    mem0.write(AT + 16 + (firstFree // 32) * 4, string.pack('<I4', w & 0xffffffff))
    return firstFree
end
mem = gameSet(live, 5, 8) -- full: 5 of 5
local r1 = gameRemove(mem, 'T6Machinery')
local r2 = gameRemove(mem, 'Silicone')
check('free slots: read skips them', (function() local c = C.read(mem, decode, AT) return c and c.T6Machinery == nil and c.Silicone == nil
    and c.PlantFiber == 10 end)())
n, missing = C.apply(mem, decode, key, AT, { PlantFiber = 11, T6PlasteelComponent = 3 })
local h2 = mem.read(AT, C.HEADER)
local firstFree2, numFree2 = string.unpack('<i4i4', h2, 49)
check('free slots: the new key takes the head of the free list', n == 2 and #missing == 0 and find(mem, 'T6PlasteelComponent') == 3
    and find(mem, 'PlantFiber') == 11 and numFree2 == 1 and firstFree2 == r1)
check('free slots: the count of elements is unchanged', string.unpack('<i4', h2, 9) == 5)
local prevOfNext = string.unpack('<i4', mem.read(DATA + r1 * C.ELEM, 4))
check('free slots: the remaining free slot is the list\'s head (no previous)', prevOfNext == -1)
check('free slots: the game takes the remaining one next', gameTakeFree(mem, 'HealthPack_Channeled_4', 2) == r1)
gameRehash(mem, 8)
check('free slots: consistent for the game\'s rehash', find(mem, 'T6PlasteelComponent') == 3 and find(mem, 'FremenComponent2') == 3
    and find(mem, 'HealthPack_Channeled_4') == 2 and find(mem, 'PlantFiber') == 11 and find(mem, 'T3VendorComponent1') == 1)

-- ---- an exact-size set (the game's copy of the server's, live: 28 of 28): grown with the game's allocator ------------------
-- The simulated allocator moves the block (as a real realloc may), copying the content.
local function withAllocator(mem0, firstSize)
    local nextBlock = 0x400000
    local sizes = { [DATA] = firstSize }
    mem0.reallocs = {}
    mem0.realloc = function(ptr, size)
        local new = nextBlock
        nextBlock = nextBlock + 0x10000
        mem0.fill(new, size)
        if ptr ~= 0 then -- a realloc keeps the old block's content, as far as both reach
            local keep = math.min(size, (assert(sizes[ptr], 'realloc of a block not allocated')))
            if keep > 0 then mem0.write(new, assert(mem0.read(ptr, keep))) end
        end
        sizes[new] = size
        mem0.reallocs[#mem0.reallocs + 1] = { from = ptr, size = size, to = new }
        return new
    end
    return mem0
end
mem = withAllocator(gameSet(live, 5, 8), 5 * C.ELEM)
n, missing = C.apply(mem, decode, key, AT, { PlantFiber = 10213, FremenComponent2 = 13408, T6PlasteelComponent = 899, InsulatedFabric = 524 })
local h3 = mem.read(AT, C.HEADER)
local data3, num3, max3 = string.unpack('<I8i4i4', h3)
check('grow: both missing keys added after growing the elements once', n == 4 and #missing == 0 and #mem.reallocs == 1
    and mem.reallocs[1].from == DATA and data3 == mem.reallocs[1].to and num3 == 7 and max3 >= 7 and max3 <= 128)
check('grow: everything found, old and new, in the moved block', find(mem, 'T6PlasteelComponent') == 899 and find(mem, 'InsulatedFabric') == 524
    and find(mem, 'Silicone') == 30 and find(mem, 'PlantFiber') == 10213)
check('grow: the old block\'s content copied, not the new keys only', (function()
    local c0 = C.read(mem, decode, AT)
    return c0 and c0.T6Machinery == 8 and c0.T3VendorComponent1 == 1
end)())
local withoutAllocator = gameSet(live, 5, 8)
n, missing = C.apply(withoutAllocator, decode, key, AT, { T6PlasteelComponent = 1 })
check('grow: without the allocator (an old bridge), reported as no room', n == 0 and missing[1] == 'T6PlasteelComponent')
mem = withAllocator(gameSet({}, 0, 1), 0)
do -- an empty set: no data, the hash inline
    mem.write(AT, string.pack('<I8i4i4', 0, 0, 0))
    mem.write(AT + 56, string.pack('<i4I4I8i4', -1, 0, 0, 1))
end
n, missing = C.apply(mem, decode, key, AT, { PlantFiber = 10203 })
check('empty set: allocated, the key added, the inline bucket used', n == 1 and #missing == 0 and mem.reallocs[1].from == 0
    and find(mem, 'PlantFiber') == 10203 and string.unpack('<i4', mem.read(AT + 56, 4)) == 0)
mem = withAllocator(gameSet({ { 'Silicone', 3 } }, 1, 1), 1 * C.ELEM)
do -- one element, the hash inline (HashSize 1, no heap)
    mem.write(AT + 56, string.pack('<i4I4I8i4', 0, 0, 0, 1))
end
n, missing = C.apply(mem, decode, key, AT, { Silicone = 30, PlantFiber = 5 })
check('inline hash: kept inline, both found', n == 2 and find(mem, 'Silicone') == 30 and find(mem, 'PlantFiber') == 5
    and string.unpack('<I8', mem.read(AT + 64, 8)) == 0)

-- ---- an empty set as the game leaves it before the server's counts (HashSize 0, live 2026-12-03) -------------------------
mem = withAllocator(gameSet({}, 0, 1), 0)
mem.write(AT, string.pack('<I8i4i4', 0, 0, 0))
mem.write(AT + 56, string.pack('<i4I4I8i4', 0, 0, 0, 0)) -- HashSize 0, no hash memory
check('empty set (HashSize 0): readable, no counts', (function() local c = C.read(mem, decode, AT) return c and next(c) == nil end)())
n, missing = C.apply(mem, decode, key, AT, { PlantFiber = 7 })
check('empty set (HashSize 0): a key added, one inline bucket', n == 1 and string.unpack('<i4', mem.read(AT + 72, 4)) == 1
    and find(mem, 'PlantFiber') == 7)

-- ---- the per-frame check ------------------------------------------------------------------------------------------------
mem = gameSet(live, 8, 8)
local function want(t)
    local w, nz = {}, 0
    for name, c in pairs(t) do
        w[key(name)] = c
        if c ~= 0 then nz = nz + 1 end
    end
    return w, nz
end
check('check: as held', C.check(mem, AT, want({ PlantFiber = 10, FremenComponent2 = 3 })) == true)
check('check: a count changed by the game', C.check(mem, AT, want({ PlantFiber = 11, FremenComponent2 = 3 })) == false)
check('check: absent and wanted 0 matches', C.check(mem, AT, want({ PlantFiber = 10, Nothing = 0 })) == true)
check('check: absent and wanted more than 0 does not', C.check(mem, AT, want({ PlantFiber = 10, Nothing = 4 })) == false)
gameRemove(mem, 'PlantFiber')
check('check: a removed entry (free slot) is absent', C.check(mem, AT, want({ PlantFiber = 10 })) == false
    and C.check(mem, AT, want({ PlantFiber = 0, Silicone = 30 })) == true)
check('check: unreadable layouts are nil', (function()
    local m0 = gameSet(live, 8, 8)
    m0.write(AT + 32, string.pack('<I8', 0x500000))
    return C.check(m0, AT, want({ PlantFiber = 10 })) == nil
end)())
-- no entry added for a zero
mem = gameSet(live, 8, 8)
n, missing = C.apply(mem, decode, key, AT, { PlantFiber = 10, Nothing = 0 })
check('apply: no entry added for a zero', n == 0 and string.unpack('<i4', mem.read(AT + 8, 4)) == 5)
n, missing = C.apply(mem, decode, key, AT, { PlantFiber = 0 })
check('apply: an existing entry set to zero', n == 1 and find(mem, 'PlantFiber') == 0)

-- ---- layouts not as found: nothing read or written ------------------------------------------------------------------------
local function refuses(label, mutate)
    local m0 = gameSet(live, 8, 8)
    mutate(m0)
    local w0 = m0.writes
    local r, why = C.apply(m0, decode, key, AT, { PlantFiber = 99, NewThing = 1 })
    check('refused: ' .. label, r == nil and type(why) == 'string' and m0.writes == w0)
end
refuses('hash size not a power of two', function(m0) m0.write(AT + 72, string.pack('<i4', 12)) end)
refuses('more than 128 elements possible', function(m0) m0.write(AT + 12, string.pack('<i4', 200)) end)
refuses('allocation bits outside', function(m0) m0.write(AT + 32, string.pack('<I8', 0x500000)) end)
refuses('no hash allocation for many buckets', function(m0) m0.write(AT + 64, string.pack('<I8', 0)) end)
refuses('more elements than room', function(m0) m0.write(AT + 8, string.pack('<i4', 9)) end)
refuses('an element that is no item name', function(m0) m0.write(DATA + 2 * C.ELEM, string.pack('<I4I4', 5, 0)) end)
refuses('bits and free count disagree', function(m0) m0.write(AT + 52, string.pack('<i4', 2)) end)
refuses('a free list pointing outside the set', function(m0)
    gameRemove(m0, 'T6Machinery')
    local h0 = m0.read(AT, C.HEADER)
    local ff = string.unpack('<i4', h0, 49)
    m0.write(AT + 48, string.pack('<i4i4', ff, 2)) -- claims two free slots
    m0.write(DATA + ff * C.ELEM + 4, string.pack('<i4', 9999)) -- the next one far outside
    local w0 = string.unpack('<I4', m0.read(AT + 16, 4)) & ~(1 << 4) -- and a second clear bit so the counts agree
    m0.write(AT + 16, string.pack('<I4', w0))
end)
check('refused: unreadable', (function() local m0 = memory() return C.apply(m0, decode, key, AT, { A = 1 }) == nil end)())

-- ---- describe: the set as it is, for the log of a refused one ----------------------------------------------------------------
do
    local function contains(text, part) return text:find(part, 1, true) ~= nil end
    -- a good set with one slot freed: the free list, the entries, the header
    local m0 = gameSet(live, 8, 8)
    gameRemove(m0, 'T6Machinery')
    local d = C.describe(m0, decode, AT)
    check('describe: the header', contains(d, 'num 5, max 8, bits 5 of 128, 1 free from 1, hash size 8'))
    check('describe: the allocation words', contains(d, 'allocation words 0000001d'))
    check('describe: the free slot by the bits and the free list as linked', contains(d, 'free by the bits: 1;')
        and contains(d, 'free list: 1[-1,-1];'))
    check('describe: the entries by name and count', contains(d, 'Silicone=30') and contains(d, 'PlantFiber=10')
        and not contains(d, 'T6Machinery'))

    -- the free list broken as the refusal test does it: outside the set, said as such
    local m1 = gameSet(live, 8, 8)
    gameRemove(m1, 'T6Machinery')
    m1.write(DATA + 1 * C.ELEM + 4, string.pack('<i4', 9999))
    check('describe: a link outside the set is named', contains(C.describe(m1, decode, AT), 'free list: 1[-1,9999]'))
    m1.write(DATA + 1 * C.ELEM + 4, string.pack('<i4', 1))
    check('describe: a loop is named', contains(C.describe(m1, decode, AT), 'free list: 1[-1,1] 1 (again)'))
    m1.write(DATA + 1 * C.ELEM + 4, string.pack('<i4', 2)) -- a link to an allocated slot: marked
    local linked = C.describe(m1, decode, AT)
    check('describe: a link to an allocated slot is marked', contains(linked, 'free list: 1[-1,2] 2[') and contains(linked, ']!'))
    check('describe: unreadable memory', C.describe(memory(), decode, AT) == 'the set is unreadable')

    -- the session's own writes are counted: a key into a free slot, one at the end (after a relink)
    local before = { relinked = C.stats.relinked, freeSlot = C.stats.freeSlot, atEnd = C.stats.atEnd }
    local m2 = gameSet(live, 8, 8)
    gameRemove(m2, 'T6Machinery')
    C.apply(m2, decode, key, AT, { Brand = 1, New = 2 })
    check('stats: one relink, one free slot taken, one added at the end', C.stats.relinked == before.relinked + 1
        and C.stats.freeSlot == before.freeSlot + 1 and C.stats.atEnd == before.atEnd + 1)
    check('describe: names the session\'s writes', contains(C.describe(m2, decode, AT), 'the sorter relinked '
        .. C.stats.relinked .. ', took ' .. C.stats.freeSlot .. ' free slots, added ' .. C.stats.atEnd .. ' at the end, grew '
        .. C.stats.grown))
end

print(string.format('craftcache_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
