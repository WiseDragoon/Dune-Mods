-- Research (DevBridge), 2026-12-03: the crafting window's count table, read and written. The window's "(have)" counts,
-- and with them its Craft, Craft Amount and Max buttons, come from a TMap<EItemTemplateID (an FName), int32> inside the
-- player's AvailableCraftingResourcesPlayerCacheSubsystem at +128 (found by searching the memory reachable from the
-- window for the item names of the server-side listen table). A TSet: elements of 20 bytes (key 8, value 4, HashNextId 4,
-- HashIndex 4); its header: data, num, max (+0); allocation bits inline (+16..31), secondary pointer (+32), NumBits (+40),
-- MaxBits (+44); FirstFreeIndex (+48), NumFreeIndices (+52); hash inline (+56), hash pointer (+64), HashSize (+72).
-- The key hash is not FName's usual one (no common hash matched 31 samples), so new keys are inserted with the set
-- relinked into ONE bucket: a valid TSet (every lookup walks the chain of all elements); the game rehashes it with its own
-- hash the next time it adds an element (TSet::ConditionalRehash), ours included.
--   S.cc = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/research/craft_cache.lua')
--   S.cc.read() -> { [template] = count }, S.cc.set(template, count) -> true or false, why
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local C = {}
local MAP_AT, ELEM = 128, 20

local function map()
    local sub = FindFirstOf('AvailableCraftingResourcesPlayerCacheSubsystem')
    if not (sub and sub:IsValid()) then return nil, 'no cache subsystem' end
    local at = sub:GetAddress() + MAP_AT
    local h = N.read(at, 80)
    if not h then return nil, 'unreadable' end
    return {
        at = at, data = N.u64(h, 0), num = N.i32(h, 8), max = N.i32(h, 12),
        bits = N.u32(h, 16), bitsHi = { N.u32(h, 20), N.u32(h, 24), N.u32(h, 28) }, bitsPtr = N.u64(h, 32),
        numBits = N.i32(h, 40), maxBits = N.i32(h, 44), firstFree = N.i32(h, 48), numFree = N.i32(h, 52),
        hashPtr = N.u64(h, 64), hashSize = N.i32(h, 72),
    }
end
C.map = map

-- An FName's 8 bytes for a name: its comparison index and number ("X_12" is "X" with number 13, as FName splits it:
-- digits after the last underscore, no leading zero), checked by decoding them back.
function C.key(name)
    local base, digits = name:match('^(.-)_(%d+)$')
    local number = 0
    if base and base ~= '' and (digits == '0' or not digits:find('^0')) then
        number = tonumber(digits) + 1
    else
        base = name
    end
    local ci = FName(base):GetComparisonIndex()
    if not ci or ci == 0 then return nil end
    if NativeName(ci, number) ~= name then return nil end
    return string.pack('<I4I4', ci, number)
end

function C.read()
    local m, why = map()
    if not m then return nil, why end
    local raw = N.read(m.data, m.num * ELEM)
    local out = {}
    for i = 0, m.num - 1 do
        local ci, n = N.u32(raw, i * ELEM), N.u32(raw, i * ELEM + 4)
        out[NativeName(ci, n)] = { index = i, count = N.i32(raw, i * ELEM + 8) }
    end
    return out, m
end

-- Relinks every element into bucket 0 and sets HashSize to 1. Only for a compact set (no free slots).
local function oneBucket(m)
    if m.hashSize == 1 then return true end
    if m.hashPtr < 0x10000 then return false, 'no hash allocation' end
    for i = 0, m.num - 1 do
        local nextId = (i + 1 < m.num) and (i + 1) or -1
        if not N.write(m.data + i * ELEM + 12, string.pack('<i4i4', nextId, 0)) then return false, 'write failed' end
    end
    if not N.write(m.hashPtr, string.pack('<i4', m.num > 0 and 0 or -1)) then return false, 'write failed' end
    if not N.write(m.at + 72, string.pack('<i4', 1)) then return false, 'write failed' end
    return true
end

-- Sets the count of template (an existing entry, or a new one when there is room). True, or false and why.
function C.set(template, count)
    local entries, m = C.read()
    if not entries then return false, m end
    local e = entries[template]
    if e then return N.write(m.data + e.index * ELEM + 8, string.pack('<i4', count)) end
    -- a new entry: only into a compact set with room, its allocation bits inline
    if m.numFree ~= 0 or m.firstFree ~= -1 then return false, 'the set has free slots' end
    if m.num >= m.max then return false, 'no room in the set (' .. m.num .. ' of ' .. m.max .. ')' end
    if m.bitsPtr ~= 0 or m.maxBits > 128 or m.numBits ~= m.num or m.num >= 128 then return false, 'allocation bits not inline' end
    local key = C.key(template)
    if not key then return false, 'no FName for ' .. template end
    local ok, why = oneBucket(m)
    if not ok then return false, why end
    local head = N.i32(N.read(m.hashPtr, 4), 0)
    local k = m.num
    -- the element first, then its allocation bit and the counts, then link it into the bucket
    if not N.write(m.data + k * ELEM, key .. string.pack('<i4i4i4', count, head, 0)) then return false, 'write failed' end
    local word = math.floor(k / 32)
    local wordAt = m.at + 16 + word * 4
    local bits = N.u32(N.read(wordAt, 4), 0) | (1 << (k % 32))
    if not N.write(wordAt, string.pack('<I4', bits & 0xffffffff)) then return false, 'write failed' end
    if not N.write(m.at + 40, string.pack('<i4', k + 1)) then return false, 'write failed' end
    if not N.write(m.at + 8, string.pack('<i4', k + 1)) then return false, 'write failed' end
    if not N.write(m.hashPtr, string.pack('<i4', k)) then return false, 'write failed' end
    return true
end

return C
