-- Research (DevBridge), 2026-12-08: the game's own InventoryActionDeleteItem (m_Inventory, m_ItemIndex, m_ItemDatabaseId,
-- m_Quantity) run on a STORAGE the player does not own, to delete a few Welding Wire straight out of a chest. Header lines:
--   local ROLE = true|false (flip the owner actor's Role byte around the call)   local WHERE = 'storage'|'backpack'   local GO = false|true   (false: only find the stacks)   local Q = <quantity to delete>   local TEMPLATE = 'WeldingMaterial'
-- Uses the sorter's own Scripts (game.lua). One delete, then it reads the stack back.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
local ok, why = game.init(N)
if not ok then return 'init failed: ' .. tostring(why) end
local pc, pawn = game.player()
if not pawn then return 'no player' end
local totems, seen = {}, {}
for _, a in ipairs(FindAllOf('DunePlaceableBase') or {}) do
    local id = a:IsValid() and a.m_TotemOwnerEntityId.m_Id
    if id and id ~= 0 and not seen[id] then seen[id] = true totems[#totems + 1] = id end
end
local found = {}
if WHERE == 'backpack' then
    local pname = pawn:GetFName():ToString()
    for _, o in ipairs(FindAllOf('ItemInventory') or {}) do
        local n = o:IsValid() and o:GetFullName() or ''
        if n:find(pname, 1, true) and n:sub(-#'BackpackInventory.BackpackInventory_Inner') == 'BackpackInventory.BackpackInventory_Inner' then
            local s = { inv = o, label = 'your backpack', kind = 'backpack' }
            for _, it in ipairs(game.items(pawn, o) or {}) do
                if it.template == TEMPLATE then found[#found + 1] = { totem = 0, s = s, it = it } end
            end
        end
    end
    totems = {}
end
for _, totem in ipairs(totems) do
    for _, s in ipairs(game.storages(totem)) do
        for _, it in ipairs(game.items(pawn, s.inv) or {}) do
            if it.template == TEMPLATE then found[#found + 1] = { totem = totem, s = s, it = it } end
        end
    end
end
local out = { #totems .. ' base(s), ' .. #found .. ' stack(s) of ' .. TEMPLATE }
for i, f in ipairs(found) do
    out[#out + 1] = string.format('  [%d] base %x  %s (%s) slot %d  id %x  count %d', i, f.totem, f.s.label or '?', f.s.kind or '?', f.it.slot, f.it.id, f.it.count)
end
if not GO then return table.concat(out, '\n') end
-- pick the smallest stack that holds more than Q (a chest, not an output)
local pick
for _, f in ipairs(found) do
    if f.it.count > Q and f.s.kind ~= 'output' and (not pick or f.it.count < pick.it.count) then pick = f end
end
if not pick then return table.concat(out, '\n') .. '\nno suitable stack' end
local cls = StaticFindObject('/Script/DuneSandbox.InventoryActionDeleteItem')
local ctx = game.context(pc, pawn)
local inv, it = pick.s.inv, pick.it
local sum = game.checksum(inv)
local data = game.item(pawn, it.id)
local act = StaticConstructObject(cls, ctx.handler)
act.m_Instigator = pc
act.m_Inventory = inv
act.m_ItemIndex = it.slot
act.m_Quantity = Q
act.m_ItemAddReason = 15 -- Repair
act.m_InventoryChecksum = sum
local offs = {}
cls:ForEachProperty(function(p) offs[p:GetFName():ToString()] = p:GetOffset_Internal() end)
if not N.write(act:GetAddress() + offs.m_ItemDatabaseId, data.db) then return 'could not write the database id' end
out[#out + 1] = string.format('deleting %d of %s from %s slot %d (stack %d), checksum %s', Q, TEMPLATE, pick.s.label or '?', it.slot, it.count, tostring(sum))
local actor = ROLE and pick.s.inv.m_OwningComponent:GetOwner()
local roleAt, roleOrig
if ROLE and actor and actor:IsValid() then
    roleAt = actor:GetAddress() + 0x1d8
    roleOrig = N.read(roleAt, 1)
    out[#out + 1] = 'owner actor ' .. actor:GetFullName():sub(1, 90) .. ' role ' .. tostring(roleOrig and roleOrig:byte())
end
local sent, err = pcall(function()
    if roleOrig then N.write(roleAt, string.char(1)) end -- ROLE_SimulatedProxy: the access check's shortcut
    ctx.handler:ServerPerformAction({ m_ActionMessage = act })
end)
if roleOrig then
    N.write(roleAt, roleOrig)
    out[#out + 1] = 'role restored to ' .. tostring(N.read(roleAt, 1):byte())
end
out[#out + 1] = 'sent (' .. tostring(sent) .. (sent and '' or (' ' .. tostring(err))) .. '); checksum now ' .. tostring(game.checksum(inv)) .. ' (changed: ' .. tostring(game.checksum(inv) ~= sum) .. ')'
return table.concat(out, '\n')
