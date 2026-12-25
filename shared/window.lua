-- Window 1.1 (dune-mods). The canonical copy is shared/window.lua; WiseCore carries it in Scripts/shared and a mod loads it with
-- dofile(NativeSharedFolder() .. '/window.lua'). A window of our own to pick from or to read: icons in a grid with a name under each, a list
-- of wide buttons, or rows of text. One click picks and closes it. The Landsraad Hotline (whom to call), Portals (where to go), the Elevator
-- (the car's floor), the Storage Sorter (its look, its report) and the ATM (its model) use it.
-- It is the game's own dialog (W_MetaDialog_C, the one of the amount box and of the travel question), so the mouse cursor, Escape and the
-- background are the game's:
--   - DuneHUDBase:ShowUIWindow(43 = EWindowWidgets::MetaDialog, a MetaDialogWidgetData) opens it. Its `m_MetaDialogData` holds the
--     titles, the messages and the buttons. NEVER open it with an empty `m_MessagesArray`: the game shows the first of them without
--     looking whether there is one, and crashes (live 2026-12-25). `m_Message` is not shown; it is how our dialog is told from any other.
--   - Once it is up, the content goes into the box that scrolls its message. A tile is the game's icon button (W_IconButton_C) over a text;
--     a wide button is its text button (W_StandardButton_C).
--   - An icon button takes its picture only once it is in the open window: as it goes in, it paints itself with its own, empty picture (white
--     squares, live 2026-12-25).
--   - A mod's own pictures are PNG files, read as the window shows (KismetRenderingLibrary:ImportFileAsTexture2D): a few in every frame, since
--     the Storage Sorter has 130 of them. (12 every 250 ms took it some three seconds, most of it waiting: the user, 2026-12-25.) The tile's
--     picture keeps its texture alive; the game frees it after the content is taken out.
--   - The game makes ONE such window and shows it again for every question of its own: what is put into it stays there. So the content is taken
--     out as soon as our dialog is gone (live 2026-12-25: one grid more at every opening).
--   - Every button of the game reports a click through ButtonWidget:HandleClicked: a hook there compares the button's address with
--     ours. The dialog is closed after the click is done with, never within it.
-- One window at a time. No object is kept between ticks: the dialog is the HUD's active window, looked up each time, and the content is found
-- by its path.
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes the game, and pcall
-- cannot catch that). Check every field and function used here against the exe before the first try in game (tools/exe_class.py).
local W = {}

W.DIALOG = 'W_MetaDialog_C'
local BUTTONS = '/Game/Dune/GUI/Widgets/Components/Button/'
W.ICON_BUTTON = BUTTONS .. 'W_IconButton.W_IconButton_C'
W.TEXT_BUTTON = BUTTONS .. 'W_StandardButton.W_StandardButton_C'
W.CLICKED = '/Script/DuneSandbox.ButtonWidget:HandleClicked'
local DATA = '/Script/DuneSandbox.MetaDialogWidgetData'
local LIBRARY = '/Script/UMG.Default__WidgetBlueprintLibrary'
local RENDERING = '/Script/Engine.Default__KismetRenderingLibrary'
local META_DIALOG = 43           -- EWindowWidgets::MetaDialog (LootContainer is 41, as in the Storage Sorter)
local OVERRIDE = 3               -- EMetaDialogWidth::Override: as wide as m_WidthOverride
local CANCEL_ONLY = 4            -- m_ButtonEnableFlags: a bit per EMetaDialogButtonId (confirm 1, extra 2, cancel 4); picking is the only answer
local CENTER = 2                 -- HAlign_Center; ETextJustify::Center is 1
local FILL = { Value = 1, SizeRule = 1 } -- ESlateSizeRule::Fill
local ELLIPSIS = 1               -- ETextOverflowPolicy::Ellipsis
local STEP_MS = 250
local FILES, FILES_MS = 6, 10     -- picture files read at once, and the ms until the next ones: about a frame, so the game goes on in between
local OPEN_TIMEOUT_S = 3         -- a dialog not up by then does not come

