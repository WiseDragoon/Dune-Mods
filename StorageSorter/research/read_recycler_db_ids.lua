-- Research (DevBridge, READS ONLY, valid-guarded), 2026-12-10: the database id of every item the open Recycler window lists, read from the
-- list data's GameItemStaticData (DatabaseId at +112, as game.lua reads an item's), to compare with the backpack snapshot.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/.claude/worktrees/exciting-leakey-5a18ed/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local function ok(o) if o == nil then return false end local s, v = pcall(function() return o:IsValid() end) return s and v == true end
local function hex(s) return (s:gsub('.', function(c) return string.format('%02x', c:byte()) end)) end
local w = FindFirstOf('W_RecyclerMenu_C')
if not ok(w) then return 'no valid W_RecyclerMenu_C' end
local list = w.m_ItemList
if not ok(list) then return 'no list' end
local lv = list.m_ItemList
if not ok(lv) then return 'no list view' end
local dataClass = StaticFindObject('/Script/DuneSandbox.RepairStationListEntryData')
local off
dataClass:ForEachProperty(function(p) if p:GetFName():ToString() == 'm_ItemStaticData' then off = p:GetOffset_Internal() end end)
print('m_ItemStaticData offset', off)
local items = lv:GetListItems()
for i, d0 in ipairs(items) do
    local d = d0
    if not ok(d) then local s, v = pcall(function() return d0:get() end) if s then d = v end end
    if ok(d) then
        local raw = N.read(d:GetAddress() + off + 112, 8)
        local name = ''
        pcall(function() name = d.m_ItemStaticData.Name:ToString() end)
        print(i, raw and hex(raw) or '?', name)
    else
        print(i, 'not valid', type(d))
    end
end
