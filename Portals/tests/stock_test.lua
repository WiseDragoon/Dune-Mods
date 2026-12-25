-- Offline test for Portals/Scripts/stock.lua: lua5.4 Portals/tests/stock_test.lua (from the repository root). The Storage Sorter's bridge is replaced by a
-- fake memory (an inventory's slot list, its checksum, the items' data) and a fake game delete, so the reading, the cache by checksum and the
-- stack-by-stack delete are checked here; the real thing was proven live by the Storage Sorter (see the head of stock.lua).
local passed, failed = 0, 0
local function check(cond, what) if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end end

NativeSharedFolder = function() return 'shared' end -- WiseCore's shared Lua files are the repository's shared/ folder here
local S = dofile('Portals/Scripts/stock.lua')

-- ---- the fake game ------------------------------------------------------------------------------------------------------------------
local nextAddress = 0x100000
local function newAddress() nextAddress = nextAddress + 0x10000 return nextAddress end
local function object(t)
    t.IsValid = t.IsValid or function(self) return not self.gone end
    t.address = t.address or newAddress()
    t.GetAddress = function(self) return self.address end
    t.GetFullName = t.GetFullName or function(self) return 'Thing /Game/' .. (self.name or tostring(self.address)) end
    return t
end
local function props(list)
    return function(self, fn) for _, p in ipairs(list) do fn({ GetFName = function() return { ToString = function() return p[1] end } end, GetOffset_Internal = function() return p[2] end, __name = p[1] }) end end
end

