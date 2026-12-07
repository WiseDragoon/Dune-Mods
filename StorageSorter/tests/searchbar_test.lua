-- Offline checks for Scripts/searchbar.lua (the Storage Terminal's search box in the game's window), against a fake UE4SS
-- and fake widgets shaped as measured live on 2026-12-06: the window's storage tab (W_PlaceableCircuitInventory_C, its
-- m_Placeable the terminal's actor) holds the list (m_ContainerView.m_GridView) whose HeaderVBox has the title row and a
-- hidden scroll arrow. Every use of a dead object, or of a method that does not exist, fails the test (the real game
-- crashes on them).
--   lua5.4 StorageSorter/tests/searchbar_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

-- ---- fake objects: data behind a proxy; methods get the data first ----------------------------------------------------
local touches = {}
local function touched(what) touches[#touches + 1] = what end
local function new(methods, data)
    local o = {}
    setmetatable(o, {
        __index = function(_, k)
            if k == 'IsValid' then return function() return not data.dead end end
            if data.dead then touched('dead.' .. tostring(k)) end
            if methods[k] then return function(_, ...) return methods[k](data, ...) end end
            return data[k]
        end,
    })
    data.self = o
    return o, data
end
local function name(text) return new({ ToString = function() return text end }, {}) end

local Widget = {
    IsVisible = function(d) return d.visible ~= false end,
    GetFullName = function(d) return d.class .. ' ' .. d.path end,
    GetClass = function(d) return new({ GetFName = function() return name(d.class) end }, {}) end,
    SetVisibility = function(d, v) d.vis = v end,
}
local function widget(extra, data)
    local m = {}
    for k, v in pairs(Widget) do m[k] = v end
    for k, v in pairs(extra or {}) do m[k] = v end
    return new(m, data)
end

local function slot(d)
    return new({
        SetHorizontalAlignment = function(s, v) s.align = v end,
        SetPadding = function(s, p) s.pad = p end,
    }, d)
end

local W -- the world, rebuilt for each scenario
local function header(n) -- a list header: title row and the hidden scroll arrow
    local title = widget(nil, { class = 'W_GridHeader_C', path = 'T' .. n })
    local arrow, arrowData = widget(nil, { class = 'W_ScrollArrow_C', path = 'A' .. n, vis = 2 })
    local box, boxData = widget({
        GetChildrenCount = function(d) return #d.children end,
        GetChildAt = function(d, i) return d.children[i + 1] end,
        AddChildToVerticalBox = function(d, child)
            d.children[#d.children + 1] = child
            local s, sd = slot({})
            d.slots[#d.slots + 1] = sd
            return s
        end,
    }, { class = 'VerticalBox', path = 'H' .. n, children = { title, arrow }, slots = {} })
    return box, boxData, arrowData
end

local function bar(text)
    local field, fieldData = new({
        HasKeyboardFocus = function(d) return d.focused == true end,
        SetKeyboardFocus = function(d) d.focused = true end,
    }, { class = 'EditableTextBox', path = 'F' })
    local input = new({}, { class = 'W_TextInputField_C', path = 'I', m_TextInputField = field })
    local b, d = widget({
        SetInputFieldHintText = function(d2, ft) d2.hint = ft:ToString() end,
        SetInputFieldText = function(d2, ft) d2.text = ft:ToString() end,
        GetInputFieldText = function(d2) return new({ ToString = function() return d2.text end }, {}) end,
    }, { class = 'W_TextInputSearchBar_C', path = 'B' .. (W.created + 1), text = text or '', m_TextInputField = input })
    d.field = fieldData
    return b, d
end

-- A window for the placeable at `placeablePath`: its tab with the list's header.
local serial = 0 -- every object of the game has a path of its own
local function tab(placeablePath, o)
    o = o or {}
    serial = serial + 1
    local actor = widget(nil, { class = 'BP_SpiceSiloContainer_C', path = placeablePath, dead = o.deadActor })
    local box, boxData, arrowData = header(serial)
    local grid = new({}, { HeaderVBox = (not o.noHeader) and box or nil })
    local view = new({}, { m_GridView = grid })
    local t, d = widget(nil, { class = 'W_PlaceableCircuitInventory_C', path = 'Tab' .. serial,
        visible = o.visible, m_Placeable = actor, m_ContainerView = view })
    d.box, d.arrow = boxData, arrowData
    W.tabs[#W.tabs + 1] = t
    W.tabData[#W.tabData + 1] = d
    return t, d
end

local function world()
    W = { tabs = {}, tabData = {}, created = 0, loads = 0 }
    local cls = widget(nil, { class = 'WidgetBlueprintGeneratedClass', path = 'W_TextInputSearchBar_C' })
    local lib = new({
        Create = function(_, pc, c, owner)
            if not (pc and c and owner) then touched('Create with a missing argument') end
            local b, d = bar('')
            W.created = W.created + 1
            W.lastBar = d
            return b
        end,
    }, { class = 'WidgetBlueprintLibrary', path = 'lib' })
    local pc = widget(nil, { class = 'PlayerController', path = 'pc' })
    W.noClass = false
    function FindAllOf(className)
        if className ~= 'W_PlaceableCircuitInventory_C' then touched('FindAllOf ' .. tostring(className)) return nil end
        if #W.tabs == 0 then return nil end
        return W.tabs
    end
    function FindFirstOf(className) return className == 'PlayerController' and pc or nil end
    function StaticFindObject(path)
        if path == '/Script/UMG.Default__WidgetBlueprintLibrary' then return lib end
        if path:find('W_TextInputSearchBar_C', 1, true) and W.loaded and not W.noClass then return cls end
        return nil
    end
    function LoadAsset(path)
        W.loads = W.loads + 1
        if W.noClass then return nil end
        W.loaded = true
        return cls
    end
    function FText(s) return new({ ToString = function() return s end }, {}) end
end

local B = dofile(here .. '/Scripts/searchbar.lua')
local PATH = '/Game/Maps/Polar.Polar:PersistentLevel.BP_SpiceSiloContainer_C_2147448785'

-- ---- no window yet ------------------------------------------------------------------------------------------------------
world()
local st = B.new()
check('no window: nothing to read, nothing made', B.query(st, PATH) == nil and W.created == 0 and W.loads == 0)
check('no window: no focus to take', B.hasFocus(PATH) == false and B.focus(PATH) == false)

-- ---- the terminal's window opens: the box is made once, under the title ---------------------------------------------------
local t1, d1 = tab(PATH)
local text, why = B.query(st, PATH)
check('first look: the box is made, nothing typed yet', text == '' and why == nil and W.created == 1 and W.loads == 1)
check('first look: the box last in the header, after the title row and the arrow', #d1.box.children == 3
    and d1.box.children[3].class == 'W_TextInputSearchBar_C')
check('first look: the arrow collapsed so the box sits right under the title', d1.arrow.vis == 1)
local made = d1.box.slots[#d1.box.slots] -- the box's slot
check('first look: the header\'s width and some room around it', #d1.box.slots == 1 and made.align == 0
    and made.pad.Top == 4 and made.pad.Bottom == 8)
check('first look: the hint says what it is for', W.lastBar.hint == 'Search items' and W.lastBar.text == '')

W.lastBar.text = 'fuel'
check('typed text is read', B.query(st, PATH) == 'fuel')
for _ = 1, 20 do B.query(st, PATH) end
check('later looks: the same box, never another', W.created == 1 and #d1.box.children == 3 and W.loads == 1)

-- ---- the keyboard ---------------------------------------------------------------------------------------------------------
check('keyboard: the user is not typing yet', B.hasFocus(PATH) == false)
check('keyboard: given back when lost', B.focus(PATH) == true and W.lastBar.field.focused == true)
check('keyboard: typing', B.hasFocus(PATH) == true)
check('keyboard: nothing to give back when it has it', B.focus(PATH) == false)

-- ---- other windows are not ours --------------------------------------------------------------------------------------------
local other, dOther = tab('/Game/Maps/Polar.Polar:PersistentLevel.BP_SpiceSiloContainer_C_55')
B.query(st, PATH)
check('a chest\'s window gets no box', #dOther.box.children == 2 and W.created == 1)

-- ---- closed and opened again: a new window, a new tab: its own empty box, the old text never read -------------------------
W.tabs, W.tabData = { other }, { dOther }
t1, d1 = tab(PATH)
text = B.query(st, PATH)
check('new window: its own box, empty (the last window\'s text is not read)', text == '' and W.created == 2
    and #d1.box.children == 3 and W.lastBar.text == '')
check('new window: the old one untouched', #dOther.box.children == 2)

-- ---- a hidden tab: nothing to read just now; no second box when it is shown again -------------------------------------------
W.lastBar.text = 'spice'
d1.visible = false
check('hidden tab: no box to read just now', B.query(st, PATH) == nil and W.created == 2)
d1.visible = true
check('shown again: the same box, its text kept', B.query(st, PATH) == 'spice' and W.created == 2 and #d1.box.children == 3)

-- ---- a box already in the header (found, not made again) --------------------------------------------------------------------
world()
st = B.new()
t1, d1 = tab(PATH)
local existing, dExisting = bar('iron')
d1.box.children[#d1.box.children + 1] = existing
check('a box already there: adopted', B.query(st, PATH) == 'iron' and W.created == 0 and #d1.box.children == 3)

-- ---- dead objects are never used ----------------------------------------------------------------------------------------------
world()
st = B.new()
local dead, dDead = tab(PATH)
dDead.dead = true
local deadActor = tab(PATH, { deadActor = true })
check('a dead tab or a tab of a dead actor: ignored', B.query(st, PATH) == nil and W.created == 0)

-- ---- a window without the header: told once, never tried again ----------------------------------------------------------------
world()
st = B.new()
tab(PATH, { noHeader = true })
text, why = B.query(st, PATH)
check('no header: nothing to read, the reason given', text == nil and why and why:find('header', 1, true) ~= nil)
text, why = B.query(st, PATH)
check('no header: said once, not again', text == nil and why == nil and W.created == 0)

-- ---- the game's box class missing: told once, not loaded again every tick ---------------------------------------------------
world()
W.noClass = true
st = B.new()
tab(PATH)
text, why = B.query(st, PATH)
check('no class: the reason given', text == nil and why and why:find('could not be loaded', 1, true) ~= nil and W.loads == 1)
for _ = 1, 10 do text, why = B.query(st, PATH) end
check('no class: not tried again for that window', text == nil and why == nil and W.loads == 1 and W.created == 0)
W.tabs, W.tabData = {}, {} -- the window closed
tab(PATH) -- the next opening is tried
check('no class: the next window is tried', (B.query(st, PATH)) == nil and W.loads == 2)

check('no object touched while dead or missing', #touches == 0)
if #touches > 0 then print(table.concat(touches, '\n')) end

print(string.format('searchbar_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
