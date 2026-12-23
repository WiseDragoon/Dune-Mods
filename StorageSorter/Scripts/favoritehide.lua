-- Storage Sorter: the windows that list the player's items for recycling or selling do not list the player's favorite items (the user,
-- 2026-12-10; Scripts/favorites.lua says what a favorite is). Measured live that day:
--   - Both windows keep their list in a DuneListView (a W_ListView_C), whose m_ListView (a DuneInternalListView, a UMG ListView) is the real
--     list. m_ListView:RemoveItem(data) takes the entry off the screen at once. Closing and opening a window makes a new one with every
--     entry again, and no hook fires for it, so a short loop looks at the windows that are open.
--   - The Recycler (W_RecyclerMenu_C): m_ItemList (RepairStationListWidget) holds the DuneListView (its m_ItemList) and the selected
--     item (m_LastSelectedItemData); the list's items are RepairStationListEntryData, each with a GameItemStaticData (m_ItemStaticData,
--     reflected) holding the item's template and database id, the same database id the backpack's item has.
--   - The NPC vendor's window (W_VendingMachineWindow_C), on its Sell tab: m_ShopListView is the DuneListView, the selected item is
--     m_CurrentSelectedItemData, and the window sells from the backpack, the hotbar AND the worn gear. Its items are ShopItemGuiData, with
--     no reflected property: at +144 a pointer to the item's GameItemStaticData (entity id +104, database id +112). On the Buy tab the
--     same list holds the vendor's offers, which are not anyone's favorites.
--   - The Recycle and Sell buttons act on the SELECTED item, and the window opens with the first one selected. Taking an entry off the list
--     does not change the selection, so a favorite that was selected could still be recycled or sold: after a removal the first item left
--     is selected (DuneListView:SelectFirstEntry sets both places), or, with none left, the selection is cleared (BP_ClearSelection on the
--     real list, and the window's or list widget's selected-item property emptied).
--   - The vendor's Sell button also keeps showing the price of the item that was selected when the window opened ("Sell (28,500)", seen
--     with a list left empty). With the list emptied the button is collapsed and the window's own "no items to sell" text (m_NoItemsToSell,
--     hidden by default) is shown; both go back as they were once the list has items again (the Buy tab, which refills it).
--   - The Recycler's preview panel (m_RecyclerStation, a StationWidget: the item's name and the resources it gives) and its two Recycle
--     buttons keep showing the item that was selected when the window opened, also with the list left empty. They are hidden (not collapsed:
--     the layout stays) while the list is empty and restored when it has items again; the game fills the preview for the item then selected.
-- RULE of this mod: valid(o) before every use of an object (a freed one crashes the game and pcall cannot catch it).
local U = {}

U.DELAY_MS = 100
U.RECYCLER_DATA = '/Script/DuneSandbox.RepairStationListEntryData'
U.VENDOR_STATIC_AT = 144 -- ShopItemGuiData: the pointer to the item's GameItemStaticData

local function call(f)
    local ok, v = pcall(f)
    if ok then return v end
    return nil
end

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local function addressOf(o)
    if not valid(o) then return nil end
    return call(function() return o:GetAddress() end)
end

