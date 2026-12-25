-- Landsraad Hotline: the window that asks whom to call, a grid of icons with a name under each; one click picks (the user, 2026-12-25).
-- It is the game's own dialog (W_MetaDialog_C, the one of the amount box and of the travel question), so the mouse cursor, Escape and the
-- background are the game's:
--   - DuneHUDBase:ShowUIWindow(43 = EWindowWidgets::MetaDialog, a MetaDialogWidgetData) opens it. Its `m_MetaDialogData` holds the
--     titles, the messages and the buttons. NEVER open it with an empty `m_MessagesArray`: the game shows the first of them without
--     looking whether there is one, and crashes (live 2026-12-25). `m_Message` is not shown; it is how our dialog is told from any other.
--   - Once it is up, the grid goes into the box that scrolls its message. A tile is the game's icon button (W_IconButton_C) over a text.
--   - The button takes its picture only once it is in the open window: as it goes in, it paints itself with its own, empty picture (white
--     squares, live 2026-12-25).
--   - The game makes ONE such window and shows it again for every question of its own: what is put into it stays there. So the grid is taken
--     out as soon as our dialog is gone (live 2026-12-25: one grid more at every opening).
--   - Every button of the game reports a click through ButtonWidget:HandleClicked: a hook there compares the button's address with the
--     tiles'. The dialog is closed after the click is done with, never within it.
-- One grid at a time. No object is kept between ticks: the dialog is the HUD's active window, looked up each time, and the grid is found by
-- its path.
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes the game, and pcall
-- cannot catch that).
local G = {}

G.DIALOG = 'W_MetaDialog_C'
G.BUTTON = '/Game/Dune/GUI/Widgets/Components/Button/W_IconButton.W_IconButton_C'
G.CLICKED = '/Script/DuneSandbox.ButtonWidget:HandleClicked'
local DATA = '/Script/DuneSandbox.MetaDialogWidgetData'
local LIBRARY = '/Script/UMG.Default__WidgetBlueprintLibrary'
local META_DIALOG = 43           -- EWindowWidgets::MetaDialog (LootContainer is 41, as in the Storage Sorter)
local OVERRIDE = 3               -- EMetaDialogWidth::Override: as wide as m_WidthOverride
local CANCEL_ONLY = 4            -- m_ButtonEnableFlags: a bit per EMetaDialogButtonId (confirm 1, extra 2, cancel 4); picking is the only answer
local CENTER = 2                 -- HAlign_Center
local OPEN_TIMEOUT_S = 3         -- a dialog not up by then does not come

local WIDTH = 672                -- px, every group's: its columns share it, so the groups line up at both sides
local TILE = { height = 100, icon = 72 } -- px
local MAX_HEIGHT = 1000          -- px, of 1080 on the screen: the dialog's own limit (800) would make five rows and the vendors scroll
local MARGIN = 80                -- px, the dialog's own on both sides together
local NAME_SIZE, HEADING_SIZE = 13, 16
local GOLD = { R = 0.5333, r = 0.5333, G = 0.3185, g = 0.3185, B = 0.107, b = 0.107, A = 1, a = 1 } -- the game's own text gold, #c1995c
    -- (BP_TextStyle_BodyDefault; its Landsraad board uses it too). UE4SS reads the lowercase r of a table only

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o) return o ~= nil and call(function() return o:IsValid() end) == true end
local function find(path)
    local o = call(function() return StaticFindObject(path) end)
    return valid(o) and o or nil
end
local function asset(path)
    local o = call(function() local a = LoadAsset(path) return a end) -- LoadAsset gives two values: the first is the object
    return valid(o) and o or find(path)
end

-- What the game must have for this to work: true, or false and what is missing.
function G.check()
    for _, path in ipairs({ DATA, LIBRARY, G.CLICKED }) do
        if not find(path) then return false, 'the game has no ' .. path end
    end
    return true
end

local function player() -- the controller and its HUD
    local pc = call(function() return FindFirstOf('DunePlayerController') end)
    local hud = valid(pc) and call(function() return pc.MyHUD end)
    if valid(hud) then return pc, hud end
end

-- ---- the grid under way ---------------------------------------------------------------------------------------------
local inside = nil -- the path of the grid that is in the game's window; it outlives `up`
local up = nil -- { hint, groups, at, tiles (a button's address -> its item's id; nil until the grid is in), picked }

-- Our dialog, when it is the active window.
local function dialog()
    local _, hud = player()
    local w = hud and call(function() return hud:GetActiveWindow() end)
    if not valid(w) or call(function() return w:GetClass():GetFName():ToString() end) ~= G.DIALOG then return nil end
    if call(function() return w.m_MetaDialogData.m_Message:ToString() end) ~= up.hint then return nil end
    return w
end

local function takeOut()
    if not inside then return end
    local root = find(inside)
    inside = nil
    if root then root:RemoveFromParent() end
end

local function close()
    local w = dialog()
    if w then w:HandleCancelButtonClickedEvent() end
end

