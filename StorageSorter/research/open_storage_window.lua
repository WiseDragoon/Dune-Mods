-- Research (DevBridge), 2026-12-03: can the game's own storage window show a chest of ANOTHER base, wherever the player
-- stands, and will it move items? Opens the loot-container window (DuneHUDBase:ShowUIWindow(EWindowWidgets::LootContainer
-- = 41, CustomLootContainerWindowData { m_Inventory, m_InventoryNameOverride, m_LootableActor; m_TetherSource })), the
-- window the bankers' "store some items" opens on the bank inventory. Moves nothing itself: the player may drag.
--   S.win = { totem = <base console entity id>, label = '"Spice Melange"' (a storage's label; nil: the nearest) }
--   tools/bridge.sh StorageSorter/research/open_storage_window.lua
-- Leaves S.winCheck = { path, sum, items } to compare after the player's drag (S.winCheck.report()).
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
assert(game.init(N))
local w = S.win
if not (w and w.totem) then return 'set S.win = { totem, label } first' end
local pc, pawn = game.player()
local hud = pc and pc.MyHUD
if not valid(hud) then return 'no HUD' end
local px, py, pz = game.position(pawn)
local pick, best
for _, s in ipairs(game.storages(w.totem)) do
    if s.kind == 'storage' and (not w.label or s.label == w.label) then
        local a = s.inv:GetOuter():GetOwner()
        local x, y, z = game.position(a)
        local d = x and math.sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2) or math.huge
        if not best or d < best then pick, best = { s = s, actor = a }, d end
    end
end
if not pick then return 'no such storage' end
local cls = StaticFindObject('/Script/DuneSandbox.CustomLootContainerWindowData')
local data = StaticConstructObject(cls, hud)
if not valid(data) then return 'could not make the window data' end
data.m_Inventory = pick.s.inv
data.m_InventoryNameOverride = FText(pick.s.label:gsub('"', '') .. ' (' .. string.format('%.0f m away', best / 100) .. ')')
data.m_LootableActor = pick.actor
data.m_TetherSource = pawn
local items = {}
for _, it in ipairs(game.items(pawn, pick.s.inv) or {}) do items[#items + 1] = it.count .. ' ' .. game.itemName(it.template) end
local sum = game.checksum(pick.s.inv)
local ok, shown = pcall(function() return hud:ShowUIWindow(41, data) end)
S.winCheck = { path = pick.s.inv:GetFullName():match('^%S+ (.+)$'), sum = sum, items = table.concat(items, ', ') }
print(string.format('%s, %.0f m away: %s (checksum %s)', pick.s.label, best / 100, S.winCheck.items, tostring(sum)))
return 'ShowUIWindow: ' .. tostring(ok) .. ' ' .. tostring(shown)
