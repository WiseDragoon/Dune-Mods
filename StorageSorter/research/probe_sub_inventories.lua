-- Research probe (DevBridge, READS ONLY), 2026-12-08: every sub-inventory of the player (backpack, bank, others) and what it holds,
-- to see whether anything lives in them across a game restart (persistence of the parking place of the refuel).
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local pc, pawn = game.player()
if not (pc and pawn) then return 'no player' end
local char = pc.Character
if not (char and char:IsValid()) then return 'the player is not on foot: not reading' end
local mine = pawn:GetFName():ToString()
local out = {}
for _, inv in ipairs(FindAllOf('ItemInventory') or {}) do
    if inv:IsValid() then
        local full = inv:GetFullName()
        if full:find(mine, 1, true) and full:find('SubInventory', 1, true) then
            local items = game.items(pawn, inv) or {}
            local max
            pcall(function() max = inv.m_InitialMaxItemCount end)
            local what = {}
            for _, it in ipairs(items) do what[#what + 1] = string.format('%s x%d (slot %d)', it.template, it.count, it.slot) end
            out[#out + 1] = string.format('%s  slots %s  items %d  %s', full:gsub('^.-' .. mine:gsub('%p', '%%%0') .. '%.', ''), tostring(max), #items, table.concat(what, ', '))
        end
    end
end
if #out == 0 then out[1] = 'no sub-inventories found' end
return table.concat(out, '\n')
