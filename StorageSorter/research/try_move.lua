-- Research (DevBridge): moves ONE stack with the game's own server-side move, InventoryCheatManager:InventoryMoveItem
-- (a console command: "InventoryMoveItem {ItemToMoveEttID} {TargetInventoryEttID} [TargetIndex]"; MODDING-NOTES,
-- "Inventories and items"). Run probe_storages.lua and probe_items_read.lua first.
--   S.move = { item = <item entity id>, to = <index in S.storages>, index = <target slot, default -1> }
-- The command's object must sit in a CheatManager inside the player controller: its GetWorld is
-- GetOuter()->GetWorld() and its player lookup (for error messages) is GetOuter()->GetOuter(). The CheatManager here
-- is only that container: it is never installed on the controller or initialised. TargetIndex -1: the game picks a
-- free slot in the target, like the E key.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local m = S.move
if not (m and m.item and m.to and S.storages and S.storages[m.to]) then return 'set S.move = { item, to } first' end
local function find(path) local o = StaticFindObject(path) if valid(o) then return o end end
local function ids(inv)
    local head = N.read(inv:GetAddress() + 448, 16)
    local a = head and N.array(head, 0)
    if not a or a.count <= 0 or a.count > 1000 or a.data < 0x10000 then return '(none)' end
    local bytes = N.read(a.data, a.count * 8)
    local out = {}
    for i = 0, a.count - 1 do out[#out + 1] = string.format('%x', N.u64(bytes, i * 8)) end
    return table.concat(out, ' ')
end
local src, dst = find(S.storages[1].inv), find(S.storages[m.to].inv)
if not (src and dst) then return 'an inventory is gone' end
local target = N.u64(N.read(dst:GetAddress() + 56, 8), 0)
print(string.format('before: "%s" %s | "%s" %s', S.storages[1].name, ids(src), S.storages[m.to].name, ids(dst)))

local pc = FindFirstOf('DunePlayerController')
local cm = StaticConstructObject(find('/Script/Engine.CheatManager'), pc)
local ext = valid(cm) and StaticConstructObject(find('/Script/DuneSandbox.InventoryCheatManager'), cm)
if not valid(ext) then return 'could not create the command object' end
print(string.format('moving %x to inventory %x ("%s") slot %d', m.item, target, S.storages[m.to].name, m.index or -1))
ext:InventoryMoveItem(m.item, target, m.index or -1)
print(string.format('after:  "%s" %s | "%s" %s', S.storages[1].name, ids(src), S.storages[m.to].name, ids(dst)))
return 'moved (check again next frame)'