local WIDTH = 672                -- px, the content's when none is given: a grid's columns share it, so the groups line up at both sides
local TILE = { height = 100, icon = 72 } -- px, a grid's when none is given
local MAX_HEIGHT = 1000          -- px, of 1080 on the screen: the dialog's own limit (800) would make the Hotline's five rows and its vendors scroll
local MARGIN = 80                -- px, the dialog's own on both sides together
local BUTTON_HEIGHT, GAP = 48, 3 -- px; the gap is above and below a button or a row
local NAME_SIZE, ROW_SIZE, HEADING_SIZE = 13, 15, 16
local GOLD = { R = 0.5333, r = 0.5333, G = 0.3185, g = 0.3185, B = 0.107, b = 0.107, A = 1, a = 1 } -- the game's own text gold, #c1995c
    -- (BP_TextStyle_BodyDefault; its Landsraad board uses it too). UE4SS reads the lowercase r of a table only
local WHITE = { R = 1, r = 1, G = 1, g = 1, B = 1, b = 1, A = 1, a = 1 } -- a picture as it is
local CLEAR = { R = 1, r = 1, G = 1, g = 1, B = 1, b = 1, A = 0, a = 0 } -- nothing to see until its file is read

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

local function pathOf(o) return o:GetFullName():match('^%S+ (.+)$') end

local function player() -- the controller and its HUD
    local pc = call(function() return FindFirstOf('DunePlayerController') end)
    local hud = valid(pc) and call(function() return pc.MyHUD end)
    if valid(hud) then return pc, hud end
end

-- ---- the window under way ---------------------------------------------------------------------------------------------
local off = 'it was not started' -- why it cannot open; nil once W.start has found all it needs
local inside = nil -- the path of the content that is in the game's window; it outlives `up`
local up = nil -- W.open's o, with: at; clicks (a button's address -> its id; nil until the content is in); picked
local say = nil -- the mod's log
local told = {} -- the errors said already

-- Our dialog, when it is the active window.
local function dialog()
    local _, hud = player()
    local w = hud and call(function() return hud:GetActiveWindow() end)
    if not valid(w) or call(function() return w:GetClass():GetFName():ToString() end) ~= W.DIALOG then return nil end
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

