-- Research (DevBridge): sends the game ONE inventory action through its own server-side path,
-- PlayerActionSystemHandler:ServerPerformAction (the RPC a multiplayer client sends; in single-player the UI calls
-- the inventory code directly, so nothing to copy from it). The server validates every field, as it must for
-- untrusted clients: the slots, the items' database ids, and each inventory's checksum, which it compares with the
-- uint32 the inventory keeps at +0x32c (when its validation flag is on; it is). Run list_items.lua first.
--   S.act = { kind = 'move' | 'split' | 'join', storage = <index in S.storages>, src = <slot>, to = <storage index,
--             default the same>, dst = <slot>, quantity = <n>, callback = <true: ask for an answer> }
--   move: the whole stack in slot src to the empty slot dst. split: `quantity` of it to the empty slot dst. join:
--   `quantity` (default all) of it onto the same item in slot dst. Source and target may be different storages.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local SCRIPT = '/Script/DuneSandbox.'
local REASON = { move = 22, split = 25, join = 24 } -- EInventoryItemAddReason::Transfer / StackSplit / StackMerge
local a = S.act
if not (a and REASON[a.kind] and S.slots and S.slots[a.storage]) then return 'set S.act and run list_items.lua first' end
local function find(path) local o = StaticFindObject(path) if valid(o) then return o end end
local to = a.to or a.storage
if not S.slots[to] then return 'list the target storage too (S.listCount)' end
local inv, dinv = find(S.storages[a.storage].inv), find(S.storages[to].inv)
local src, dst = S.slots[a.storage][a.src], S.slots[to][a.dst]
if not (inv and dinv and src and src.db) then return 'no item in the source slot' end
if a.kind == 'join' and not (dst and dst.db) then return 'no item in the target slot' end
if a.kind ~= 'join' and dst then return 'the target slot is not empty' end

local CLASS = { move = 'InventoryActionMoveItem', split = 'InventoryActionSplitItem', join = 'InventoryActionJoinItems' }
local cls = find(SCRIPT .. CLASS[a.kind])
local offsets = {}
cls:ForEachProperty(function(p) offsets[p:GetFName():ToString()] = p:GetOffset_Internal() end)
local function checksumOf(i) return (string.unpack('<I4', N.read(i:GetAddress() + 0x32c, 4))) end
local checksum, dchecksum = checksumOf(inv), checksumOf(dinv)
local pc = FindFirstOf('DunePlayerController')
local handler = FindFirstOf('PlayerActionSystemHandler') -- one, on the player controller

local act = StaticConstructObject(cls, handler)
if not valid(act) then return 'could not create the action' end
act.m_Instigator = pc
if a.callback then act.m_bIsRequestWithCallback = true end -- ask the server to answer (research)
act.m_SrcInventory = inv
act.m_DstInventory = dinv
act.m_ItemAddReason = REASON[a.kind]
act.m_SrcInventoryChecksum = checksum
act.m_DstInventoryChecksum = dchecksum
if a.kind == 'move' then
    act.m_SrcIndex, act.m_DstIndex = a.src, a.dst
    N.write(act:GetAddress() + offsets.m_ItemDatabaseId, src.db)
elseif a.kind == 'split' then
    act.m_SrcIndex, act.m_DstIndex, act.m_Quantity = a.src, a.dst, a.quantity
    N.write(act:GetAddress() + offsets.m_ItemDatabaseId, src.db)
else
    act.m_SrcItemIndex, act.m_DstItemIndex, act.m_Quantity = a.src, a.dst, a.quantity or src.count
    N.write(act:GetAddress() + offsets.m_SrcItemDatabaseId, src.db)
    N.write(act:GetAddress() + offsets.m_DstItemDatabaseId, dst.db)
end
print(string.format('%s: "%s" slot %d (%s x%d) -> "%s" slot %d, quantity %s, checksums %d %d', a.kind,
    S.storages[a.storage].name, a.src, tostring(src.template), src.count, S.storages[to].name, a.dst,
    tostring(a.quantity or src.count), checksum, dchecksum))
handler:ServerPerformAction({ m_ActionMessage = act })
print(string.format('checksums now %d %d', checksumOf(inv), checksumOf(dinv)))
return 'sent'
