-- Storage Sorter: the "Favorite" line of the item tooltip and its key (the user, 2026-12-10). Under an item's tooltip the game lists
-- what can be done with it (X Drop Item, Split, L.Ctrl Compare...); this adds "Favorite" (with its key, Y by default), which reads "Unfavorite" for a favorite, and
-- pressing the key marks or unmarks the item under the mouse. What a favorite is and where it is kept: Scripts/favorites.lua.
--
-- How it works (all measured live on 2026-12-10, MODDING-NOTES "Item favorites"):
--   - The tooltip is one reused widget, W_InfoCard_C (InfoCardWidget). Its footer (m_FooterList, a WrapBox) holds one
--     W_InputActionView_C per line, rebuilt by InfoCardWidget:UpdateActionWidgets after the mouse moves to another item.
--   - Which item the mouse is on: InfoCardInputHandlerInventoryBase:OnHighlightedGameItemChanged(ItemEntityId) fires once per handler of
--     the window (the inventory, a storage's window, a vendor's) with the item's entity id, and 0 when the mouse leaves it.
--   - A line is made with the footer's own class (card.m_InputHintClass) and added to the footer; it is born collapsed, so it is shown
--     by hand. Its key is a picture of the key (/Game/Dune/GUI/Textures/Input/PCIcons/T_UI_InputPC<key>_D) like the game's own lines,
--     or the key's name as text when the game has no picture for it.
--   - The key is a UE4SS key bind (the game's own input is not used: a window in focus does not pass keys to the player controller).
--   - The item "under the mouse" is the last highlight (0 when the mouse leaves) whose window is still alive, with the tooltip showing.
--     Whatever stops a line or a press is logged once (a first live test says which guard it was).
-- RULE of this mod: valid(o) before every use of an object (a freed one crashes the game and pcall cannot catch it).
local U = {}

U.HIGHLIGHT = '/Script/DuneSandbox.InfoCardInputHandlerInventoryBase:OnHighlightedGameItemChanged'
U.UPDATE = '/Script/DuneSandbox.InfoCardWidget:UpdateActionWidgets'
U.TEXTURE = '/Game/Dune/GUI/Textures/Input/PCIcons/T_UI_InputPC%s_D'
U.LIBRARY = '/Script/UMG.Default__WidgetBlueprintLibrary'
U.STATICS = '/Script/Engine.Default__GameplayStatics'
U.DEBOUNCE_S = 0.25

-- ---- keys (pure) ------------------------------------------------------------------------------------------------------
-- The launcher's keybind setting stores Unreal key names (T, One, F7, SpaceBar, LeftShift...).
local PICTURE = { SpaceBar = 'Space', Tab = 'Tab', Enter = 'Enter', Escape = 'Escape', LeftShift = 'L_Shift', RightShift = 'R_Shift',
    LeftControl = 'L_Ctrl', LeftAlt = 'L_Alt', Left = 'ArrowLeft', Right = 'ArrowRight', Zero = '0', One = '1', Two = '2', Three = '3',
    Four = '4', Five = '5', Six = '6', Seven = '7', Eight = '8', Nine = '9' }
local BIND = { SpaceBar = 'SPACE', LeftShift = 'LEFT_SHIFT', RightShift = 'RIGHT_SHIFT', LeftControl = 'LEFT_CONTROL',
    RightControl = 'RIGHT_CONTROL', LeftAlt = 'LEFT_ALT', RightAlt = 'RIGHT_ALT', Tab = 'TAB', Enter = 'RETURN', Escape = 'ESCAPE',
    Insert = 'INS', Delete = 'DEL', Home = 'HOME', End = 'END', PageUp = 'PAGE_UP', PageDown = 'PAGE_DOWN', Left = 'LEFT_ARROW',
    Right = 'RIGHT_ARROW', Up = 'UP_ARROW', Down = 'DOWN_ARROW', Zero = 'ZERO', One = 'ONE', Two = 'TWO', Three = 'THREE', Four = 'FOUR',
    Five = 'FIVE', Six = 'SIX', Seven = 'SEVEN', Eight = 'EIGHT', Nine = 'NINE' }
local SHOWN = { SpaceBar = 'Space', LeftShift = 'L.Shift', RightShift = 'R.Shift', LeftControl = 'L.Ctrl', RightControl = 'R.Ctrl',
    LeftAlt = 'L.Alt', RightAlt = 'R.Alt', PageUp = 'Page Up', PageDown = 'Page Down', Zero = '0', One = '1', Two = '2', Three = '3',
    Four = '4', Five = '5', Six = '6', Seven = '7', Eight = '8', Nine = '9' }

-- UE4SS's name for an Unreal key name (a Key.<name> of the key binds), or nil for a key it has no name for here.
function U.bindName(key)
    if type(key) ~= 'string' then return nil end
    if BIND[key] then return BIND[key] end
    if key:match('^%u$') or key:match('^F%d%d?$') then return key end
    return nil
end

-- The name of the game's picture of the key (T_UI_InputPC<name>_D), or nil when it has none to look for.
function U.pictureName(key)
    if type(key) ~= 'string' then return nil end
    if PICTURE[key] then return PICTURE[key] end
    if key:match('^%u$') then return key end
    return nil
end

-- The key as a player reads it, for the line when there is no picture: SpaceBar -> Space, LeftControl -> L.Ctrl, F7 -> F7.
function U.keyText(key)
    if SHOWN[key] then return SHOWN[key] end
    return (tostring(key):gsub('(%l)(%u)', '%1 %2'))
end

-- ---- game side ---------------------------------------------------------------------------------------------------------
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

local function classOf(o) return call(function() return o:GetClass():GetFName():ToString() end) end

-- The window a handler belongs to: the nearest owner whose class is a Blueprint widget (W_Inventory_C, W_PlaceableCircuitInventory_C...).
local function windowOf(handler)
    local cur = handler
    for _ = 1, 12 do
        if not valid(cur) then return nil end
        local class = classOf(cur)
        if class and class:find('^W_') then return cur end
        cur = call(function() return cur:GetOuter() end)
    end
    return nil
end

-- Whether a widget is shown by its own visibility (Collapsed 1 and Hidden 2 are not).
local function shown(w)
    local v = call(function() return w:GetVisibility() end)
    return v ~= nil and v ~= 1 and v ~= 2
end

-- o.favorite(entityId) -> true / false, or nil when the item cannot be read (an offer in a shop is no item of the player's)
-- o.toggle(entityId) -> whether it is a favorite now, or nil when it cannot be read
-- o.key: the Unreal key name of the setting; o.log(text); o.pressed(): called on the game thread before a press is acted on (optional)
-- Returns false when the game's hooks could not be set (the tooltip then stays as the game makes it).
function U.install(o)
    local hover = { id = 0, window = nil } -- the item the mouse is on (entity id) and the window it is in
    local card = nil                       -- the tooltip the game's footer hook last gave us
    local made = nil                       -- the Favorite line made last, to change its text when the key is pressed
    local lastPress = -1
    local said = {}

    local function why(text) -- logged once per text
        if said[text] then return end
        said[text] = true
        o.log('favorites: ' .. text)
    end

    -- The entity id of the item under the mouse, or nil (and the reason, for the log): the last highlight, its window alive, the tooltip
    -- of the last footer showing. (A highlight left over by a window that closed is dropped by the game's 0, or by the window going.)
    local function hovered()
        if hover.id == 0 then return nil, nil end
        if not valid(hover.window) then return nil, 'the window of the item under the mouse is gone' end
        if not valid(card) then return nil, 'the tooltip is not known yet' end
        if not shown(card) then return nil, nil end
        return hover.id
    end

    -- The game's picture of the key, looked up each time: the game unloads and loads these pictures as its menus come and go, so one
    -- kept from an earlier look is a dead object by the next time the inventory is opened (live 2026-12-11: the line showed the picture
    -- once after the game loaded, then only the key as text "[Y]"). Not in memory (inside a storage window, say): loaded with LoadAsset. Not
    -- there at all: nil, and the key as text.
    local function picture()
        local name = U.pictureName(o.key)
        if not name then return nil end
        local path = string.format(U.TEXTURE, name)
        local full = path .. '.' .. path:match('[^/]+$')
        local texture = call(function() return StaticFindObject(full) end)
        if not valid(texture) then
            call(function() LoadAsset(full) end) -- the full object name: the package path alone loads nothing (live 2026-12-11)
            texture = call(function() return StaticFindObject(full) end)
        end
        if valid(texture) then return texture end
        return nil
    end

    local function labelText(fav) return fav and 'Unfavorite' or 'Favorite' end

    local function setLabel(view, text)
        call(function() view.m_LabelRight:SetText(FText(text)) end)
    end

    -- Whether `view` is one of the footer's children (the game clears the footer on most refreshes, but not necessarily on all).
    local function inFooter(footer, view)
        if not valid(view) then return false end
        local at = call(function() return view:GetAddress() end)
        for i = 0, (call(function() return footer:GetChildrenCount() end) or 0) - 1 do
            local child = call(function() return footer:GetChildAt(i) end)
            if valid(child) and call(function() return child:GetAddress() end) == at then return true end
        end
        return false
    end

    -- Adds the line to the card's footer; returns it, or nil and what failed.
    local function addLine(fav)
        local footer = call(function() return card.m_FooterList end)
        local cls = call(function() return card.m_InputHintClass end)
        local lib = call(function() return StaticFindObject(U.LIBRARY) end)
        local pc = call(function() return FindFirstOf('PlayerController') end)
        if not valid(footer) then return nil, 'the tooltip has no footer' end
        if not (valid(cls) and valid(lib) and valid(pc)) then return nil, 'the tooltip\'s line class could not be made' end
        if inFooter(footer, made) then
            setLabel(made, labelText(fav)) -- the footer was not cleared: the line is still there
            return made
        end
        local view = call(function() return lib:Create(pc, cls, pc) end)
        if not valid(view) then return nil, 'the line could not be created' end
        if not call(function() return footer:AddChildToWrapBox(view) end) then return nil, 'the line could not be added to the footer' end
        call(function() view.m_LabelPosition = 2 end)            -- the label on the right of the key, as the game's lines
        call(function() view.m_LabelLeft:SetVisibility(1) end)
        call(function() view.m_LabelRight:SetVisibility(3) end)
        setLabel(view, labelText(fav))
        local tex = picture()
        if tex then
            call(function() view.m_KeyIcon:SetBrushFromTexture(tex, false) end)
            call(function() view.m_KeyIcon:SetVisibility(4) end)
            -- a new line has a second key picture (for key pairs) Hidden, which still takes its room: the gap between the key and the
            -- word. The game's own lines have it Collapsed (read live 2026-12-10).
            call(function() view.m_KeyIcon2:SetVisibility(1) end)
            call(function() view.m_KeyVisualSwitcher:SetActiveWidgetIndex(1) end)
        else
            call(function() view.m_KeyName:SetText(FText(U.keyText(o.key))) end)
            call(function() view.m_KeyVisualSwitcher:SetActiveWidgetIndex(0) end)
        end
        call(function() view:SetVisibility(3) end)
        return view
    end

    local function onHighlight(self, id)
        local handler = call(function() return self:get() end)
        local value = call(function() return id:get() end)
        local entity = value and call(function() return value.m_Id end)
        hover.id = math.type(entity) == 'integer' and entity or 0
        hover.window = hover.id ~= 0 and windowOf(handler) or nil
        if hover.id ~= 0 and not hover.window then why('the window of a highlighted item was not found') end
    end

    local function onUpdate(self)
        local c = call(function() return self:get() end)
        if not valid(c) then return end
        card = c
        local id, reason = hovered()
        if reason then why(reason) end
        if not id then return end
        local fav = o.favorite(id)
        if fav == nil then return end -- not an item of the player's (an offer in a shop, say): no line
        local view, failed = addLine(fav)
        if not view then why(failed) end
        made = view
    end

    -- The key: marks or unmarks the item under the mouse, unless a text box has the keyboard.
    local function typing()
        for _, class in ipairs({ 'EditableTextBox', 'EditableText' }) do
            for _, box in ipairs(call(function() return FindAllOf(class) end) or {}) do
                if valid(box) and call(function() return box:HasKeyboardFocus() end) == true then return true end
            end
        end
        return false
    end

    -- Wall time in seconds (os.clock is CPU time here: a debounce counted in it would last seconds). Frame resolution is plenty.
    local function clock()
        local statics = call(function() return StaticFindObject(U.STATICS) end)
        local pc = call(function() return FindFirstOf('PlayerController') end)
        local t = valid(statics) and valid(pc) and call(function() return statics:GetRealTimeSeconds(pc) end)
        return type(t) == 'number' and t or os.time()
    end

    local function press()
        local now = clock()
        if lastPress >= 0 and now - lastPress < U.DEBOUNCE_S then return end
        local id, reason = hovered()
        if reason then why(reason) end
        if not id or typing() then return end
        lastPress = now
        local fav = o.toggle(id)
        if fav == nil then
            why('the item under the mouse could not be read')
            return
        end
        if valid(made) then setLabel(made, labelText(fav)) end
    end

    local ok1, e1 = pcall(RegisterHook, U.HIGHLIGHT, function() end, function(self, id)
        local ok, err = pcall(onHighlight, self, id)
        if not ok then o.log('favorite highlight error: ' .. tostring(err)) end
    end)
    local ok2, e2 = pcall(RegisterHook, U.UPDATE, function() end, function(self)
        local ok, err = pcall(onUpdate, self)
        if not ok then o.log('favorite line error: ' .. tostring(err)) end
    end)
    if not (ok1 and ok2) then
        o.log('favorites: the game\'s tooltip could not be hooked (' .. tostring(ok1 and e2 or e1) .. ')')
        return false
    end
    local bind = U.bindName(o.key)
    if not (bind and Key and Key[bind]) then
        o.log('favorites: the key "' .. tostring(o.key) .. '" is not one this mod can bind; set another one in Mod Settings')
        return true -- the line still shows; the key does nothing
    end
    RegisterKeyBind(Key[bind], function()
        ExecuteInGameThread(function()
            local ok, err = pcall(press)
            if not ok then o.log('favorite key error: ' .. tostring(err)) end
        end)
    end)
    return true
end

return U