local ITEMS_AT, ENTITY_AT, VOLUME_AT = 0x200, 0x38, 0x200 + 144
local CHECKSUM_AT = 0x32c
local mem = {}                       -- address -> byte (0..255)
local function put(address, bytes) for i = 1, #bytes do mem[address + i - 1] = bytes:byte(i) end end
local function get(address, n)
    local t = {}
    for i = 0, n - 1 do t[#t + 1] = string.char(mem[address + i] or 0) end
    return table.concat(t)
end

local itemData = {}                  -- item id -> { template, count, db }
local templates, templateIndex = {}, {}
local function templateId(name)
    if not templateIndex[name] then templates[#templates + 1] = name templateIndex[name] = #templates end
    return templateIndex[name]
end

-- an inventory with stacks { { id, template, count } } by slot (nil = empty slot)
local function inventory(stacks, n)
    local inv = object({ name = 'Inv' })
    inv.stacks, inv.slots = stacks, n
    function inv.sync(self)
        local data = newAddress()
        local bytes = {}
        for slot = 0, self.slots - 1 do bytes[#bytes + 1] = string.pack('<i8', self.stacks[slot] and self.stacks[slot].id or 0) end
        put(data, table.concat(bytes))
        put(self.address + ITEMS_AT, string.pack('<I8i4i4', data, self.slots, self.slots))
        self.sum = (self.sum or 0) + 1
        put(self.address + CHECKSUM_AT, string.pack('<I4', self.sum))
    end
    inv:sync()
    for slot, s in pairs(stacks) do itemData[s.id] = { template = s.template, count = s.count, db = string.pack('<i8', s.id * 7) } end
    return inv
end

-- a console: an actor whose m_ContainerInventoryComponent.m_Inventory is the inventory, owned by the actor
local ROLE_AT = 0x1d8
local function console(inv)
    local actor = object({ name = 'Console' })
    actor.m_ContainerInventoryComponent = object({ m_Inventory = inv })
    inv.m_OwningComponent = object({ GetOwner = function() return actor end })
    put(actor.address + ROLE_AT, string.char(3))
    return actor
end

-- the game's delete: what the handler does with the action
local deletes, refuse = {}, false
local roleSeen
local actionClass = object({ ForEachProperty = props({ { 'm_ItemDatabaseId', 0x60 }, { 'm_ItemIndex', 0x30 } }) })
local handler = object({})
function handler:ServerPerformAction(msg)
    local act = msg.m_ActionMessage
    local inv = act.m_Inventory
    roleSeen = get(inv.m_OwningComponent:GetOwner().address + ROLE_AT, 1):byte()
    if refuse then return end
    if act.m_InventoryChecksum ~= inv.sum then return end -- a stale checksum is refused
    local s = inv.stacks[act.m_ItemIndex]
    if get(act.address + 0x60, 8) ~= itemData[s.id].db then return end -- and so is the database id of another item
    deletes[#deletes + 1] = { slot = act.m_ItemIndex, qty = act.m_Quantity, db = get(act.address + 0x60, 8), reason = act.m_ItemAddReason }
    s.count = s.count - act.m_Quantity
    itemData[s.id].count = s.count
    if s.count <= 0 then inv.stacks[act.m_ItemIndex] = nil end
    inv:sync()
end
local pc = object({})

local inventoryClass = object({ ForEachProperty = props({ { 'm_VolumeTracker', VOLUME_AT }, { 'EntityId', ENTITY_AT } }) })
local actorClass = object({ ForEachProperty = props({ { 'Role', ROLE_AT } }) })
local lib, fn = object({}), object({ ForEachProperty = props({}) })
local objects = {
    ['/Script/DuneSandbox.ItemInventory'] = inventoryClass,
    ['/Script/DuneSandbox.Default__GameItemStaticDataComponent_BlueprintAcessLibrary'] = lib,
    ['/Script/DuneSandbox.GameItemStaticDataComponent_BlueprintAcessLibrary:FglGetGameItemStaticDataComponent'] = fn,
    ['/Script/DuneSandbox.InventoryActionDeleteItem'] = actionClass,
    ['/Script/Engine.Actor'] = actorClass,
}
function StaticFindObject(path) return objects[path] or object({ gone = true }) end
function StaticConstructObject(cls) return object({}) end
function FindFirstOf(name)
    if name == 'PlayerController' then return pc end
    if name == 'PlayerActionSystemHandler' then return handler end
    return object({ gone = true })
end

-- the bridge's Lua side: the real byte helpers, the reads and calls replaced
local N = dofile('shared/native.lua')
local OUT, RET = 16, 0
local reads = 0
N.available = function() return true end
N.read = function(address, n) reads = reads + 1 return get(address, n) end
N.write = function(address, bytes) put(address, bytes) return true end
N.size = function(o, kind) return 504 end
N.kind = function(p) return 'StructProperty', object({ ForEachProperty = props({ { 'GameItemStaticData', 0 } }) }) end
N.params = function() return { OutGameItemStaticDataComponent = { offset = OUT, size = 512 }, ReturnValue = { offset = RET, size = 1 } } end
N.name = function(bytes, offset) return templates[N.u32(bytes, offset)] end
local calls = 0
N.call = function(l, f, inputs)
    calls = calls + 1
    local id = string.unpack('<i8', inputs.InEntityId)
    local d = itemData[id]
    if not d then return string.rep('\1', 700) end -- not found: return code 1
    local raw = string.rep('\0', OUT + 96) .. string.pack('<I4', templateId(d.template)) .. string.rep('\0', 12) .. d.db
    raw = raw .. string.rep('\0', OUT + 492 - #raw) .. string.pack('<i4', d.count)
    return raw .. string.rep('\0', 700 - #raw), {}
end
-- the wrapper's layout check reads the output property: give the fake function the property it looks for
fn.ForEachProperty = function(self, cb)
    cb({ GetFName = function() return { ToString = function() return 'OutGameItemStaticDataComponent' end } end, GetOffset_Internal = function() return OUT end })
end
N.kind = function(p)
    return 'StructProperty', object({ ForEachProperty = function(self, cb2) cb2({ GetOffset_Internal = function() return 0 end }) end })
end

-- ---- 1. no helper ------------------------------------------------------------------------------------------------------------------
local inv = inventory({ [0] = { id = 11, template = 'SpiceResidue', count = 12 }, [1] = { id = 12, template = 'Stone', count = 50 }, [3] = { id = 13, template = 'SpiceResidue', count = 30 } }, 5)
local c = console(inv)
S.native = nil
S.reset()
local count, why = S.count(c, 'SpiceResidue')
check(count == nil and why and why:find('native helper', 1, true) and why:find('version 4', 1, true), 'without the helper (or with another version of it) the fuel is unreadable and the sentence names it')

-- ---- 2. reading ------------------------------------------------------------------------------------------------------------------------
S.native = N
S.reset()
count, why = S.count(c, 'SpiceResidue')
check(count == 42 and why == nil, 'two stacks of Spice Residue (12 and 30) count 42, the stone is left out')
check(S.count(c, 'Stone') == 50 and S.count(c, 'MelangeSpice') == 0, 'other items count by template; none is 0')
local before = calls
S.count(c, 'SpiceResidue') S.count(c, 'SpiceResidue')
check(calls == before, 'while the checksum is the same the items are not read again')
inv.stacks[3].count = 31 itemData[13].count = 31 inv:sync()
check(S.count(c, 'SpiceResidue') == 43, 'a change of content changes the checksum: read again')
local empty = console(inventory({}, 5))
check(S.count(empty, 'SpiceResidue') == 0, 'an empty storage holds 0')
check(S.count(object({ gone = true }), 'SpiceResidue') == nil, 'a console that is gone cannot be read')

-- ---- 3. taking ------------------------------------------------------------------------------------------------------------------------
local ctx, reason = S.context()
check(ctx and ctx.pc == pc and ctx.handler == handler, 'the context is the player controller and the action handler')
local removed
removed, reason = S.take(ctx, c, 'SpiceResidue', 10)
check(removed == 10 and reason == nil and #deletes == 1 and deletes[1].slot == 0 and deletes[1].qty == 10 and inv.stacks[0].count == 2, 'ten taken from the first stack')
check(deletes[1].db == string.pack('<i8', 11 * 7) and deletes[1].reason == 15, 'with the item\'s database id and the proven reason')
check(roleSeen == 1 and get(c.address + ROLE_AT, 1):byte() == 3, 'the owner\'s Role byte was 1 during the call and is put back')
removed, reason = S.take(ctx, c, 'SpiceResidue', 20)
check(removed == 20 and #deletes == 3 and deletes[2].qty == 2 and deletes[2].slot == 0 and deletes[3].qty == 18 and deletes[3].slot == 3 and inv.stacks[0] == nil and inv.stacks[3].count == 13,
    'twenty more: the 2 left in the first stack (it empties), then 18 from the next')
check(S.count(c, 'SpiceResidue') == 13, 'and the count follows')
removed, reason = S.take(ctx, c, 'SpiceResidue', 20)
check(removed == 13 and reason and reason:find('less than 20', 1, true) and inv.stacks[3] == nil, 'asking for more than it holds takes what there is and says so')
inv.stacks[2] = { id = 14, template = 'SpiceResidue', count = 5 } itemData[14] = { template = 'SpiceResidue', count = 5, db = string.pack('<i8', 98) } inv:sync()
refuse = true
removed, reason = S.take(ctx, c, 'SpiceResidue', 3)
check(removed == 0 and reason == 'the game refused the delete' and inv.stacks[2].count == 5, 'a delete the game refuses takes nothing and says so')
check(get(c.address + ROLE_AT, 1):byte() == 3, 'and the Role byte is back all the same')
refuse = false

-- ---- 4. over a map change, the way consoles.lua pays --------------------------------------------------------------------------------------
-- Item ids are handed out again at every load. Three trips of 2026-12-24 were free: the payment kept the database id an item id had two maps before.
do
    local take, mapChange
    local real = dofile
    local stand = {
        ['native.lua'] = N,
        ['prompt.lua'] = { install = function() return true end },
        ['teleport.lua'] = { start = function(o) take = o.take end },
        ['interworld.lua'] = { start = function() end },
    }
    dofile = function(path) return stand[path:match('[^/]+$')] or real(path) end
    LoopInGameThreadWithDelay = function() end
    RegisterLoadMapPreHook = function(f) mapChange = f end
    local consoles = dofile('Portals/Scripts/consoles.lua')
    consoles.start({ window = { start = function() return true end }, log = function() end, file = '/nonexistent/destinations.txt', mapsFile = '/nonexistent/maps.txt' })
    local here = console(inventory({ [0] = { id = 21, template = 'SpiceResidue', count = 100 } }, 5))
    check(take({ actor = here }, 35) == 35, 'the first trip is paid')
    mapChange()
    local there = inventory({ [0] = { id = 21, template = 'SpiceResidue', count = 100 } }, 5)
    itemData[21].db = string.pack('<i8', 9000) -- the same id, another item
    local paid, whyNot = take({ actor = console(there) }, 35)
    check(paid == 35 and there.stacks[0].count == 65, 'and so is the next one, where an item id of the last map means another item: ' .. tostring(whyNot))
    dofile = real
end

print(string.format('Portals stock tests: %d checks passed%s', passed, failed > 0 and (', ' .. failed .. ' FAILED') or ''))
os.exit(failed == 0 and 0 or 1)
