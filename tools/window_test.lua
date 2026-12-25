-- Offline test for shared/window.lua against a fake game: lua5.4 tools/window_test.lua (from the repository root). The grid of icons, the game's
-- one dialog used for everything and the ways it can fail are tested with the Landsraad Hotline (LandsraadHotline/tests/main_test.lua); here
-- are the wide buttons, the rows of text, the pictures in full colour, the pictures from files and what a mod is told.
-- Each fake widget has only the functions its class has in the game (tools/exe_class.py), so a wrong one fails.
local passed = 0
local function check(cond, what) if not cond then error('FAILED: ' .. what, 2) end passed = passed + 1 end

local NULL = setmetatable({}, { __index = function(_, k)
    if k == 'IsValid' then return function() return false end end
    error('a use of a null object: ' .. tostring(k))
end })
local byPath, serial = {}, 0
local function new(path, t)
    serial = serial + 1
    t = t or {}
    t.path, t.addr = byPath[path] and path .. '_' .. serial or path, serial
    t.name = t.path:match('[^./:]+$')
    t.IsValid = function(o) return not o.gone end
    t.GetAddress = function(o) return o.addr end
    t.GetFullName = function(o) return 'Object ' .. o.path end
    t.GetFName = function(o) return { ToString = function() return o.name end } end
    t.GetClass = function(o) return o.class or NULL end
    byPath[t.path] = t
    return t
