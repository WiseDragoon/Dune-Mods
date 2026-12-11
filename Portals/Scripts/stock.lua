-- The fuel's hands: counts the Spice Residue in a console's storage and takes it out (game thread, UE4SS Lua). The reading and the delete are the
-- Storage Sorter's own, proven live (StorageSorter/Scripts/game.lua, MODDING-NOTES "Inventories and items" and "The vehicle service"); this is the
-- part of it that Portals needs. It needs the native helper that WiseCore carries (NativeRead / NativeWrite / NativeCall as globals, registered into
-- Portals' Lua state: WiseCore/native/bridge.hpp; Scripts/native.lua is the Lua side, a copy of shared/native.lua). Without a WiseCore that has it
-- every read says "unavailable" and the portals stay red.
--   - an inventory's items: a TArray<int64> of item ids by slot (0 = empty) at m_VolumeTracker - 144, read from memory;
--   - its checksum (+0x32c) changes with every change of its content, so the items are read again only when it changed;
--   - an item's data (template, database id, stack count): FglGetGameItemStaticDataComponent, whose output points to itself at +504 (set before
--     the call; zero there made the game fault), count at +492, template at +96, database id at +112;
--   - a delete: the game's own InventoryActionDeleteItem sent through PlayerActionSystemHandler:ServerPerformAction, with the owner actor's Role
--     byte set to 1 around the call (the server's access check takes a simulated proxy for a player who may use the inventory).
--
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes UE4SS; pcall cannot catch it).
local S = {}
local DIR = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local SCRIPT = '/Script/DuneSandbox.'
local CHECKSUM_AT = 0x32c
local TEMPLATE_AT, DATABASE_AT = 96, 112
local COUNT_AT, SELF_AT = 492, 504
local REPAIR = 15 -- EInventoryItemAddReason used for the delete (the one the Storage Sorter's service proved)

local N          -- Scripts/native.lua
local L = {}     -- ItemInventory offsets by reflection: items, entity
local A          -- the static data accessor { lib, fn, out, ret }
local ready, why
local itemCache = {}  -- item id -> { template, db } (fixed for an id, which lasts one world)
local invCache = {}   -- inventory path -> { checksum, items }
local deleteOffsets, roleAt

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function find(path)
    if path == nil then return nil end
    local o = StaticFindObject(path)
    if valid(o) then return o end
end
local function pathOf(o) return o:GetFullName():match('^%S+ (.+)$') end

-- The static data wrapper must still be { GameItemStaticData (504 bytes) @0, self pointer @504 }.
local function staticLayoutOk(fn)
    local ok = false
    fn:ForEachProperty(function(p)
        local _, wrapper = N.kind(p)
        if wrapper and p:GetFName():ToString() == 'OutGameItemStaticDataComponent' then
            wrapper:ForEachProperty(function(q)
                local _, data = N.kind(q)
                if data and q:GetOffset_Internal() == 0 and N.size(data, 'struct') == 504 then ok = true end
            end)
        end
    end)
    return ok
end

-- Sets the module up once: true, or false and a sentence saying what is missing (the sentence is for the log and the console's title).
function S.init()
    if ready ~= nil then return ready, why end
    ready = false
    local loaded, native = true, S.native -- S.native: a stand-in for the bridge's Lua side (tests)
    if not native then loaded, native = pcall(dofile, DIR .. '/native.lua') end
    if not loaded then why = 'native.lua did not load' return ready, why end
    N = native
    if not N.available() then why = "WiseCore's native helper (version " .. tostring(N.VERSION) .. ') is not loaded (update WiseCore)' return ready, why end
    local cls = find(SCRIPT .. 'ItemInventory')
    if not cls then why = 'no ItemInventory class' return ready, why end
    cls:ForEachProperty(function(p)
        local name = p:GetFName():ToString()
        if name == 'm_VolumeTracker' then L.items = p:GetOffset_Internal() - 144 end
        if name == 'EntityId' then L.entity = p:GetOffset_Internal() end
    end)
    if not (L.items and L.entity) then why = 'the ItemInventory layout has changed' return ready, why end
    local lib = find(SCRIPT .. 'Default__GameItemStaticDataComponent_BlueprintAcessLibrary')
    local fn = find(SCRIPT .. 'GameItemStaticDataComponent_BlueprintAcessLibrary:FglGetGameItemStaticDataComponent')
    local params = fn and N.params(fn)
    local out, ret = params and params.OutGameItemStaticDataComponent, params and params.ReturnValue
    if not (lib and fn and out and ret and out.size == 512 and staticLayoutOk(fn)) then why = 'the item accessor has changed' return ready, why end
    A = { lib = lib, fn = fn, out = out.offset, ret = ret.offset }
    ready, why = true, nil
    return ready, why
end

-- A new world: item ids are handed out again at every load.
function S.forget() itemCache, invCache = {}, {} end

-- Forgets that the setup was tried (tests).
function S.reset() ready, why, A, N, L = nil, nil, nil, nil, {} S.forget() deleteOffsets, roleAt = nil, nil end

local function checksumOf(inv)
    local b = N.read(inv:GetAddress() + CHECKSUM_AT, 4)
    return b and (string.unpack('<I4', b)) or nil
end

local function slotIds(inv)
    local head = N.read(inv:GetAddress() + L.items, 16)
    if not head then return nil end
    local a = N.array(head, 0)
    if a.count == 0 then return {} end
    if a.count < 0 or a.count > 4096 or a.data < 0x10000 then return nil end
    local bytes = N.read(a.data, a.count * 8)
    if not bytes then return nil end
    local ids = {}
    for i = 0, a.count - 1 do ids[i] = N.u64(bytes, i * 8) end
    return ids
end

-- An item's { template, db (8 raw bytes), count }, or nil. `world` is any object of the game's world (the console).
local function item(world, id)
    local raw = N.call(A.lib, A.fn, { WorldContextObject = N.ptr(world), InEntityId = N.pack(id) }, { { at = A.out + SELF_AT, to = A.out } })
    if not raw or N.u8(raw, A.ret) ~= 0 then return nil end
    local c = itemCache[id]
    if not c then
        local template = N.name(raw, A.out + TEMPLATE_AT)
        if not template then return nil end
        c = { template = template, db = raw:sub(A.out + DATABASE_AT + 1, A.out + DATABASE_AT + 8) }
        itemCache[id] = c
    end
    return { template = c.template, db = c.db, count = N.i32(raw, A.out + COUNT_AT) }
end

-- Every stack of an inventory: { { slot, id, template, count, db } } by slot, or nil when it cannot be read (then nothing is known).
local function items(world, inv)
    local sum = checksumOf(inv)
    if not sum then return nil end
    local key = pathOf(inv)
    local c = invCache[key]
    if c and c.checksum == sum then return c.items end
    local ids = slotIds(inv)
    if not ids then return nil end
    local list = {}
    for slot, id in pairs(ids) do
        if id ~= 0 then
            local it = item(world, id)
            if not it then return nil end
            list[#list + 1] = { slot = slot, id = id, template = it.template, count = it.count, db = it.db }
        end
    end
    table.sort(list, function(a, b) return a.slot < b.slot end)
    invCache[key] = { checksum = sum, items = list }
    return list
end

-- The inventory of a console (a Small Storage Container's class), or nil.
function S.inventory(actor)
    if not valid(actor) then return nil end
    local comp = call(function() return actor.m_ContainerInventoryComponent end)
    local inv = valid(comp) and call(function() return comp.m_Inventory end)
    if valid(inv) then return inv end
end

-- How many of `template` the inventory holds: a number, or nil and a sentence (not readable now).
function S.count(actor, template)
    local ok, reason = S.init()
    if not ok then return nil, reason end
    local inv = S.inventory(actor)
    if not inv then return nil, 'the storage cannot be found' end
    local list = call(function() return items(actor, inv) end)
    if not list then return nil, 'the storage cannot be read' end
    local total = 0
    for _, it in ipairs(list) do
        if it.template == template and it.count > 0 then total = total + it.count end
    end
    return total
end

-- What a delete needs: the player controller and the game's action handler, or nil and a sentence.
function S.context()
    local ok, reason = S.init()
    if not ok then return nil, reason end
    local pc = FindFirstOf('PlayerController')
    local handler = FindFirstOf('PlayerActionSystemHandler')
    if not (valid(pc) and valid(handler)) then return nil, 'no player or action handler' end
    return { pc = pc, handler = handler }
end

-- Deletes `qty` of `template` from the console's storage with the game's own delete, one stack at a time (the first stacks first), and says
-- how many went: `removed, why`. Verified live (Storage Sorter, 2026-12-08, one Fuel Cell out of a Medium Storage Container).
local function deleteStack(ctx, inv, it, qty)
    local cls = find(SCRIPT .. 'InventoryActionDeleteItem')
    local sum = checksumOf(inv)
    if not (cls and sum and qty > 0 and qty <= it.count) then return false end
    if not deleteOffsets then
        deleteOffsets = {}
        cls:ForEachProperty(function(p) deleteOffsets[p:GetFName():ToString()] = p:GetOffset_Internal() end)
    end
    if not roleAt then
        local actorClass = find('/Script/Engine.Actor')
        if valid(actorClass) then actorClass:ForEachProperty(function(p) if p:GetFName():ToString() == 'Role' then roleAt = p:GetOffset_Internal() end end) end
    end
    local owner = call(function() return inv.m_OwningComponent:GetOwner() end)
    if not (roleAt and valid(owner) and deleteOffsets.m_ItemDatabaseId) then return false end
    local act = StaticConstructObject(cls, ctx.handler)
    if not valid(act) then return false end
    act.m_Instigator = ctx.pc
    act.m_Inventory = inv
    act.m_ItemIndex = it.slot
    act.m_Quantity = qty
    act.m_ItemAddReason = REPAIR
    act.m_InventoryChecksum = sum
    if not N.write(act:GetAddress() + deleteOffsets.m_ItemDatabaseId, it.db) then return false end
    local at = owner:GetAddress() + roleAt
    local original = N.read(at, 1)
    if not original then return false end
    N.write(at, string.char(1))
    local sent = pcall(function() ctx.handler:ServerPerformAction({ m_ActionMessage = act }) end)
    N.write(at, original)
    return sent and checksumOf(inv) ~= sum
end

function S.take(ctx, actor, template, qty)
    local ok, reason = S.init()
    if not ok then return 0, reason end
    local inv = S.inventory(actor)
    if not inv then return 0, 'the storage cannot be found' end
    local removed, left = 0, qty
    while left > 0 do
        local list = call(function() return items(actor, inv) end)
        if not list then return removed, 'the storage cannot be read' end
        local stack
        for _, it in ipairs(list) do
            if it.template == template and it.count > 0 then stack = it break end
        end
        if not stack then return removed, 'the storage holds less than ' .. qty end
        local n = math.min(stack.count, left)
        if not deleteStack(ctx, inv, stack, n) then return removed, 'the game refused the delete' end
        removed, left = removed + n, left - n
    end
    return removed
end

return S
