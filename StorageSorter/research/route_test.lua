-- Research (DevBridge): merging a stack into another container's stack without access to that container.
-- Access (the server's check for split/join/move actions) is only full for inventories the player owns, or for a
-- container the player is interacting with right now. So the merge goes through the player's backpack:
--   1. cheat-move the target's stack E into the backpack   2. cheat-move the incoming stack S into the backpack
--   3. join S onto E inside the backpack (owner access)    4. cheat-move E back into the target
-- Setup first (so there is something to merge): a second Fuel Cell stack in the test chest, made by moving the
-- "Fuel Cells" stack into the backpack, splitting 100 off there, and moving both back out.
-- Run probe_storages.lua first. Reports after every step and stops at the first failure.
--   S.stage: the staging inventory, by the end of its name (default the backpack). Candidates the player owns (owner
--   access): 'P2pTradingInventory.P2pTradingInventory_Inner' (10 slots, no volume limit, unused in single-player).
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
if not N.available() then return 'the native bridge (version ' .. N.VERSION .. ') is not loaded' end
local SCRIPT = '/Script/DuneSandbox.'
local function find(path) local o = StaticFindObject(path) if valid(o) then return o end end
local pc = FindFirstOf('DunePlayerController')
local pawn = pc.Pawn
local handler = FindFirstOf('PlayerActionSystemHandler')

local function storage(name)
    for _, e in ipairs(S.storages or {}) do if e.name == name then return find(e.inv) end end
end
local stageName = S.stage or 'BackpackInventory.BackpackInventory_Inner'
local backpack -- the staging inventory (named for the backpack, the first one tried)
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    local full = inv:GetFullName()
    -- exactly that inventory: sub-inventories' names start the same way (..._Inner.SubInventory_...)
    if full:find(pawn:GetFName():ToString(), 1, true) and full:sub(-#stageName - 1) == '.' .. stageName then backpack = inv end
end
-- S.routeTarget: the target container's inventory path (default the first named "Fuel Cells")
local fuel, chest = (S.routeTarget and find(S.routeTarget)) or storage('Fuel Cells'), storage('##StorageContainer_Placeable')
if not (backpack and fuel and chest) then return 'an inventory is missing' end

local function entityId(inv) return N.u64(N.read(inv:GetAddress() + 56, 8), 0) end
local function slots(inv)
    local head = N.read(inv:GetAddress() + 448, 16)
    local a = head and N.array(head, 0)
    local list = {}
    if a and a.count > 0 and a.count <= 2000 and a.data > 0x10000 then
        local bytes = N.read(a.data, a.count * 8)
        for i = 0, a.count - 1 do list[i] = N.u64(bytes, i * 8) end
    end
    return list, a and a.count or 0
end
local function slotOf(inv, id) for i, v in pairs(slots(inv)) do if v == id then return i end end end
local function freeSlot(inv)
    local list, n = slots(inv)
    for i = 0, n - 1 do if list[i] == 0 then return i end end
    if n < inv.m_InitialMaxItemCount then return n end
end
local lib = find(SCRIPT .. 'Default__GameItemStaticDataComponent_BlueprintAcessLibrary')
local fn = find(SCRIPT .. 'GameItemStaticDataComponent_BlueprintAcessLibrary:FglGetGameItemStaticDataComponent')
local out = N.params(fn).OutGameItemStaticDataComponent
local function item(id)
    local raw = N.call(lib, fn, { WorldContextObject = N.ptr(pawn), InEntityId = N.pack(id) }, { { at = out.offset + 504, to = out.offset } })
    if not raw then return nil end
    return { id = id, template = N.name(raw, out.offset + 96), count = N.i32(raw, out.offset + 492), db = raw:sub(out.offset + 113, out.offset + 120) }
end
local function show(inv, label)
    local parts = {}
    for i, id in pairs(slots(inv)) do
        if id ~= 0 then local it = item(id) parts[#parts + 1] = string.format('[%d] %s x%d', i, it and tostring(it.template) or '?', it and it.count or -1) end
    end
    table.sort(parts)
    print(string.format('    %s: %s', label, #parts > 0 and table.concat(parts, ' ') or 'empty'))
end

local cm = StaticConstructObject(find('/Script/Engine.CheatManager'), pc)
local mover = StaticConstructObject(find(SCRIPT .. 'InventoryCheatManager'), cm)
local function move(id, inv) mover:InventoryMoveItem(id, entityId(inv), -1) return slotOf(inv, id) ~= nil end
local function action(kind, inv, src, dst, quantity)
    local a, b = item(slots(inv)[src]), dst and (slots(inv)[dst] or 0) ~= 0 and item(slots(inv)[dst])
    local cls = find(SCRIPT .. (kind == 'split' and 'InventoryActionSplitItem' or 'InventoryActionJoinItems'))
    local offsets = {}
    cls:ForEachProperty(function(p) offsets[p:GetFName():ToString()] = p:GetOffset_Internal() end)
    local sum = string.unpack('<I4', N.read(inv:GetAddress() + 0x32c, 4))
    local act = StaticConstructObject(cls, handler)
    act.m_Instigator, act.m_SrcInventory, act.m_DstInventory = pc, inv, inv
    act.m_SrcInventoryChecksum, act.m_DstInventoryChecksum = sum, sum
    if kind == 'split' then
        act.m_SrcIndex, act.m_DstIndex, act.m_Quantity, act.m_ItemAddReason = src, dst, quantity, 25
        N.write(act:GetAddress() + offsets.m_ItemDatabaseId, a.db)
    else
        act.m_SrcItemIndex, act.m_DstItemIndex, act.m_Quantity, act.m_ItemAddReason = src, dst, quantity or a.count, 24
        N.write(act:GetAddress() + offsets.m_SrcItemDatabaseId, a.db)
        N.write(act:GetAddress() + offsets.m_DstItemDatabaseId, b.db)
    end
    handler:ServerPerformAction({ m_ActionMessage = act })
    return string.unpack('<I4', N.read(inv:GetAddress() + 0x32c, 4)) ~= sum
end
local function step(label, ok)
    print((ok and 'ok   ' or 'FAIL ') .. label)
    show(fuel, '"Fuel Cells"') show(chest, 'test chest')
    if not ok then error('stopped at: ' .. label, 0) end
end

local E = slots(fuel)[0]
if not E or E == 0 then return 'no stack in slot 0 of "Fuel Cells"' end
print(string.format('staging: %s, entity %x, slots %s, volume %s, free slot %s', backpack:GetFullName():match('[^.]+%.[^.]+$'),
    entityId(backpack), tostring(backpack.m_InitialMaxItemCount), tostring(backpack.m_MaxItemVolume), tostring(freeSlot(backpack))))
-- Setup: a second stack of the same item in the test chest.
step('setup 1: "Fuel Cells" stack into the backpack', move(E, backpack))
local eSlot, sSlot = slotOf(backpack, E), freeSlot(backpack)
step(string.format('setup 2: split 100 off in the backpack (slot %d -> %d)', eSlot, sSlot), action('split', backpack, eSlot, sSlot, 100))
local S2 = slots(backpack)[sSlot]
step('setup 3: the 100 into the test chest', move(S2, chest))
step('setup 4: the rest back into "Fuel Cells"', move(E, fuel))
-- The merge.
step('merge 1: target stack into the backpack', move(E, backpack))
step('merge 2: incoming stack into the backpack', move(S2, backpack))
step('merge 3: join in the backpack', action('join', backpack, slotOf(backpack, S2), slotOf(backpack, E)))
step('merge 4: merged stack back into "Fuel Cells"', move(E, fuel))
return 'route works'
