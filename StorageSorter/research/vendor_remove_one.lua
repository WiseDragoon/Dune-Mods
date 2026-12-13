-- Research (DevBridge, WRITES ONLY the open vendor window's list view; no item is touched), 2026-12-10, for the item "Favorite" feature:
-- does RemoveItem take an entry off the vendor's list, and what does the window then keep selected (m_CurrentSelectedItemData: what the
-- Sell button acts on)? Removes the entry whose item template contains NAME; the user must NOT press Sell. Closing and reopening
-- the window lists it again.   tools/bridge.sh StorageSorter/research/vendor_remove_one.lua
local NAME = 'StaticCompactor'
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/.claude/worktrees/exciting-leakey-5a18ed/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local function ok(o) if o == nil then return false end local s, v = pcall(function() return o:IsValid() end) return s and v == true end
local w
for _, x in ipairs(FindAllOf('W_VendingMachineWindow_C') or {}) do if ok(x) and x:IsVisible() then w = x end end
if not w then return 'no visible vendor window' end
local wrapper = w.m_ShopListView
local inner = wrapper.m_ListView
local function templateOf(d)
    if not ok(d) then return '(invalid)' end
    local raw = N.read(d:GetAddress() + 144, 8)
    local ptr = raw and string.unpack('<I8', raw)
    local st = ptr and game.staticAt(ptr)
    return st and st.template or '?'
end
local function report(label)
    local sel = w.m_CurrentSelectedItemData
    local viewSel = inner:BP_GetSelectedItem()
    print(label, 'items', inner:GetNumItems(), 'window.m_CurrentSelectedItemData', templateOf(sel), 'list selected', templateOf(viewSel))
end
report('now')
local target
for _, w0 in ipairs(inner:GetListItems()) do
    local s, d = pcall(function() return w0:get() end)
    if s and ok(d) and templateOf(d):find(NAME, 1, true) then target = d end
end
if not target then return 'no entry with ' .. NAME end
inner:RemoveItem(target)
report('after RemoveItem')
print('SelectFirstEntry', pcall(function() wrapper:SelectFirstEntry() end))
report('after SelectFirstEntry')