-- Opens the window. o.title; o.hint, the line under it (never empty); o.width in px (or nil); o.groups, one under the other, each with a
-- heading or none and one of these:
--   items = { { id, name, icon (the path of a texture of the game) or file (a PNG's path on the disk) } }, columns: a grid of icons. A name may
--       have line breaks; one longer than its tile goes on in the next line. icon and height are the px of a picture and of a whole tile (or
--       nil); fullColor shows the pictures as they are, not in the game's gold
--   buttons = { { id, text } }: a list of wide buttons
--   rows = { { left, right } }: lines to read, one text at each side
-- o.onPick(id) runs once the window is gone after a click on an icon or a button; closed without one, nothing runs. o.onFail(why) runs when
-- the window does not come up or cannot be filled. True, or nil and a reason. While one of ours is open (a key pressed twice) it does nothing.
function W.open(o)
    assert(o.hint ~= '', 'a window needs a line under its title')
    if off then return nil, off end
    if up then return true end
    local pc, hud = player()
    if hud and valid(call(function() return hud:GetActiveWindow() end)) then return nil, 'another window is open' end
    local class = find(DATA)
    if not find(LIBRARY) then return nil, 'the game has no ' .. LIBRARY end
    local data = hud and class and call(function() return StaticConstructObject(class, hud) end)
    if not valid(data) then return nil, 'the window\'s data could not be made' end
    local width = o.width or WIDTH
    local ok, err = pcall(function()
        data.m_TetherSource = pc.Pawn
        local d = data.m_MetaDialogData
        d.m_TitlesArray[1] = FText(o.title)
        d.m_MessagesArray[1] = FText(o.hint)
        d.m_Message = FText(o.hint)
        d.m_ButtonEnableFlags = CANCEL_ONLY
        d.m_CancelText = FText('Close')
        d.m_Width = OVERRIDE
        d.m_WidthOverride = width + MARGIN
    end)
    if not ok then return nil, 'the window\'s data could not be written: ' .. tostring(err) end
    if call(function() return #data.m_MetaDialogData.m_MessagesArray end) ~= 1 then return nil, 'the window\'s message could not be written' end
    if call(function() return hud:ShowUIWindow(META_DIALOG, data) end) ~= true then return nil, 'the game did not open the window' end
    up = { hint = o.hint, width = width, groups = o.groups, onPick = o.onPick, onFail = o.onFail, at = os.clock() }
    return true
end

-- Puts the content into the dialog `w`. Everything is made first and added last: content that fails leaves the dialog as it was.
local function fill(w)
    local pc = player()
    local tree, scroll, title, frame = w.WidgetTree, w.m_GenericContentScrollBox, w.m_DialogTitle, w.m_DialogueSizeBox
    local library = find(LIBRARY)
    assert(valid(tree) and valid(scroll) and valid(title) and valid(frame) and library, 'the dialog has changed')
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
    local function sized(child, width, height)
        local size = node('SizeBox')
        if width then size:SetWidthOverride(width) end
        if height then size:SetHeightOverride(height) end
        size:AddChild(child)
        return size
    end
    local clicks, pictures, files, root = {}, {}, {}, node('VerticalBox')
    local function button(path, id)
        local class = asset(path)
        assert(class, 'the game\'s button could not be loaded')
        local b = library:Create(pc, class, pc)
        assert(valid(b), 'the game\'s button could not be made')
        clicks[b:GetAddress()] = id
        return b
    end
    local function tiles(group)
        local grid = node('UniformGridPanel')
        local wide = up.width // group.columns
        grid:SetMinDesiredSlotWidth(wide)
        grid:SetMinDesiredSlotHeight(group.height or TILE.height)
        local side = group.icon or TILE.icon
        for i, item in ipairs(group.items) do
            local b, tile, name = button(W.ICON_BUTTON, item.id), node('VerticalBox'), text(item.name, NAME_SIZE)
            local picture, color = item.icon and asset(item.icon), group.fullColor and WHITE or GOLD
            if picture then pictures[#pictures + 1] = { button = b, picture = picture, color = color } end -- without it a tile still has its name
            if item.file then files[#files + 1] = { button = b, file = item.file, color = color } end
            name:SetJustification(1)
            name.WrapTextAt = wide - 8
            tile:AddChildToVerticalBox(sized(b, side, side)):SetHorizontalAlignment(CENTER)
            tile:AddChildToVerticalBox(name):SetHorizontalAlignment(CENTER)
            grid:AddChildToUniformGrid(tile, (i - 1) // group.columns, (i - 1) % group.columns):SetHorizontalAlignment(CENTER)
        end
        return grid
    end
    local function list(lines, make) -- one under the other, as wide as the window's content
        local column = node('VerticalBox')
        for _, line in ipairs(lines) do
            column:AddChildToVerticalBox(make(line)):SetPadding({ Left = 0, Top = GAP, Right = 0, Bottom = GAP })
        end
        return sized(column, up.width)
    end
    local function wide(line)
        local b = button(W.TEXT_BUTTON, line.id)
        b:SetText(FText(line.text))
        return sized(b, nil, BUTTON_HEIGHT)
    end
    local function row(line)
        local r, left = node('HorizontalBox'), text(line[1], ROW_SIZE)
        left:SetTextOverflowPolicy(ELLIPSIS) -- a long name ends in dots before the text at the right
        r:AddChildToHorizontalBox(left):SetSize(FILL)
        r:AddChildToHorizontalBox(text(line[2], ROW_SIZE))
        return r
    end
    for _, group in ipairs(up.groups) do
        if group.heading then
            local slot = root:AddChildToVerticalBox(text(group.heading, HEADING_SIZE))
            slot:SetHorizontalAlignment(CENTER)
            slot:SetPadding({ Left = 0, Top = 12, Right = 0, Bottom = 8 })
        end
        local content = group.items and tiles(group) or group.buttons and list(group.buttons, wide) or list(group.rows, row)
        root:AddChildToVerticalBox(content):SetHorizontalAlignment(CENTER)
    end
    local path = pathOf(root)
    assert(find(path), 'the content could not be found again to take it out')
    inside = path
    assert(valid(scroll:AddChild(root)), 'the content could not be added')
    frame:SetMaxDesiredHeight(MAX_HEIGHT) -- the game sets its own again at every opening
    for _, p in ipairs(pictures) do
        local icon = p.button.m_Icon
        if valid(icon) then
            icon:SetBrushFromTexture(p.picture, true) -- true: as big as the picture is, or as its tile lets it be
            icon:SetColorAndOpacity(p.color)
        end
    end
    for _, p in ipairs(files) do
        local icon = p.button.m_Icon
        if valid(icon) then icon:SetColorAndOpacity(CLEAR) end
        p.button = pathOf(p.button)
    end
    return clicks, files
end

-- Runs f; an error is said once.
local function try(f, ...)
    local ok, err = pcall(f, ...)
    if ok or told[tostring(err)] then return end
    told[tostring(err)] = true
    say('window error: ' .. tostring(err))
end

-- One picture file into its tile. One that cannot be read leaves its tile with the name.
local function readFile(p)
    local b, library = find(p.button), find(RENDERING)
    local icon = b and b.m_Icon
    if not (valid(icon) and library) then return end
    local texture = library:ImportFileAsTexture2D(b, p.file)
    if not valid(texture) then error('no picture in ' .. p.file, 0) end
    icon:SetBrushFromTexture(texture, true)
    icon:SetColorAndOpacity(p.color)
end

-- Reads `files` ({ button (its path), file, color }) from the i-th on, for as long as `window` is the one that is up.
local function readFiles(window, files, i)
    if up ~= window then return end
    for n = i, math.min(i + FILES - 1, #files) do try(readFile, files[n]) end
    if i + FILES <= #files then ExecuteInGameThreadWithDelay(FILES_MS, function() readFiles(window, files, i + FILES) end) end
end

local function fail(why)
    local onFail = up.onFail
    up = nil
    onFail(why)
end

-- Every STEP_MS: fills the dialog once it is up, and takes the content out once it is gone.
local function step()
    if not up then return takeOut() end
    local w = dialog()
    if up.clicks then
        if w then return end
        takeOut()
        local picked, onPick = up.picked, up.onPick
        up = nil
        if picked ~= nil then onPick(picked) end
        return
    end
    if not w then
        if os.clock() - up.at >= OPEN_TIMEOUT_S then fail('the window did not come up') end
        return
    end
    local ok, result, files = pcall(fill, w)
    if ok then
        up.clicks = result
        return readFiles(up, files, 1)
    end
    close()
    fail(tostring(result))
end

function W.isOpen() return up ~= nil end

-- To be called once, when the mod starts. True, or false and what the game does not have (nothing is started then, and W.open says the same).
function W.start(log)
    -- (the library's object is looked for when the window opens: the game may not have made those yet when the mods load, as the Storage
    -- Sorter found out on 2026-12-22)
    for _, path in ipairs({ DATA, W.CLICKED }) do
        if not find(path) then
            off = 'the game has no ' .. path
            return false, off
        end
    end
    off, say = nil, log
    RegisterHook(W.CLICKED, function(self)
        if not (up and up.clicks) or up.picked ~= nil then return end
        local b = call(function() return self:get() end)
        local id = valid(b) and up.clicks[b:GetAddress()]
        if not id then return end
        up.picked = id
        ExecuteInGameThread(function() if up then close() end end)
    end)
    -- A world unloads. The window may outlive it: the content is taken out at the first tick of the next one.
    local loading = false
    if type(RegisterLoadMapPreHook) == 'function' and type(RegisterLoadMapPostHook) == 'function' then
        RegisterLoadMapPreHook(function() loading, up = true, nil end)
        RegisterLoadMapPostHook(function() loading = false end)
    end
    LoopInGameThreadWithDelay(STEP_MS, function() if not loading then try(step) end end)
    return true
end

return W
