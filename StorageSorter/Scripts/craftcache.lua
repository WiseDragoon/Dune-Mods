-- Storage Sorter: the crafting window's count table (crafting with every base's storage, 0.8.0). Found live 2026-12-03
-- (MODDING-NOTES, "Crafting windows"): the window's "(have)" counts, and with them its Craft, Craft Amount and Max
-- buttons, come from a TMap<EItemTemplateID (an FName), int32> in the player's
-- AvailableCraftingResourcesPlayerCacheSubsystem (+128). The game fills it from the server when a window opens and then
-- follows item events; the mod writes there what all the player's bases hold, so the buttons count everything, and
-- brings the materials when an order is placed (the game's server crafts only from real items: an order the base can't
-- pay is refused, tested live).
--
-- The map is a TSet of 20-byte elements: key (FName: comparison index, number), value (int32), HashNextId, HashIndex.
-- Header (from the map's start): elements data, num, max (+0); allocation bits inline (+16..31), their secondary pointer
-- (+32), NumBits (+40), MaxBits (+44); FirstFreeIndex (+48), NumFreeIndices (+52); hash inline (+56), hash pointer (+64),
-- HashSize (+72). The key's hash isn't FName's usual one (no common hash matched 31 samples), so the set is relinked into
-- one bucket before a key is added: still a valid TSet (a lookup walks the chain of all elements: tens of them), and the
-- game rehashes it with its own hash the next time it adds an element (TSet::ConditionalRehash). A key is added in a
-- free slot (as TSparseArray takes one), else at the end, the elements grown with the game's own allocator when full;
-- never over another item's entry. The game replaces the whole set with the server's when a window opens, exactly
-- sized (28 of 28: an ingredient the base has none of has no entry, live), then adds, removes and grows it itself.
--
-- mem: { read(address, length) -> bytes or nil, write(address, bytes) -> bool, realloc(address, size) -> new address or
-- nil (the game's allocator: the native bridge's NativeRealloc; without it, no room is made) }; name(ci, number) -> text
-- or nil; key(text) -> 8 bytes or nil. Pure Lua over these (tests/craftcache_test.lua simulates the memory).
local C = {}

C.SUBSYSTEM = 'AvailableCraftingResourcesPlayerCacheSubsystem'
C.SUBSYSTEM_SIZE = 352 -- its class size (build 26983797): anything else, and the layout is not trusted
C.MAP_AT, C.ELEM, C.HEADER = 128, 20, 80
-- What this session's writes did to the set (named in the log line of a refused set, C.describe: a refusal with every
-- count 0 is the game's own doing, not ours).
C.stats = { relinked = 0, freeSlot = 0, atEnd = 0, grown = 0 }

local function u32(s, o) return (string.unpack('<I4', s, o + 1)) end
local function i32(s, o) return (string.unpack('<i4', s, o + 1)) end
local function u64(s, o) return (string.unpack('<I8', s, o + 1)) end
local function plausible(p) return p >= 0x10000 and p < 0x7fffffffffff end

-- The set at address `at`: its header fields and its elements { key (8 bytes), name, count, next, bucket }, or nil and
-- why (a layout not as found: nothing is read or written then).
function C.load(mem, name, at)
    local h = mem.read(at, C.HEADER)
    if not h or #h < C.HEADER then return nil, 'unreadable' end
    local m = {
        at = at, data = u64(h, 0), num = i32(h, 8), max = i32(h, 12), bitsPtr = u64(h, 32),
        numBits = i32(h, 40), maxBits = i32(h, 44), firstFree = i32(h, 48), numFree = i32(h, 52),
        hashPtr = u64(h, 64), hashSize = i32(h, 72), words = { u32(h, 16), u32(h, 20), u32(h, 24), u32(h, 28) },
    }
    if m.num < 0 or m.max < m.num or m.max > 4096 then return nil, 'bad element counts' end
    if m.num > 0 and not plausible(m.data) then return nil, 'bad element data' end
    -- HashSize 0: an empty set (no element yet: the window just opened, before the server's counts, live 2026-12-03)
    if m.hashSize == 0 and m.num == 0 then m.empty = true
    elseif m.hashSize < 1 or m.hashSize > 65536 or (m.hashSize & (m.hashSize - 1)) ~= 0 then return nil, 'bad hash size' end
    -- the hash: on the heap, or (a set of up to 3 elements: one bucket) inline at +56 (TInlineAllocator<1>)
    if m.hashPtr == 0 then
        if m.hashSize > 1 then return nil, 'no hash allocation' end
        m.buckets = at + 56
    elseif plausible(m.hashPtr) then
        m.buckets = m.hashPtr
    else
        return nil, 'bad hash allocation'
    end
    if m.numBits ~= m.num or m.numFree < 0 or m.numFree > m.num then return nil, 'bad allocation counts' end
    if m.bitsPtr ~= 0 or m.maxBits > 128 or m.max > 128 then return nil, 'allocation bits not inline' end
    -- the allocated elements (a removed one is a free slot: its bit clear, its bytes a free-list link)
    m.elems, m.order = {}, {}
    if m.num > 0 then
        local raw = mem.read(m.data, m.num * C.ELEM)
        if not raw then return nil, 'unreadable elements' end
        local free = 0
        for i = 0, m.num - 1 do
            if (m.words[i // 32 + 1] >> (i % 32)) & 1 == 1 then
                local o = i * C.ELEM
                local text = name(u32(raw, o), u32(raw, o + 4))
                if type(text) ~= 'string' or text == '' then return nil, 'an element is not an item name' end
                m.elems[i] = { key = raw:sub(o + 1, o + 8), name = text, count = i32(raw, o + 8), next = i32(raw, o + 12),
                    bucket = i32(raw, o + 16) }
                m.order[#m.order + 1] = i
            else
                free = free + 1
            end
        end
        if free ~= m.numFree then return nil, 'allocation bits and free count disagree' end
        -- the free list (each free slot's link: PrevFreeIndex +0, NextFreeIndex +4), walked whole before anything is
        -- written: every link a free slot of this set, each once, the count matching
        local seen, i, prev, steps = {}, m.firstFree, -1, 0
        while i ~= -1 do
            if i < 0 or i >= m.num or m.elems[i] or seen[i] or steps >= m.numFree then return nil, 'bad free list' end
            local o = i * C.ELEM
            if i32(raw, o) ~= prev then return nil, 'bad free list' end
            seen[i], prev, steps = true, i, steps + 1
            i = i32(raw, o + 4)
        end
        if steps ~= m.numFree then return nil, 'bad free list' end
    elseif m.numFree ~= 0 or m.firstFree ~= -1 then
        return nil, 'bad free list'
    end
    return m
end

-- Every element into bucket 0 (HashSize 1): elements chained in index order.
local function oneBucket(mem, m)
    if m.hashSize == 1 then return true end -- (an empty set, HashSize 0, gets its one bucket here too)
    for k, i in ipairs(m.order) do
        local nextId = m.order[k + 1] or -1
        if not mem.write(m.data + i * C.ELEM + 12, string.pack('<i4i4', nextId, 0)) then return false end
        m.elems[i].next, m.elems[i].bucket = nextId, 0
    end
    if not mem.write(m.buckets, string.pack('<i4', m.order[1] or -1)) then return false end
    if not mem.write(m.at + 72, string.pack('<i4', 1)) then return false end
    m.hashSize = 1
    C.stats.relinked = C.stats.relinked + 1
    return true
end

-- Makes the set hold counts[name] for each name of `counts` ({ [template] = count }). Existing entries are written in
-- place; a missing one goes into a free slot or spare room. Returns how many were written, and the names it found no
-- place for.
function C.apply(mem, name, key, at, counts)
    local m, why = C.load(mem, name, at)
    if not m then return nil, why end
    local byName, written, missing = {}, 0, {}
    for _, i in ipairs(m.order) do byName[m.elems[i].name] = i end
    local todo = {}
    for template, count in pairs(counts) do
        local i = byName[template]
        if i then
            if m.elems[i].count ~= count then
                if not mem.write(m.data + i * C.ELEM + 8, string.pack('<i4', count)) then return nil, 'write failed' end
                written = written + 1
            end
        elseif count ~= 0 then -- absent counts as none: no entry added for a zero
            todo[#todo + 1] = template
        end
    end
    if #todo == 0 then return written, missing end
    table.sort(todo)
    if not oneBucket(mem, m) then return nil, 'write failed' end
    for _, template in ipairs(todo) do
        local k = key(template)
        local i
        if not k or #k ~= 8 then
            i = nil
        elseif m.numFree > 0 then
            -- a free slot, taken as TSparseArray does: the head of the free list (its link: PrevFreeIndex +0,
            -- NextFreeIndex +4), the next one becomes the head
            i = m.firstFree
            local link = mem.read(m.data + i * C.ELEM, 8)
            if not link or i < 0 or i >= m.num or m.elems[i] then return nil, 'bad free list' end
            local nextFree = i32(link, 4) -- checked with the whole list in C.load
            if not mem.write(m.at + 48, string.pack('<i4i4', nextFree, m.numFree - 1)) then return nil, 'write failed' end
            if m.numFree - 1 > 0 and nextFree >= 0 then
                if not mem.write(m.data + nextFree * C.ELEM, string.pack('<i4', -1)) then return nil, 'write failed' end
            end
            m.firstFree, m.numFree = nextFree, m.numFree - 1
            C.stats.freeSlot = C.stats.freeSlot + 1
        elseif m.num < 128 then
            if m.num >= m.max then
                -- no room: grown with the game's own allocator, as TArray grows (the game reallocates and frees it later)
                if not mem.realloc then
                    i = nil
                else
                    local newMax = math.min(128, m.num + math.max(16, #todo))
                    local data = mem.realloc(m.num > 0 and m.data or 0, newMax * C.ELEM)
                    if data and plausible(data) then
                        if not mem.write(m.at, string.pack('<I8', data)) then return nil, 'write failed' end
                        if not mem.write(m.at + 12, string.pack('<i4', newMax)) then return nil, 'write failed' end
                        m.data, m.max = data, newMax
                        C.stats.grown = C.stats.grown + 1
                        i = m.num
                    end
                end
            else
                i = m.num -- room at the end
            end
        end
        if not i then
            -- never over another item's entry: the window counts more than ingredients (the crafted item's "Owned"
            -- too), and the game's own updates are changes to what it holds (a Healkit entry written over became
            -- "Owned (-3)", live 2026-12-03)
            missing[#missing + 1] = template
        else
            local head = i32(mem.read(m.buckets, 4) or '\255\255\255\255', 0)
            -- the element first, then its allocation bit (and the counts for one at the end), then its link
            if not mem.write(m.data + i * C.ELEM, k .. string.pack('<i4i4i4', counts[template], head, 0)) then return nil, 'write failed' end
            local w = i // 32
            m.words[w + 1] = (m.words[w + 1] | (1 << (i % 32))) & 0xffffffff
            if not mem.write(m.at + 16 + w * 4, string.pack('<I4', m.words[w + 1])) then return nil, 'write failed' end
            if i == m.num then
                if not mem.write(m.at + 40, string.pack('<i4', i + 1)) then return nil, 'write failed' end
                if not mem.write(m.at + 8, string.pack('<i4', i + 1)) then return nil, 'write failed' end
                m.num = i + 1
                C.stats.atEnd = C.stats.atEnd + 1
            end
            if not mem.write(m.buckets, string.pack('<i4', i)) then return nil, 'write failed' end
            m.elems[i] = { key = k, name = template, count = counts[template], next = head, bucket = 0 }
            table.insert(m.order, 1, i)
            written = written + 1
        end
    end
    return written, missing
end

-- Whether the set holds want ({ [8-byte key] = count }; an absent key counts as 0): true or false, nil when the layout
-- isn't as known. nonzero: how many of want's counts are not 0. For every frame: two reads, byte comparisons, no names
-- looked up.
function C.check(mem, at, want, nonzero)
    local h = mem.read(at, C.HEADER)
    if not h then return nil end
    local data, num, max = u64(h, 0), i32(h, 8), i32(h, 12)
    if num < 0 or num > 128 or num > max or u64(h, 32) ~= 0 then return nil end
    if num == 0 then return nonzero == 0 end
    if not plausible(data) then return nil end
    local raw = mem.read(data, num * C.ELEM)
    if not raw then return nil end
    local words = { u32(h, 16), u32(h, 20), u32(h, 24), u32(h, 28) }
    local seen = 0
    for i = 0, num - 1 do
        if (words[i // 32 + 1] >> (i % 32)) & 1 == 1 then
            local o = i * C.ELEM
            local w = want[raw:sub(o + 1, o + 8)]
            if w ~= nil then
                if i32(raw, o + 8) ~= w then return false end
                if w ~= 0 then seen = seen + 1 end
            end
        end
    end
    return seen == nonzero
end

-- The set as it is, in one line of text whatever state it is in, for the log when it is refused (what C.load saw): the
-- header's fields and allocation words, the free slots the bits show against the free list as linked (each link as
-- index[prev,next], a '!' after one the bits call allocated; the walk stops at an index outside the set or one seen
-- twice), the entries by name and count (what the game itself counts), and what this session's writes did (C.stats).
function C.describe(mem, name, at)
    local h = mem.read(at, C.HEADER)
    if not h or #h < C.HEADER then return 'the set is unreadable' end
    local num, data = i32(h, 8), u64(h, 0)
    local out = {
        string.format('num %d, max %d, bits %d of %d%s, %d free from %d, hash size %d%s', num, i32(h, 12), i32(h, 40), i32(h, 44),
            u64(h, 32) ~= 0 and ' (on the heap)' or '', i32(h, 52), i32(h, 48), i32(h, 72), u64(h, 64) == 0 and ' (inline)' or ''),
        string.format('allocation words %08x %08x %08x %08x', u32(h, 16), u32(h, 20), u32(h, 24), u32(h, 28)),
    }
    local raw = num > 0 and num <= 128 and plausible(data) and mem.read(data, num * C.ELEM) or nil
    if raw then
        local function allocated(i) return (u32(h, 16 + (i // 32) * 4) >> (i % 32)) & 1 == 1 end
        local free, entries = {}, {}
        for i = 0, num - 1 do
            if allocated(i) then
                local o = i * C.ELEM
                entries[#entries + 1] = string.format('%s=%d', name(u32(raw, o), u32(raw, o + 4)) or '?', i32(raw, o + 8))
            else
                free[#free + 1] = i
            end
        end
        local walk, seen, i = {}, {}, i32(h, 48)
        while i ~= -1 do
            if i < 0 or i >= num then walk[#walk + 1] = i .. ' (outside)'; break end
            if seen[i] then walk[#walk + 1] = i .. ' (again)'; break end
            seen[i] = true
            local o = i * C.ELEM
            walk[#walk + 1] = string.format('%d[%d,%d]%s', i, i32(raw, o), i32(raw, o + 4), allocated(i) and '!' or '')
            i = i32(raw, o + 4)
        end
        out[#out + 1] = 'free by the bits: ' .. (#free > 0 and table.concat(free, ' ') or 'none')
        out[#out + 1] = 'free list: ' .. (#walk > 0 and table.concat(walk, ' ') or 'empty')
        out[#out + 1] = 'entries: ' .. table.concat(entries, ' ')
    elseif num > 0 then
        out[#out + 1] = 'the elements are not readable'
    end
    local s = C.stats
    out[#out + 1] = string.format('this session the sorter relinked %d, took %d free slots, added %d at the end, grew %d',
        s.relinked, s.freeSlot, s.atEnd, s.grown)
    return table.concat(out, '; ')
end

-- The counts the set holds, { [template] = count }, or nil and why.
function C.read(mem, name, at)
    local m, why = C.load(mem, name, at)
    if not m then return nil, why end
    local out = {}
    for _, i in ipairs(m.order) do out[m.elems[i].name] = m.elems[i].count end
    return out
end

-- Looks a name up the way the game does: its bucket (hash & (HashSize - 1)) and that bucket's chain. With HashSize 1 the
-- hash doesn't matter; with another size, hashOf(key) must be the game's (tests only).
function C.lookup(mem, name, at, template, hashOf)
    local m = C.load(mem, name, at)
    if not m then return nil end
    if m.hashSize == 0 then return nil end
    local b = m.hashSize == 1 and 0 or (hashOf(template) & (m.hashSize - 1))
    local i = i32(mem.read(m.buckets + b * 4, 4), 0)
    local guard = 0
    while i >= 0 and guard <= m.num do
        local e = m.elems[i]
        if not e then return nil end
        if e.name == template then return e.count end
        i = e.next
        guard = guard + 1
    end
    return nil
end

return C
