-- Storage Sorter: the Storage Terminal's search box (the user, 2026-12-06: "try the real search bar"). The game's own
-- search box (W_TextInputSearchBar, the widget of its item lists) is made when the terminal's window is seen without
-- one and put in the header of the window's list, under the title ("Storage Terminal 4,163"), right before the items
-- (the user's pick of the place). What is typed in it is read at every tick; Scripts/terminal.lua then gathers only the
-- matches. Verified live on 2026-12-06 (MODDING-NOTES, "A search box in a window"):
--   - the window's storage tab is W_PlaceableCircuitInventory_C, its m_Placeable the terminal's actor; the list is its
--     m_ContainerView, whose m_GridView has the title row and a hidden scroll arrow in HeaderVBox (the arrow keeps room
--     above the items: collapsed here, so the box takes its place and sits right under the title);
--   - the box's class is a Blueprint that must be loaded (LoadAsset); WidgetBlueprintLibrary:Create makes it;
--   - typing in it works with the mouse over an item (no hotkey is taken), and its X button empties it.
-- Nothing is kept between ticks but the windows that could not get a box: the window is looked up again every time
-- (FindAllOf takes 0.3 ms), so the box of a closed window is never read, and one already in the header is found, never
-- made again. RULE of this mod: valid(o) before every use of an object (a freed one crashes the game).
local B = {}

B.CLASS = '/Game/Dune/GUI/Widgets/Components/W_TextInputSearchBar.W_TextInputSearchBar_C'
B.BAR = 'W_TextInputSearchBar_C'           -- the box's class name
B.TAB = 'W_PlaceableCircuitInventory_C'    -- a placeable's storage tab, in its window
B.ARROW = 'W_ScrollArrow_C'                -- the scroll arrow in the list's header
B.HINT = 'Search items'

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

local function pathOf(o) return call(function() return o:GetFullName():match('^%S+ (.+)$') end) end
local function classOf(o) return call(function() return o:GetClass():GetFName():ToString() end) end

-- The state: the windows that could not get a box (their tab's path), so they are not tried again every tick.
function B.new() return { failed = {} } end

-- The visible storage tab showing the placeable at `path`, or nil.
local function tabOf(path)
    for _, tab in ipairs(call(function() return FindAllOf(B.TAB) end) or {}) do
        if valid(tab) and call(function() return tab:IsVisible() end) == true then
            local placeable = call(function() return tab.m_Placeable end)
            if valid(placeable) and pathOf(placeable) == path then return tab end
        end
    end
    return nil
end

-- The header box of the tab's list (title row, scroll arrow), or nil.
local function headerOf(tab)
    local view = call(function() return tab.m_ContainerView end)
    local list = valid(view) and call(function() return view.m_GridView end)
    local box = valid(list) and call(function() return list.HeaderVBox end)
    if valid(box) then return box end
    return nil
end

local function each(box, f)
    local n = call(function() return box:GetChildrenCount() end) or 0
    for i = 0, n - 1 do
        local c = call(function() return box:GetChildAt(i) end)
        if valid(c) then f(c) end
    end
end

local function barIn(box)
    local found
    each(box, function(c) if not found and classOf(c) == B.BAR then found = c end end)
    return found
end

-- Makes the box and puts it last in the header, under the title row. Returns it, or nil and why not.
local function make(box)
    local cls = call(function() return LoadAsset(B.CLASS) end)
    if not valid(cls) then cls = call(function() return StaticFindObject(B.CLASS) end) end
    local lib = call(function() return StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary') end)
    local pc = call(function() return FindFirstOf('PlayerController') end)
    if not (valid(cls) and valid(lib) and valid(pc)) then return nil, 'the game\'s search box could not be loaded' end
    local bar = call(function() return lib:Create(pc, cls, pc) end)
    if not valid(bar) then return nil, 'the game\'s search box could not be made' end
    call(function() bar:SetInputFieldHintText(FText(B.HINT)) end)
    call(function() bar:SetInputFieldText(FText('')) end)
    local slot = call(function() return box:AddChildToVerticalBox(bar) end)
    if not valid(slot) then return nil, 'the search box could not be added to the window' end
    call(function() slot:SetHorizontalAlignment(0) end)                                   -- the header's width
    call(function() slot:SetPadding({ Left = 0, Top = 4, Right = 0, Bottom = 8 }) end)
    each(box, function(c) if classOf(c) == B.ARROW then call(function() c:SetVisibility(1) end) end end) -- collapsed
    return bar
end

-- What is typed in the search box of the window showing the placeable at `path` (its box is made if the window has none
-- yet): the text ('' for none), or nil when there is no box to read just now (no window yet, its tab hidden). A second
-- value says why a window could not get a box (once for that window, then nil: it is not tried again).
function B.query(st, path)
    local tab = tabOf(path)
    if not tab then return nil end
    local key = pathOf(tab) or path
    if st.failed[key] then return nil end
    local box = headerOf(tab)
    local bar, why
    if box then
        bar = barIn(box)
        if not bar then bar, why = make(box) end
    else
        why = 'the window\'s list has no header to put it in (has the game changed?)'
    end
    if not bar then
        st.failed[key] = true
        return nil, why
    end
    return call(function() return bar:GetInputFieldText():ToString() end)
end

-- The text box inside the search box of the window showing the placeable at `path`, or nil.
local function fieldOf(path)
    local tab = tabOf(path)
    local box = tab and headerOf(tab)
    local bar = box and barIn(box)
    local input = bar and call(function() return bar.m_TextInputField end)
    local field = valid(input) and call(function() return input.m_TextInputField end)
    if valid(field) then return field end
    return nil
end

-- Whether the user is typing in it (it has the keyboard).
function B.hasFocus(path)
    local field = fieldOf(path)
    return field ~= nil and call(function() return field:HasKeyboardFocus() end) == true
end

-- Gives the keyboard back to the box if it has lost it (the list changed under it). True if it had to.
function B.focus(path)
    local field = fieldOf(path)
    if not field or call(function() return field:HasKeyboardFocus() end) == true then return false end
    return call(function() field:SetKeyboardFocus() return true end) == true
end

return B
