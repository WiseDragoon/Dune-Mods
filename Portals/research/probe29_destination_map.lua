-- Portals research probe 29 (DevBridge, READ-ONLY, through WiseCore's NativeRead; nothing is called or written): what the TravelDestinationSubsystem of the
-- current world holds in m_RegisteredTravelDestinations (a TMap), m_OtherServers and m_TravelDestinationComponents. The map's own memory is decoded raw, because
-- walking a MapProperty from Lua is not safe. Question: does this world know the arrival names of the OTHER maps (e.g. Hagga knowing Overland_to_PolarCap_N1)?
--   tools/bridge.sh Portals/research/probe29_destination_map.lua
-- Layout assumptions (UE 5.x, checked below by decoding every key as an FName): FProperty is 0x78 bytes, FMapProperty.KeyProp 0x78, ValueProp 0x80, then the map layout;
-- TMap = TSparseArray (data ptr 0x00, num 0x08, max 0x0C, allocation bits inline from 0x10 or via the pointer at 0x20, NumBits 0x28) + hash.
local ROOT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/Portals'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function hexs(bytes, from, to) local t = {} for i = from + 1, math.min(to, #bytes) do t[#t + 1] = string.format('%02x', bytes:byte(i)) end return table.concat(t) end
local function plausible(s) return type(s) == 'string' and #s >= 4 and #s < 80 and s:match('^[%a_][%w_%-]*$') ~= nil end

if not N.available() then return 'native helper missing' end
local world = try(function() return FindFirstOf('PlayerController'):GetWorld():GetFullName() end)
print('world: ' .. tostring(world))
local sub = FindFirstOf('TravelDestinationSubsystem')
if not valid(sub) then return 'no TravelDestinationSubsystem' end
local base = sub:GetAddress()
print(string.format('subsystem %s at 0x%X', sub:GetFName():ToString(), base))

local props = {}
sub:GetClass():ForEachProperty(function(p) props[#props + 1] = p end)
print(#props .. ' properties in the class')
local byName = {}
for _, p in ipairs(props) do
    local name = p:GetFName():ToString()
    local kind = p:GetClass():GetFName():ToString()
    local size = N.layout(p)
    print(string.format('  %-34s %-20s offset 0x%X size %s', name, kind, p:GetOffset_Internal(), tostring(size)))
    byName[name] = { prop = p, kind = kind, offset = p:GetOffset_Internal(), size = size }
end

-- the FProperty behind a pointer: its name, its class name, its element size
local function fprop(address)
    local raw = N.read(address, 0x50)
    if not raw then return nil end
    local classPtr = N.u64(raw, 0x08)
    local className = 'class?'
    local craw = N.read(classPtr, 8)
    if craw then className = NativeName(N.u32(craw, 0), N.u32(craw, 4)) or className end
    return { name = N.name(raw, 0x28), class = className, size = N.i32(raw, 0x3C) * N.i32(raw, 0x38), offset = N.i32(raw, 0x4C) }
end

-- ===== m_OtherServers and m_TravelDestinationComponents: a TArray each
for _, which in ipairs({ 'm_OtherServers', 'm_TravelDestinationComponents' }) do
    local e = byName[which]
    if e then
        local raw = N.read(base + e.offset, 16)
        local arr = raw and N.array(raw, 0)
        print(string.format('\n== %s: %s', which, arr and string.format('%d elements (max %d)', arr.count, arr.max) or 'unreadable'))
        local ip = N.read(e.prop:GetAddress() + 0x78, 8)
        local inner = ip and fprop(N.u64(ip, 0))
        if inner then print(string.format('   element property %s (%s), %d bytes each', inner.name, inner.class, inner.size)) end
        if arr and inner and which == 'm_OtherServers' and arr.count > 0 and arr.count < 64 and inner.size >= 8 and inner.size < 4096 then
            for i = 0, math.min(arr.count, 8) - 1 do
                local el = N.read(arr.data + i * inner.size, inner.size)
                if el then
                    print(string.format('   [%d] %s', i, hexs(el, 0, math.min(#el, 96))))
                    for off = 0, #el - 8, 4 do
                        local nm = NativeName(N.u32(el, off), N.u32(el, off + 4))
                        if plausible(nm) then print(string.format('       +0x%02X name? %s', off, nm)) end
                    end
                end
            end
        end
    end
end

-- ===== m_RegisteredTravelDestinations: a TMap
local m = byName['m_RegisteredTravelDestinations']
if not m then return 'no m_RegisteredTravelDestinations' end
local mapRaw = N.read(base + m.offset, 80)
print(string.format('\n== m_RegisteredTravelDestinations (%s, %s bytes): raw %s', m.kind, tostring(m.size), mapRaw and hexs(mapRaw, 0, 80) or 'unreadable'))
if not mapRaw then return 'map unreadable' end
local data, num, max = N.u64(mapRaw, 0), N.i32(mapRaw, 8), N.i32(mapRaw, 12)
local numBits, maxBits = N.i32(mapRaw, 0x28), N.i32(mapRaw, 0x2C)
print(string.format('   sparse array: data 0x%X, %d slots (max %d), %d bits (max %d)', data, num, max, numBits, maxBits))
local pa = m.prop:GetAddress()
local praw = N.read(pa + 0x78, 0x40)
if not praw then return 'map property unreadable' end
print('   property tail after 0x78: ' .. hexs(praw, 0, 0x40))
local keyProp, valProp = fprop(N.u64(praw, 0)), fprop(N.u64(praw, 8))
print(string.format('   key property %s', keyProp and string.format('%s (%s), %d bytes', keyProp.name, keyProp.class, keyProp.size) or 'unreadable'))
print(string.format('   value property %s', valProp and string.format('%s (%s), %d bytes', valProp.name, valProp.class, valProp.size) or 'unreadable'))
local ints = {}
for off = 0x10, 0x3C, 4 do ints[#ints + 1] = string.format('+0x%02X=%d', 0x78 + off, N.i32(praw, off)) end
print('   layout ints: ' .. table.concat(ints, ' '))
if num < 0 or num > 4096 then return 'implausible element count' end

-- allocation bits: inline (4 x 32 bits) when the array is small, else behind the pointer at 0x20
local bits = {}
local bitsRaw = maxBits <= 128 and mapRaw:sub(0x10 + 1, 0x10 + 16) or (N.read(N.u64(mapRaw, 0x20), math.ceil(math.max(num, 1) / 32) * 4))
local function allocated(i) if not bitsRaw or #bitsRaw < (i >> 5) * 4 + 4 then return true end return (N.u32(bitsRaw, (i >> 5) * 4) >> (i & 31)) & 1 == 1 end

-- the first run (probe29_destination_map.out) showed: key = ObjectProperty (8 bytes, a component), value = NameProperty (8 bytes at +8), element stride 24 (pair 16 + hash 8)
local stride = N.i32(praw, 0x9C - 0x78)
if stride ~= 24 then return 'unexpected element stride ' .. tostring(stride) end
local owners = {}
for _, c in ipairs(FindAllOf('TravelDestinationComponent') or {}) do
    if valid(c) then owners[c:GetAddress()] = c:GetOwner():GetFName():ToString() end
end
local rows, byName, unmatched = {}, {}, 0
for i = 0, num - 1 do
    if allocated(i) then
        local el = N.read(data + i * stride, 16)
        if el then
            local key, name = N.u64(el, 0), N.name(el, 8)
            local owner = owners[key]
            if not owner then unmatched = unmatched + 1 end
            rows[#rows + 1] = string.format('   [%2d] %-30s component 0x%X %s', i, tostring(name), key, owner and ('(' .. owner .. ')') or '(not among FindAllOf: another kind of object, or gone)')
            byName[tostring(name)] = (byName[tostring(name)] or 0) + 1
        end
    end
end
table.sort(rows)
print(string.format('\n   decoded: %d entries, %d keys not matched to a live component', #rows, unmatched))
for _, l in ipairs(rows) do print(l) end
local distinct = {}
for n, c in pairs(byName) do distinct[#distinct + 1] = string.format('%s x%d', n, c) end
table.sort(distinct)
print('\n   distinct registered names: ' .. table.concat(distinct, ', '))
return string.format('%d registered entries, %d distinct names', #rows, #distinct)