-- Opens the dialog. o.title; o.hint, the line under it; o.groups = { { heading (or nil), columns, items = { { id, name, icon (a texture's path) } } } }.
-- True, or nil and a reason.
function G.open(o)
    local pc, hud = player()
    local class = find(DATA)
    local data = hud and class and call(function() return StaticConstructObject(class, hud) end)
    if not valid(data) then return nil, 'the window\'s data could not be made' end
    local ok, err = pcall(function()
        data.m_TetherSource = pc.Pawn
        local d = data.m_MetaDialogData
        d.m_TitlesArray[1] = FText(o.title)
        d.m_MessagesArray[1] = FText(o.hint)
        d.m_Message = FText(o.hint)
        d.m_ButtonEnableFlags = CANCEL_ONLY
        d.m_CancelText = FText('Close')
        d.m_Width = OVERRIDE
        d.m_WidthOverride = WIDTH + MARGIN
    end)
    if not ok then return nil, 'the window\'s data could not be written: ' .. tostring(err) end
    if call(function() return #data.m_MetaDialogData.m_MessagesArray end) ~= 1 then return nil, 'the window\'s message could not be written' end
    if call(function() return hud:ShowUIWindow(META_DIALOG, data) end) ~= true then return nil, 'the game did not open the window' end
    up = { hint = o.hint, groups = o.groups, at = os.clock() }
    return true
end

-- Puts the grid into the dialog `w`. Everything is made first and added last: a grid that fails leaves the dialog as it was.
local function fill(w)
    local pc = player()
    local tree, scroll, title, frame = w.WidgetTree, w.m_GenericContentScrollBox, w.m_DialogTitle, w.m_DialogueSizeBox
    local library, button = find(LIBRARY), asset(G.BUTTON)
    assert(valid(tree) and valid(scroll) and valid(title) and valid(frame), 'the dialog has changed')
    assert(library and button, 'the game\'s icon button could not be loaded')
    -- The title's font: the message's text is of another kind (CommonRichTextBlock) without one. A field that is not there reads as an empty
    -- stand-in, and writing that to a text's Font crashes the game (live 2026-12-25), so the font is proved by its size first.
    local font = title.Font
    assert(type(font.Size) == 'number', 'the dialog\'s title has no font')
    local function node(kind)
        local n = StaticConstructObject(find('/Script/UMG.' .. kind), tree)
        assert(valid(n), 'no ' .. kind)
        return n
    end
    local function text(s, size)
        local t = node('TextBlock')
        t.Font = font
        t.Font.Size = size
        t:SetFont(t.Font)
        t:SetText(FText(s))
        local color = t.ColorAndOpacity
        for _, k in ipairs({ 'R', 'G', 'B', 'A' }) do color.SpecifiedColor[k] = GOLD[k] end
        color.ColorUseRule = 0 -- the specified one
        t:SetColorAndOpacity(color)
        return t
    end
    local tiles, pictures, root = {}, {}, node('VerticalBox')
    for _, group in ipairs(up.groups) do
        if group.heading then
            local slot = root:AddChildToVerticalBox(text(group.heading, HEADING_SIZE))
            slot:SetHorizontalAlignment(CENTER)
            slot:SetPadding({ Left = 0, Top = 12, Right = 0, Bottom = 8 })
        end
        local grid = node('UniformGridPanel')
        grid:SetMinDesiredSlotWidth(WIDTH // group.columns)
        grid:SetMinDesiredSlotHeight(TILE.height)
        for i, item in ipairs(group.items) do
            local b = library:Create(pc, button, pc)
            assert(valid(b), 'the game\'s icon button could not be made')
            local picture = asset(item.icon)
            if picture then pictures[#pictures + 1] = { button = b, picture = picture } end -- without its picture a tile still has its name
            local size, tile = node('SizeBox'), node('VerticalBox')
            size:SetWidthOverride(TILE.icon)
            size:SetHeightOverride(TILE.icon)
            size:AddChild(b)
            tile:AddChildToVerticalBox(size):SetHorizontalAlignment(CENTER)
            tile:AddChildToVerticalBox(text(item.name, NAME_SIZE)):SetHorizontalAlignment(CENTER)
            grid:AddChildToUniformGrid(tile, (i - 1) // group.columns, (i - 1) % group.columns):SetHorizontalAlignment(CENTER)
            tiles[b:GetAddress()] = item.id
        end
        root:AddChildToVerticalBox(grid):SetHorizontalAlignment(CENTER)
    end
    local path = root:GetFullName():match('^%S+ (.+)$')
    assert(find(path), 'the grid could not be found again to take it out')
    inside = path
    assert(valid(scroll:AddChild(root)), 'the grid could not be added')
    frame:SetMaxDesiredHeight(MAX_HEIGHT) -- the game sets its own again at every opening
    for _, p in ipairs(pictures) do
        local icon = p.button.m_Icon
        if valid(icon) then
            icon:SetBrushFromTexture(p.picture, true) -- true: as big as the picture is
            icon:SetColorAndOpacity(GOLD)
        end
    end
    return tiles
end

-- Every tick. Nothing while a grid is up or none is asked for; then once true and the id picked (nil: closed without one), or false and what
-- went wrong.
function G.step()
    if not up then
        takeOut()
        return nil
    end
    local w = dialog()
    if up.tiles then
        if w then return nil end
        takeOut()
        local picked = up.picked
        up = nil
        return true, picked
    end
    if not w then
        if os.clock() - up.at < OPEN_TIMEOUT_S then return nil end
        up = nil
        return false, 'the window did not come up'
    end
    local ok, tiles = pcall(fill, w)
    if ok then
        up.tiles = tiles
        return nil
    end
    close()
    up = nil
    return false, tostring(tiles)
end

function G.isOpen() return up ~= nil end

-- The world unloads. The window may outlive it: the grid is taken out at the first tick of the next one.
function G.forget() up = nil end

-- To be called once, at start.
function G.listen()
    RegisterHook(G.CLICKED, function(self)
        if not (up and up.tiles) or up.picked then return end
        local b = call(function() return self:get() end)
        local id = valid(b) and up.tiles[b:GetAddress()]
        if not id then return end
        up.picked = id
        ExecuteInGameThread(function() if up then close() end end)
    end)
end

return G
