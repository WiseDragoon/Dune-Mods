-- Research probe, step B (DevBridge): asks the game about the items found by probe_items_read.lua (S.items), through
-- bridge 3. What each call does with its output is known from the game's code (MODDING-NOTES, "Inventories and
-- items"):
--   - FglGetGameItemStaticDataComponent copies the item's component into the output, then the thunk copies the
--     output again to the pointer in its last 8 bytes, which the game's callers point at the output itself. So that
--     pointer is set to the output's own address (zero there made the game fault twice).
--   - FglGetItemStackAndDurabilityComponent only assigns into the output.
--   - Not called: FglGetItemInventoryComponent. Its 4 bytes are a refcounted pool handle (the thunk releases its own
--     temporary through a registry), so a copy into our block would hold a reference nothing releases.
-- Prints one block per item. S.limit: how many items (default all).
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
if not N.available() then return 'the native bridge (version ' .. N.VERSION .. ') is not loaded' end
local SCRIPT = '/Script/DuneSandbox.'
local function find(path) local o = StaticFindObject(path) if valid(o) then return o end end
local pawn = FindFirstOf('DunePlayerController').Pawn

local function accessor(lib, name)
    local fn = find(SCRIPT .. lib .. ':' .. name)
    return { lib = find(SCRIPT .. 'Default__' .. lib), fn = fn, params = fn and N.params(fn) }
end
local static = accessor('GameItemStaticDataComponent_BlueprintAcessLibrary', 'FglGetGameItemStaticDataComponent')
local stack = accessor('ItemStackAndDurabilityComponent_BlueprintAcessLibrary', 'FglGetItemStackAndDurabilityComponent')
for _, a in ipairs({ static, stack }) do
    if not (a.lib and a.fn and a.params) then return 'an accessor is missing or unreadable' end
end

-- The static data wrapper must still be { GameItemStaticData (504 bytes) @0, self pointer @504 } in 512 bytes.
local out = static.params.OutGameItemStaticDataComponent
local layoutOk = false
static.fn:ForEachProperty(function(p)
    local _, wrapper = N.kind(p)
    if wrapper and p:GetFName():ToString() == 'OutGameItemStaticDataComponent' and N.size(wrapper, 'struct') == 512 then
        wrapper:ForEachProperty(function(q)
            local _, data = N.kind(q)
            if data and q:GetOffset_Internal() == 0 and N.size(data, 'struct') == 504 then layoutOk = true end
        end)
    end
end)
if not (out and out.size == 512 and layoutOk) then return 'the static data wrapper changed: not calling' end
local selfPointer = { { at = out.offset + 504, to = out.offset } }

local function call(a, id, pointers)
    return N.call(a.lib, a.fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(id) }, pointers)
end
local function tags(raw, at)
    local arr = N.array(raw, at)
    if arr.count <= 0 or arr.count > 64 or arr.data < 0x10000 then return '' end
    local bytes = N.read(arr.data, arr.count * 8)
    if not bytes then return '?' end
    local list = {}
    for i = 0, arr.count - 1 do list[#list + 1] = tostring(N.name(bytes, i * 8)) end
    return table.concat(list, ', ')
end

local inventories = {}
for i, e in ipairs(S.storages or {}) do
    local inv = find(e.inv)
    if inv then inventories[inv:GetAddress()] = e.name end
end

for n, item in ipairs(S.items or {}) do
    if n > (S.limit or 99) then break end
    print(string.format('=== item %016x (storage %d, entry %d)', item.id, item.storage, item.slot))
    local raw, why = call(static, item.id, selfPointer)
    if not raw then print('  static data: ' .. tostring(why)) return 'stopped' end
    local d = out.offset
    local owner = N.u64(raw, d + 272)
    print(string.format('  static data: return %d, template %s (%s), database %s, max %d, size %.2f, owner %s',
        N.u8(raw, static.params.ReturnValue.offset), tostring(N.name(raw, d + 96)), N.hex(raw:sub(d + 97, d + 104)),
        N.hex(raw:sub(d + 113, d + 120)), N.i32(raw, d + 172), N.f32(raw, d + 288),
        inventories[owner] and ('"' .. inventories[owner] .. '"') or string.format('0x%x', owner)))
    print('    tags: ' .. tags(raw, d + 128))
    print(string.format('    tail @488: slotless %d, int %d, floats %.2f %.2f; self pointer %s', N.u8(raw, d + 488),
        N.i32(raw, d + 492), N.f32(raw, d + 496), N.f32(raw, d + 500),
        N.u64(raw, d + 504) ~= 0 and 'set' or 'zero'))
    raw, why = call(stack, item.id)
    if not raw then print('  stack: ' .. tostring(why)) return 'stopped' end
    local s = stack.params.OutItemStackAndDurabilityComponent.offset
    local function stats(at)
        return string.format('max stack %d, durability %.1f/%.1f/%.1f', N.i32(raw, s + at), N.f32(raw, s + at + 4),
            N.f32(raw, s + at + 8), N.f32(raw, s + at + 12))
    end
    print(string.format('  stack: return %d; base %s; current %s; shown %s; modifiers %d', N.u8(raw, stack.params.ReturnValue.offset),
        stats(0x20), stats(0x30), stats(0x40), N.i32(raw, s + 0x10)))
end
return 'done'
