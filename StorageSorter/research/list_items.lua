-- Research (DevBridge): each of the first S.listCount (default 3) storages in S.storages, slot by slot: item id,
-- template and count. The slot array is read from memory (@448); each item's data comes from
-- FglGetGameItemStaticDataComponent with its self pointer set (see probe_items_call.lua). Count: the unreflected
-- int at GameItemStaticData +492 (matched the user's four stacks exactly). Leaves S.slots[storage][slot] = item
-- ({ id, template, count, db = database id bytes }).
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
if not N.available() then return 'the native bridge (version ' .. N.VERSION .. ') is not loaded' end
local SCRIPT = '/Script/DuneSandbox.'
local function find(path) local o = StaticFindObject(path) if valid(o) then return o end end
local pawn = FindFirstOf('DunePlayerController').Pawn
local lib = find(SCRIPT .. 'Default__GameItemStaticDataComponent_BlueprintAcessLibrary')
local fn = find(SCRIPT .. 'GameItemStaticDataComponent_BlueprintAcessLibrary:FglGetGameItemStaticDataComponent')
local out = N.params(fn).OutGameItemStaticDataComponent
if not (out and out.size == 512) then return 'the static data wrapper changed: not calling' end
local selfPointer = { { at = out.offset + 504, to = out.offset } }

S.slots = {}
for i = 1, math.min(S.listCount or 3, #(S.storages or {})) do
    local e = S.storages[i]
    local inv = find(e.inv)
    local line = {}
    S.slots[i] = {}
    local head = inv and N.read(inv:GetAddress() + 448, 16)
    local a = head and N.array(head, 0)
    if a and a.count > 0 and a.count <= 1000 and a.data > 0x10000 then
        local bytes = N.read(a.data, a.count * 8)
        for slot = 0, a.count - 1 do
            local id = N.u64(bytes, slot * 8)
            if id ~= 0 then
                local raw = N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(id) }, selfPointer)
                local item = { id = id }
                if raw then
                    item.template = N.name(raw, out.offset + 96)
                    item.count = N.i32(raw, out.offset + 492)
                    item.db = raw:sub(out.offset + 113, out.offset + 120) -- DatabaseId (PersistenceItemId, 8 bytes) @112
                end
                S.slots[i][slot] = item
                line[#line + 1] = string.format('[%d] %s x%s (%x)', slot, tostring(item.template), tostring(item.count), id)
            end
        end
    end
    print(string.format('"%s": %s', e.name, #line > 0 and table.concat(line, '  ') or 'empty'))
end
return 'listed'
