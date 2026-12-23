-- Offline checks for Scripts/favoritehide.lua (the Recycler window does not list favorites), against a fake UE4SS and fake widgets
-- shaped as measured live on 2026-12-10: W_RecyclerMenu_C > m_ItemList (W_RecyclerList_C) > m_ItemList (W_ListView_C) > m_ListView (the
-- real list, with GetListItems giving wrappers and RemoveItem); each item a RepairStationListEntryData holding a GameItemStaticData at +216.
-- Every use of a dead object fails the test (the real game crashes on them).
--   lua5.4 StorageSorter/tests/favoritehide_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

local touches = {}
local function new(methods, data)
    local o = {}
    setmetatable(o, {
        __index = function(_, k)
            if k == 'IsValid' then return function() return not data.dead end end
            if data.dead then touches[#touches + 1] = tostring(k) end
            if methods[k] then return function(_, ...) return methods[k](data, ...) end end
            return data[k]
        end,
        __newindex = function(_, k, v) data[k] = v end,
    })
    return o, data
end

local W
local function item(address, template, db)
    local d = { address = address, template = template, db = db }
    local o = new({ GetAddress = function(x) return x.address end }, d)
    W.statics[address + 216] = { template = template, db = db }       -- the Recycler's reflected GameItemStaticData
    W.pointed[address + 144] = { template = template, db = db }       -- the vendor's pointer to one
    return o, d
end

local function visibility(v) return new({ GetVisibility = function(d) return d.vis end, SetVisibility = function(d, x) d.vis = x end }, { vis = v }) end

local function makeWindow(opts)
    local w = { items = {}, selected = nil }
    local inner, innerData = new({
        GetListItems = function(d) local out = {} for _, it in ipairs(d.items) do out[#out + 1] = new({ get = function() return it end }, {}) end return out end,
        GetNumItems = function(d) return #d.items end,
        BP_GetSelectedItem = function() return w.selected end,
        BP_ClearSelection = function() w.selected = nil W.cleared = (W.cleared or 0) + 1 end,
        RemoveItem = function(d, data)
            if opts.removeFails then error('no such function') end
            for i, it in ipairs(d.items) do if it == data then table.remove(d.items, i) W.removed[#W.removed + 1] = data.template break end end
        end,
    }, { items = w.items })
    local wrapper = new({ SelectFirstEntry = function()
        W.selectFirst = (W.selectFirst or 0) + 1
        w.selected = w.items[1]
        w.listData.m_LastSelectedItemData = w.items[1]
    end }, { m_ListView = inner })
    local listWidget, listData = new({}, { m_ItemList = wrapper })
    w.listData = listData
    -- the preview panel and the two Recycle buttons, shown (4) as measured live
    local station, stationData = visibility(4)
    local recycle, recycleData = visibility(4)
    local recycleStack, recycleStackData = visibility(4)
    local window, wd = new({ IsVisible = function(d) return d.visible ~= false end, GetAddress = function(d) return d.address end },
        { address = 0x4000, m_ItemList = listWidget, m_RecyclerStation = station, m_RecycleButton = recycle, m_RecycleStackButton = recycleStack })
    w.window, w.wd, w.inner = window, wd, innerData
    w.station, w.recycle, w.recycleStack = stationData, recycleData, recycleStackData
    w.add = function(address, template, db)
        local o = item(address, template, db)
        w.items[#w.items + 1] = o
        return o
    end
    return w
end

-- the vendor's window: m_ShopListView is the DuneListView, the selected item is the window's m_CurrentSelectedItemData
local function makeVendor(opts)
    local w = { items = {}, selected = nil }
    local inner, innerData = new({
        GetListItems = function(d) local out = {} for _, it in ipairs(d.items) do out[#out + 1] = new({ get = function() return it end }, {}) end return out end,
        GetNumItems = function(d) return #d.items end,
        BP_GetSelectedItem = function() return w.selected end,
        BP_ClearSelection = function() w.selected = nil W.cleared = (W.cleared or 0) + 1 end,
        RemoveItem = function(d, data)
            for i, it in ipairs(d.items) do if it == data then table.remove(d.items, i) W.removed[#W.removed + 1] = data.template break end end
        end,
    }, { items = w.items })
    local wrapper = new({ SelectFirstEntry = function()
        W.selectFirst = (W.selectFirst or 0) + 1
        w.selected = w.items[1]
        w.windowData.m_CurrentSelectedItemData = w.items[1]
    end }, { m_ListView = inner })
    -- the Sell button (shown, 4) and the "no items to sell" text (hidden, 2) as measured live
    local button, buttonData = visibility(4)
    local noItems, noItemsData = visibility(2)
    local window, wd = new({ IsVisible = function(d) return d.visible ~= false end, GetAddress = function(d) return d.address end },
        { address = 0x5000 + #W.vendors, m_ShopListView = wrapper, m_BuySellButton = button, m_NoItemsToSell = noItems })
    w.window, w.wd, w.inner, w.windowData, w.button, w.noItems = window, wd, innerData, wd, buttonData, noItemsData
    w.add = function(address, template, db)
        local o = item(address, template, db)
        w.items[#w.items + 1] = o
        return o
    end
    return w
end

local function world(opts)
    opts = opts or {}
    W = { statics = {}, pointed = {}, removed = {}, logs = {}, windows = {}, vendors = {} }
    local main = makeWindow(opts)
    W.windows[1] = main.window
    W.main = main
    W.inner, W.wd, W.window = main.inner, main.wd, main.window
    W.add = main.add
    W.extra = function() local w = makeWindow(opts) W.windows[#W.windows + 1] = w.window return w end
    W.vendor = function() local v = makeVendor(opts) W.vendors[#W.vendors + 1] = v.window return v end
    function FindAllOf(class)
        if class == 'W_RecyclerMenu_C' and not W.noWindow then return W.windows end
        if class == 'W_VendingMachineWindow_C' then return W.vendors end
        return nil
    end
    local class = new({
        ForEachProperty = function(d, f)
            f(new({ GetFName = function() return new({ ToString = function() return 'Other' end }, {}) end, GetOffset_Internal = function() return 8 end }, {}))
            if not opts.noOffset then
                f(new({ GetFName = function() return new({ ToString = function() return 'm_ItemStaticData' end }, {}) end, GetOffset_Internal = function() return 216 end }, {}))
            end
        end,
    }, {})
    function StaticFindObject(path) if path == '/Script/DuneSandbox.RepairStationListEntryData' then return class end return nil end
    function LoopInGameThreadWithDelay(ms, f) W.loop = f W.delay = ms end
end

local U = dofile(here .. '/Scripts/favoritehide.lua')
local function api(favorites)
    return { isFavorite = function(template, db) return favorites[db] == template end,
        staticAt = function(address) return W.statics[address] end,
        staticAtPointer = function(address) return W.pointed[address] end,
        log = function(text) W.logs[#W.logs + 1] = text end }
end

world()
W.add(1000, 'Scanner_Efficient_1', 'db-a')
W.add(2000, 'StaticCompactor_Unique_Compact_06', 'db-b')
W.add(3000, 'B1C4_Unique_RepairTool1', 'db-c')
local state = {}
check('a favorite is taken off the list, the others stay', U.pass(api({ ['db-b'] = 'StaticCompactor_Unique_Compact_06' }), state) == 1
    and #W.inner.items == 2 and W.removed[1] == 'StaticCompactor_Unique_Compact_06')
check('a second look finds nothing more', U.pass(api({ ['db-b'] = 'StaticCompactor_Unique_Compact_06' }), state) == 0 and #W.inner.items == 2)
W.add(4000, 'Scanner_Efficient_1', 'db-d')
check('an item that arrives later is looked at too', U.pass(api({ ['db-d'] = 'Scanner_Efficient_1' }), state) == 1 and #W.inner.items == 2)

world()
W.add(1000, 'Scanner_Efficient_1', 'db-a')
W.add(2000, 'StaticCompactor_Unique_Compact_06', 'db-b')
check('no favorite, nothing removed', U.pass(api({}), {}) == 0 and #W.inner.items == 2)
check('a database id with another template is no favorite', U.pass(api({ ['db-a'] = 'Something_Else' }), {}) == 0 and #W.inner.items == 2)
check('several favorites at once', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1', ['db-b'] = 'StaticCompactor_Unique_Compact_06' }), {}) == 2 and #W.inner.items == 0)

world()
W.add(1000, 'Scanner_Efficient_1', 'db-a')
W.wd.visible = false
check('a hidden window is left alone', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {}) == 0 and #W.inner.items == 1)
W.wd.visible = true
W.wd.dead = true
check('a freed window is never touched', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {}) == 0 and #touches == 0)
W.wd.dead = false
W.noWindow = true
check('no window at all', U.pass(api({}), {}) == 0)

-- a stale window that lingers hidden, next to the open one
world()
local stale = W.extra()
stale.add(7000, 'Scanner_Efficient_1', 'db-a')
stale.wd.visible = false
W.add(1000, 'Scanner_Efficient_1', 'db-a')
check('a hidden stale window is left alone and the open one is cleaned', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {}) == 1 and #W.inner.items == 0
    and #stale.inner.items == 1)
world()
local gone = W.extra()
gone.wd.dead = true
W.add(1000, 'Scanner_Efficient_1', 'db-a')
touches = {}
check('a freed window next to the open one is never touched', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {}) == 1 and #touches == 0)

-- the selection: the window opens with the first entry selected
world()
local first = W.add(1000, 'Scanner_Efficient_1', 'db-a')
W.add(2000, 'Boots', 'db-b')
W.add(3000, 'Ring', 'db-c')
W.main.selected, W.main.listData.m_LastSelectedItemData = first, first
check('the selected entry is a favorite: the first one left gets selected, in both places', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {}) == 1
    and W.main.selected ~= first and W.main.selected == W.main.items[1] and W.main.listData.m_LastSelectedItemData == W.main.items[1])
world()
first = W.add(1000, 'Scanner_Efficient_1', 'db-a')
local second = W.add(2000, 'Boots', 'db-b')
W.add(3000, 'Ring', 'db-c')
W.main.selected, W.main.listData.m_LastSelectedItemData = second, second
check('the selected entry stays when it is not removed', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {}) == 1 and W.main.selected == second
    and (W.selectFirst or 0) == 0)
world()
first = W.add(1000, 'Scanner_Efficient_1', 'db-a')
local only = W.add(2000, 'Boots', 'db-b')
W.main.selected, W.main.listData.m_LastSelectedItemData = first, first
check('every entry a favorite: nothing is selected any more (Recycle has nothing to act on)', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1', ['db-b'] = 'Boots' }), {}) == 2
    and W.main.selected == nil and W.main.listData.m_LastSelectedItemData == nil and (W.cleared or 0) == 1)

world({ noOffset = true })
W.add(1000, 'Scanner_Efficient_1', 'db-a')
local a = api({ ['db-a'] = 'Scanner_Efficient_1' })
local st = {}
check('a changed item layout: nothing removed, said once', U.pass(a, st) == 0 and U.pass(a, st) == 0 and #W.inner.items == 1 and #W.logs == 1)

world({ removeFails = true })
W.add(1000, 'Scanner_Efficient_1', 'db-a')
check('a failing removal is not counted and does not raise', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {}) == 0)

world()
W.add(1000, 'Scanner_Efficient_1', 'db-a')
local o = api({ ['db-a'] = 'Scanner_Efficient_1' })
local active = false
o.active = function() return active end
check('install starts a loop of its own', U.install(o) == true and W.delay == U.DELAY_MS and type(W.loop) == 'function')
check('while items cannot be read yet: the windows are left alone', W.loop() == false and #W.inner.items == 1 and #W.logs == 0)
active = true
check('the loop takes the favorite off and keeps going', W.loop() == false and #W.inner.items == 0)
o.staticAt = function() error('boom') end
W.add(5000, 'X', 'db-x')
check('an error in a pass is logged once and the loop goes on', W.loop() == false and W.loop() == false and #W.logs == 1 and W.logs[1]:find('boom', 1, true) ~= nil)


-- ---- the NPC vendor's window ------------------------------------------------------------------------------------------------------
world()
local v = W.vendor()
local v1 = v.add(1000, 'Scanner_Efficient_1', 'db-a')
v.add(2000, 'Boots', 'db-b')
check('a favorite is taken off the vendor list', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {}) == 1 and #v.inner.items == 1 and W.removed[1] == 'Scanner_Efficient_1')

world()
v = W.vendor()
v1 = v.add(1000, 'Scanner_Efficient_1', 'db-a')
v.add(2000, 'Boots', 'db-b')
v.selected, v.windowData.m_CurrentSelectedItemData = v1, v1
check('the vendor window had the favorite selected: the first one left is, in both places', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {}) == 1
    and v.selected == v.items[1] and v.windowData.m_CurrentSelectedItemData == v.items[1] and v.items[1].template == 'Boots')

world()
v = W.vendor()
v1 = v.add(1000, 'Scanner_Efficient_1', 'db-a')
v.selected, v.windowData.m_CurrentSelectedItemData = v1, v1
check('every item a favorite: nothing is selected, the Sell button has nothing to act on', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {}) == 1
    and v.selected == nil and v.windowData.m_CurrentSelectedItemData == nil)

world()
v = W.vendor()
v.add(1000, 'Offer_Of_The_Vendor', 'db-z') -- the Buy tab: the vendor's own offers, nobody's favorites
check('offers of the vendor are not touched', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {}) == 0 and #v.inner.items == 1)

world()
v = W.vendor()
v.add(1000, 'Scanner_Efficient_1', 'db-a')
W.add(3000, 'Scanner_Efficient_1', 'db-a')
check('the Recycler and the vendor are cleaned in one pass, each in its own list', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {}) == 2
    and #v.inner.items == 0 and #W.inner.items == 0)

world()
v = W.vendor()
v.add(1000, 'Scanner_Efficient_1', 'db-a')
W.pointed = {} -- the item data cannot be read
local o2 = api({ ['db-a'] = 'Scanner_Efficient_1' })
local st2 = {}
check('vendor data that cannot be read: nothing removed, said once, naming the window', U.pass(o2, st2) == 0 and U.pass(o2, st2) == 0 and #v.inner.items == 1
    and #W.logs == 1 and W.logs[1]:find('vendor', 1, true) ~= nil)

world()
v = W.vendor()
v.add(1000, 'Scanner_Efficient_1', 'db-a')
v.wd.visible = false
check('a hidden vendor window is left alone', U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {}) == 0 and #v.inner.items == 1)


-- the Sell button of a vendor window left empty
world()
v = W.vendor()
v1 = v.add(1000, 'Scanner_Efficient_1', 'db-a')
v.selected, v.windowData.m_CurrentSelectedItemData = v1, v1
local st3 = {}
local o3 = api({ ['db-a'] = 'Scanner_Efficient_1' })
U.pass(o3, st3)
check('every item a favorite: the Sell button is collapsed and the "no items" text shown', v.button.vis == 1 and v.noItems.vis == 4)
v.button.vis = 4 -- the game shows its button again
U.pass(o3, st3)
check('the game showing the button again while the list is empty: it is collapsed again', v.button.vis == 1 and v.noItems.vis == 4)
v.add(2000, 'Boots', 'db-b') -- the other tab fills the list
U.pass(o3, st3)
check('the list has items again: button and text are back as they were', v.button.vis == 4 and v.noItems.vis == 2)
U.pass(o3, st3)
check('and they are left alone afterwards', v.button.vis == 4 and v.noItems.vis == 2)

world()
v = W.vendor()
v.add(1000, 'Scanner_Efficient_1', 'db-a')
v.add(2000, 'Boots', 'db-b')
U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {})
check('items left in the list: the Sell button stays', v.button.vis == 4 and v.noItems.vis == 2)

world()
v = W.vendor() -- a list that is empty from the start is the game's own business
U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {})
check('an empty vendor list that no favorite emptied is not touched', v.button.vis == 4 and v.noItems.vis == 2)

-- the Recycler's preview panel and buttons of a list left empty
world()
local r1 = W.add(3000, 'Scanner_Efficient_1', 'db-a')
W.main.selected, W.main.listData.m_LastSelectedItemData = r1, r1
local st4, o4 = {}, api({ ['db-a'] = 'Scanner_Efficient_1' })
U.pass(o4, st4)
check('Recycler list emptied by favorites: the preview panel and both buttons are hidden', #W.inner.items == 0
    and W.main.station.vis == 2 and W.main.recycle.vis == 2 and W.main.recycleStack.vis == 2)
W.main.station.vis = 4 -- the game shows the panel again
U.pass(o4, st4)
check('the game showing the panel again while the list is empty: hidden again', W.main.station.vis == 2)
W.add(4000, 'Boots', 'db-b')
U.pass(o4, st4)
check('the list has items again: panel and buttons are back', W.main.station.vis == 4 and W.main.recycle.vis == 4 and W.main.recycleStack.vis == 4)

world()
W.add(3000, 'Scanner_Efficient_1', 'db-a')
W.add(3001, 'Boots', 'db-b')
U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {})
check('Recycler items left: panel and buttons stay', W.main.station.vis == 4 and W.main.recycle.vis == 4)

world()
U.pass(api({ ['db-a'] = 'Scanner_Efficient_1' }), {}) -- nothing to recycle from the start: the game's own empty window
check('Recycler list empty from the start: not touched', W.main.station.vis == 4 and W.main.recycle.vis == 4)

print(string.format('favoritehide: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