-- The windows: the class of the window, how to find its list (returns the DuneListView, the object that keeps the selected item and that
-- property's name), and how to read an item's template and database id from a list item (o: staticAt, staticAtPointer).
local TARGETS = {
    { name = 'Recycler', window = 'W_RecyclerMenu_C',
      lists = function(w)
          local list = call(function() return w.m_ItemList end)
          if not valid(list) then return nil end
          return call(function() return list.m_ItemList end), list, 'm_LastSelectedItemData'
      end,
      static = function(o, state, data)
          if not state.offset then
              local class = call(function() return StaticFindObject(U.RECYCLER_DATA) end)
              if valid(class) then
                  call(function()
                      class:ForEachProperty(function(p)
                          if p:GetFName():ToString() == 'm_ItemStaticData' then state.offset = p:GetOffset_Internal() end
                      end)
                  end)
              end
              if not state.offset then return nil end
          end
          return o.staticAt(data:GetAddress() + state.offset)
      end,
      -- the list is left empty: the preview of the item that was selected and the buttons that would act on it are hidden
      whileEmpty = { m_RecyclerStation = 2, m_RecycleButton = 2, m_RecycleStackButton = 2 } },
    { name = 'vendor', window = 'W_VendingMachineWindow_C',
      lists = function(w) return call(function() return w.m_ShopListView end), w, 'm_CurrentSelectedItemData' end,
      static = function(o, _, data) return o.staticAtPointer(data:GetAddress() + U.VENDOR_STATIC_AT) end,
      -- the list is left empty: no Sell button with a price, the "no items" text instead
      whileEmpty = { m_BuySellButton = 1, m_NoItemsToSell = 4 } },
}

-- The list of a window is left empty: its widgets in target.whileEmpty (field -> visibility number: 0 Visible, 1 Collapsed, 2 Hidden,
-- 4 SelfHitTestInvisible) are set, `saved` keeps what they were; and back as they were when the list has items again.
local function whenEmpty(target, w, saved)
    for field, show in pairs(target.whileEmpty) do
        local widget = call(function() return w[field] end)
        if valid(widget) then
            local now = call(function() return widget:GetVisibility() end)
            if saved[field] == nil then saved[field] = now or 4 end
            if now ~= show then call(function() widget:SetVisibility(show) end) end
        end
    end
end

local function whenFilled(w, saved)
    for field, was in pairs(saved) do
        local widget = call(function() return w[field] end)
        if valid(widget) then call(function() widget:SetVisibility(was) end) end
    end
end

-- When the selected item was taken off the list: the first one left is selected, or, with none left, nothing.
local function fixSelection(wrapper, inner, holder, field, gone)
    local selected = call(function() return holder[field] end)
    local inList = call(function() return inner:BP_GetSelectedItem() end)
    local a, b = addressOf(selected), addressOf(inList)
    if not ((a and gone[a]) or (b and gone[b])) then return end
    if (call(function() return inner:GetNumItems() end) or 0) > 0 then
        call(function() wrapper:SelectFirstEntry() end)
    else
        call(function() inner:BP_ClearSelection() end)
        call(function() holder[field] = nil end)
    end
end

-- One look at one open window of a target. Returns how many favorites it took off its list.
local function look(o, target, state, w)
    local wrapper, holder, field = target.lists(w)
    local inner = valid(wrapper) and call(function() return wrapper.m_ListView end)
    if not (valid(inner) and valid(holder)) then return 0 end
    local items = call(function() return inner:GetListItems() end)
    if type(items) ~= 'table' then return 0 end
    local at = addressOf(w)
    local saved = at and state.emptied[at]
    if #items == 0 then
        if saved then whenEmpty(target, w, saved) end -- the game may show them again: they stay away while the list is empty
        return 0
    end
    if saved then -- the list has items again (another tab): the window as the game had it
        whenFilled(w, saved)
        state.emptied[at] = nil
    end
    local doomed, unread = {}, 0
    for _, wrapped in ipairs(items) do
        local data = call(function() return wrapped:get() end)
        if valid(data) then
            local static = target.static(o, state, data)
            if not static then
                unread = unread + 1
            elseif o.isFavorite(static.template, static.db) then
                doomed[#doomed + 1] = data
            end
        end
    end
    if unread == #items and not state.said then
        state.said = true
        o.log('favorites: the ' .. target.name .. ' window\'s item data could not be read, favorites stay listed there')
    end
    local removed, gone = 0, {}
    for _, data in ipairs(doomed) do
        local at = addressOf(data)
        if valid(data) and pcall(function() inner:RemoveItem(data) end) then
            removed = removed + 1
            if at then gone[at] = true end
        end
    end
    if removed > 0 then
        fixSelection(wrapper, inner, holder, field, gone)
        if at and (call(function() return inner:GetNumItems() end) or 1) == 0 then
            state.emptied[at] = state.emptied[at] or {}
            whenEmpty(target, w, state.emptied[at])
        end
    end
    return removed
end

-- o.isFavorite(template, db) -> true when the item (its template name and 8 raw database id bytes) is a favorite
-- o.staticAt(address), o.staticAtPointer(address) -> { template, db } of the GameItemStaticData at that address / behind the pointer stored
--   there, or nil
-- o.active() -> false while items cannot be read yet: the windows are not looked at
-- o.log(text)
-- One look at every open window (a closed one can linger, valid but hidden, until the game frees it: it is not touched). Returns how many
-- favorites it took off.
function U.pass(o, state)
    local removed = 0
    for _, target in ipairs(TARGETS) do
        state[target.name] = state[target.name] or { emptied = {} }
        local windows = call(function() return FindAllOf(target.window) end)
        for _, w in ipairs(type(windows) == 'table' and windows or {}) do
            if valid(w) and call(function() return w:IsVisible() end) == true then removed = removed + look(o, target, state[target.name], w) end
        end
    end
    return removed
end

function U.install(o)
    local state = {}
    LoopInGameThreadWithDelay(U.DELAY_MS, function()
        if not o.active() then return false end
        local ok, err = pcall(U.pass, o, state)
        if not ok and not state.failed then
            state.failed = true
            o.log('favorites: window list error: ' .. tostring(err))
        end
        return false
    end)
    return true
end

return U