end
function FText(s) assert(type(s) == 'string', 'a text is made of a string') return { ToString = function() return s end } end
function StaticFindObject(path) return byPath[path] or NULL end
function LoadAsset(path) return byPath[path] or NULL, true end
local clock, loops, hooks, pre, post = 0, {}, {}, {}, {}
os.clock = function() return clock end
function LoopInGameThreadWithDelay(ms, f) loops[#loops + 1] = { ms = ms, f = f } end
function RegisterHook(path, f) hooks[path] = f end
function ExecuteInGameThread(f) f() end
local delays = {}
function ExecuteInGameThreadWithDelay(ms, f) assert(ms <= 16) delays[#delays + 1] = f end
local function frames(n) for _ = 1, n or 1 do local due = delays delays = {} for _, f in ipairs(due) do f() end end end
function RegisterLoadMapPreHook(f) pre[#pre + 1] = f end
function RegisterLoadMapPostHook(f) post[#post + 1] = f end
local function tick(n) for _ = 1, n or 1 do clock = clock + 0.25 for _, l in ipairs(loops) do l.f() end end end

-- ---- the game's window ------------------------------------------------------------------------------------------------
local pawn, active = new('/Game/Pawn'), nil
local hud = new('/Game/HUD', { GetActiveWindow = function() return active or NULL end })
local controller = new('/Game/Controller', { Pawn = pawn, MyHUD = hud })
function FindFirstOf(name) return name == 'DunePlayerController' and controller or NULL end
local DATA = new('/Script/DuneSandbox.MetaDialogWidgetData')
local WINDOW = new('/Game/GUI/W_MetaDialog.W_MetaDialog_C')
local BUTTONS = '/Game/Dune/GUI/Widgets/Components/Button/'
local ICON, WIDE = new(BUTTONS .. 'W_IconButton.W_IconButton_C'), new(BUTTONS .. 'W_StandardButton.W_StandardButton_C')
new('/Script/DuneSandbox.ButtonWidget:HandleClicked')
local function put(slots) return function(o, child, row, column)
    assert(not child.parent, 'a widget has one parent')
    child.parent, child.row, child.column = o, row, column
    o.kids[#o.kids + 1] = child
    local slot = new('/Game/Slot')
    child.slot = slot
    for _, k in ipairs(slots) do slot['Set' .. k] = function(sl, v) sl[k] = v end end
    return slot
end end
local METHODS = {
    TextBlock = { SetFont = function(o, f) o.size = f.Size end, SetText = function(o, t) o.text = t:ToString() end, SetColorAndOpacity = function() end,
        SetJustification = function(o, v) o.justify = v end, SetTextOverflowPolicy = function(o, v) o.overflow = v end },
    SizeBox = { SetWidthOverride = function(o, v) o.width = v end, SetHeightOverride = function(o, v) o.height = v end, AddChild = put({}) },
    VerticalBox = { AddChildToVerticalBox = put({ 'HorizontalAlignment', 'Padding', 'Size' }) },
    HorizontalBox = { AddChildToHorizontalBox = put({ 'HorizontalAlignment', 'Padding', 'Size' }) },
    UniformGridPanel = { SetMinDesiredSlotWidth = function(o, v) o.slotWidth = v end, SetMinDesiredSlotHeight = function(o, v) o.slotHeight = v end,
        AddChildToUniformGrid = put({ 'HorizontalAlignment' }) },
}
for kind in pairs(METHODS) do new('/Script/UMG.' .. kind) end
local scroll, frame, shown = new('/Game/Scroll', { kids = {}, AddChild = put({}) }), new('/Game/Frame', { SetMaxDesiredHeight = function(o, v) o.max = v end }), nil
local window = new('/Game/Dialog', { class = WINDOW, WidgetTree = new('/Game/Tree'), m_DialogueSizeBox = frame, m_GenericContentScrollBox = scroll,
    m_DialogTitle = new('/Game/Title', { Font = { Size = 20 } }), HandleCancelButtonClickedEvent = function() active = nil end })
function hud.ShowUIWindow(_, which, data)
    assert(which == 43 and data.m_TetherSource == pawn and data.m_MetaDialogData.m_MessagesArray[1], 'a dialog with a message')
    shown = data.m_MetaDialogData
    window.m_MetaDialogData, active = shown, window
    return true
end
function StaticConstructObject(class, outer)
    if class == DATA then return new('/Game/Data', { m_MetaDialogData = { m_TitlesArray = {}, m_MessagesArray = {} } }) end
    assert(outer == window.WidgetTree)
    local o = { kids = {}, Font = {}, ColorAndOpacity = { SpecifiedColor = {} } }
    for k, f in pairs(METHODS[class.name]) do o[k] = f end
    function o.RemoveFromParent(w)
        for i, kid in ipairs(w.parent.kids) do if kid == w then table.remove(w.parent.kids, i) break end end
    end
    return new('/Game/' .. class.name, o)
end
new('/Script/UMG.Default__WidgetBlueprintLibrary', { Create = function(_, context, class)
    assert(context == controller)
    if class == WIDE then return new('/Game/Wide', { class = class, SetText = function(o, t) o.text = t:ToString() end }) end
    return new('/Game/Icon', { class = class, m_Icon = new('/Game/Image', { SetBrushFromTexture = function(o, t) o.picture = t.path end, SetColorAndOpacity = function(o, c) o.color = c end }) })
end })
local function click(b) hooks['/Script/DuneSandbox.ButtonWidget:HandleClicked']({ get = function() return b end }) end

-- ---- the window -------------------------------------------------------------------------------------------------------
local W, logs = dofile('shared/window.lua'), {}
local missing = byPath[DATA.path] byPath[DATA.path] = nil
local ok, why = W.start(function(s) logs[#logs + 1] = s end)
check(ok == false and why:find('MetaDialogWidgetData', 1, true) and #loops == 0 and not next(hooks), 'a game without the dialog: said, nothing started')
check(select(2, W.open({ title = 'A', hint = 'Choose.', groups = {} })) == why and not active, 'and it does not open: the same reason')
byPath[DATA.path] = missing
check(W.start(function(s) logs[#logs + 1] = s end) == true and #loops == 1, 'it starts')
local picked, failed = {}, {}
local function open(groups, width)
    return W.open({ title = 'Alpha', hint = 'Choose.', width = width, groups = groups, onPick = function(id) picked[#picked + 1] = id end,
        onFail = function(reason) failed[#failed + 1] = reason end })
end

-- wide buttons, in two groups
local two = { { buttons = { { id = 'b', text = 'Beta' }, { id = 'g', text = 'Gamma (no power)' } } }, { heading = 'Deep Desert', buttons = { { id = 'd', text = 'Delta' } } } }
check(open(two, 560) == true and shown.m_WidthOverride == 640 and shown.m_ButtonEnableFlags == 4 and W.isOpen(), 'opened, as wide as asked')
local first_shown = shown
check(open(two) == true and shown == first_shown, 'asked again while it is open: nothing')
tick()
local root = scroll.kids[1]
check(#root.kids == 3 and root.kids[2].text == 'Deep Desert' and root.kids[2].size == 16 and frame.max == 1000, 'two lists, the second under its heading')
local first, second = root.kids[1], root.kids[3]
check(first.width == 560 and first.slot.HorizontalAlignment == 2 and #first.kids[1].kids == 2 and #second.kids[1].kids == 1, 'each as wide as the content')
local beta, gamma = first.kids[1].kids[1], first.kids[1].kids[2]
check(beta.height == 48 and not beta.width and beta.slot.Padding.Top == 3 and beta.kids[1].class == WIDE, 'a button fills the width')
check(beta.kids[1].text == 'Beta' and gamma.kids[1].text == 'Gamma (no power)', 'with its text')
click(gamma.kids[1])
check(active == nil and #picked == 0, 'a click closes the window first')
tick()
check(#picked == 1 and picked[1] == 'g' and #scroll.kids == 0 and not W.isOpen(), 'then the mod is told, with the window empty again')
tick(3)
check(#picked == 1, 'once')

-- closed without a choice
open(two) tick() active = nil tick()
check(#picked == 1 and #failed == 0 and #scroll.kids == 0, 'closed without a choice: nothing')

-- rows to read: nothing to click
open({ { rows = { { 'Iron', '1875/4000 (47%)' }, { 'Uncategorized', '0/32000 (0%)' } } } }, 520) tick()
local rows = scroll.kids[1].kids[1].kids[1].kids
check(#rows == 2 and rows[1].kids[1].text == 'Iron' and rows[1].kids[2].text == '1875/4000 (47%)' and rows[2].kids[1].size == 15, 'a line per row, a text at each side')
check(rows[1].kids[1].slot.Size.SizeRule == 1 and rows[1].kids[1].overflow == 1 and not rows[1].kids[2].slot.Size, 'the left one takes the room the right one leaves')
tick(20)
check(W.isOpen() and #scroll.kids == 1, 'it stays until it is closed')
active = nil tick()
check(#picked == 1 and #scroll.kids == 0, 'and goes')

-- pictures as they are
local picture = new('/Game/Floor.Floor')
local tile = { { id = 'floor', name = 'Observer\nFloor', icon = picture.path } }
open({ { columns = 5, icon = 104, height = 150, fullColor = true, items = tile } }) tick()
local grid = scroll.kids[1].kids[1]
local floor = grid.kids[1]
check(grid.slotWidth == 134 and grid.slotHeight == 150 and floor.kids[1].width == 104 and floor.kids[1].height == 104, 'the sizes asked for')
check(floor.kids[1].kids[1].m_Icon.picture == picture.path and floor.kids[1].kids[1].m_Icon.color.r == 1 and floor.kids[1].kids[1].m_Icon.color.B == 1, 'the picture in its own colours')
check(floor.kids[2].text == 'Observer\nFloor' and floor.kids[2].justify == 1, 'a name on two lines, centred')
active = nil tick()

check(floor.kids[2].WrapTextAt == 126, 'a longer one goes on in the next line')

-- pictures from files: a few in every frame, nothing to see in a tile before that
local read = {}
new('/Script/Engine.Default__KismetRenderingLibrary', { ImportFileAsTexture2D = function(_, context, file)
    assert(context:IsValid())
    read[#read + 1] = file
    return file:find('bad') and NULL or new('/Engine/Transient.Texture2D', { file = file })
end })
local many = {}
for i = 1, 30 do many[i] = { id = i, name = 'Look ' .. i, file = (i == 3 and 'Z:/bad' or 'Z:/look') .. i .. '.png' } end
open({ { columns = 6, fullColor = true, items = many } }) tick()
grid = scroll.kids[1].kids[1]
local function image(i) return grid.kids[i].kids[1].kids[1].m_Icon end
check(#grid.kids == 30 and #read == 6 and image(1).picture and image(7).color.a == 0 and not image(7).picture,
    'all the tiles and the first six pictures at once; the others are unseen')
check(image(2).color.a == 1 and image(3).color.a == 0 and image(4).picture, 'one that cannot be read: its tile stays without, the next has its own')
check(#logs == 1 and logs[1]:find('no picture in Z:/bad3.png', 1, true), 'and that is said')
frames()
check(#read == 12 and image(12).picture and image(13).color.a == 0, 'six more in the next frame')
frames(10)
check(#read == 30 and #delays == 0 and image(30).color.a == 1 and #logs == 1, 'to the last, each read once')
click(grid.kids[30].kids[1].kids[1]) tick()
check(picked[#picked] == 30 and #scroll.kids == 0, 'and one is picked')
open({ { columns = 6, items = many } }) tick() active = nil tick() frames(5)
check(#read == 36 and #delays == 0 and not W.isOpen(), 'closed before they are read: the rest are left')
picked[2], logs[1] = nil, nil

-- another window of the game is open
active = new('/Game/Inventory')
check(select(2, open(two)) == 'another window is open' and not W.isOpen(), 'another window: refused')
active = nil
-- the content cannot be made: the dialog is closed, and the mod told why
byPath[WIDE.path] = nil open(two) tick()
check(#failed == 1 and failed[1]:find('button could not be loaded', 1, true) and active == nil and #scroll.kids == 0 and not W.isOpen(), 'no button: said, closed')
byPath[WIDE.path] = WIDE
-- a mod's own error is logged once and does not stop the window
W.open({ title = 'A', hint = 'Choose.', groups = two, onPick = function() error('oops') end, onFail = function() end })
tick() click(scroll.kids[1].kids[1].kids[1].kids[1].kids[1]) tick(2)
check(#logs == 1 and logs[1]:find('oops') and not W.isOpen() and open(two) == true, 'a mod\'s error: logged, and it opens again')
-- the world unloads with it open
tick() pre[1]() tick(3)
check(not W.isOpen() and #scroll.kids == 1, 'nothing is touched while a map loads')
active = nil post[1]() tick()
check(#scroll.kids == 0 and #picked == 1, 'and the content is out of it in the next world')

io.write(passed, ' checks passed\n')
