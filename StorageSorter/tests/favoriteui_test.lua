-- Offline checks for Scripts/favoriteui.lua (the item tooltip's Favorite line and its key), against a fake UE4SS and fake widgets
-- shaped as measured live on 2026-12-10: one reused info card (W_InfoCard_C) whose footer (m_FooterList, a WrapBox) is rebuilt by
-- InfoCardWidget:UpdateActionWidgets; InfoCardInputHandlerInventoryBase:OnHighlightedGameItemChanged(ItemEntityId) says which item the mouse
-- is on (0 when it leaves). Every use of a dead object fails the test (the real game crashes on them).
--   lua5.4 StorageSorter/tests/favoriteui_test.lua      (from the repo root)
local here = arg[0]:match('^(.*)/tests/') or 'StorageSorter'
local passed, failed = 0, 0
local function check(name, cond)
    if cond then passed = passed + 1 else failed = failed + 1; print('FAIL ' .. name) end
end

-- ---- fake objects: data behind a proxy; a dead one reports it and records every use ------------------------------------------
local touches = {}
local function new(methods, data)
    local o = {}
    setmetatable(o, {
        __index = function(_, k)
            if k == 'IsValid' then return function() return not data.dead end end
            if data.dead then touches[#touches + 1] = (data.class or '?') .. '.' .. tostring(k) end
            if methods[k] then return function(_, ...) return methods[k](data, ...) end end
            return data[k]
        end,
    })
    data.self = o
    return o, data
end
local function name(text) return new({ ToString = function() return text end }, {}) end
local function ftext(text) return new({ ToString = function() return text end }, { text = text }) end

local W -- the world, rebuilt for each scenario
local nextAddr = 1000

local function widget(class, extra, data)
    data = data or {}
    data.class = class
    nextAddr = nextAddr + 8
    data.addr = nextAddr
    local m = {
        GetClass = function(d) return new({ GetFName = function() return name(d.class) end }, {}) end,
        GetOuter = function(d) return d.outer end,
        GetVisibility = function(d) return d.vis or 4 end,
        SetVisibility = function(d, v) d.vis = v end,
        GetAddress = function(d) return d.addr end,
        HasKeyboardFocus = function(d) return d.focused == true end,
    }
    for k, v in pairs(extra or {}) do m[k] = v end
    return new(m, data)
end

local function textWidget(text)
    return widget('CommonTextBlock', { SetText = function(d, ft) d.text = ft:ToString() end }, { text = text or '', vis = 3 })
end

-- a footer line as the footer's class makes it: born collapsed, with its label, key picture and key text widgets
local function line()
    local view, d = widget('W_InputActionView_C', nil, { vis = 1, m_LabelPosition = 0 })
    d.m_LabelRight = textWidget('')
    d.m_LabelLeft = textWidget('')
    d.m_KeyName = textWidget('')
    d.m_KeyIcon = widget('DuneImage', { SetBrushFromTexture = function(d2, tex) d2.brush = tex end }, { vis = 2 })
    d.m_KeyIcon2 = widget('DuneImage', nil, { vis = 2 }) -- born Hidden: takes room
    d.m_KeyVisualSwitcher = widget('WidgetSwitcher', { SetActiveWidgetIndex = function(d2, i) d2.active = i end }, { active = 0 })
    return view, d
end

local function world(opts)
    opts = opts or {}
    W = { favorites = {}, toggles = {}, logs = {}, hooks = {}, binds = {}, created = {}, now = 100, textures = opts.textures ~= false }
    local footer, fd = widget('WrapBox', {
        GetChildrenCount = function(d) return #d.children end,
        GetChildAt = function(d, i) return d.children[i + 1] end,
        AddChildToWrapBox = function(d, child) d.children[#d.children + 1] = child return child end,
    }, { children = {} })
    local card, cd = widget('W_InfoCard_C', nil, { vis = 3, m_FooterList = footer, m_InputHintClass = new({}, { class = 'Class' }) })
    W.card, W.cd, W.footer, W.fd = card, cd, footer, fd
    local window, wd = widget('W_Inventory_C', nil, {})
    W.window, W.wd = window, wd
    -- UE4SS
    local lib = new({ Create = function() local v, d = line() W.created[#W.created + 1] = d return v end }, { class = 'WidgetBlueprintLibrary' })
    W.newTexture = function() -- the game's picture of a key; the one before it is gone (freed when the menus closed)
        if W.tex and W.texData then W.texData.dead = true end
        W.tex, W.texData = new({}, { class = 'Texture2D' })
    end
    W.newTexture()
    function RegisterHook(path, pre, post) W.hooks[path] = post return 1, 2 end
    function RegisterKeyBind(key, fn) W.binds[key] = fn end
    function ExecuteInGameThread(f) f() end
    Key = { T = 84, F7 = 118 }
    function FText(text) return ftext(text) end
    function StaticFindObject(path)
        if path == '/Script/UMG.Default__WidgetBlueprintLibrary' then return lib end
        if W.textures and path:find('T_UI_InputPC', 1, true) and not W.unloaded then W.lookedFor = path return W.tex end
        return nil
    end
    -- as measured live: the package path alone ('/Game/.../T_UI_InputPCY_D') loads nothing, the full object name ('...PCY_D.T_UI_InputPCY_D') does
    function LoadAsset(path)
        W.loadCalls = (W.loadCalls or 0) + 1
        if W.unloaded and path:match('%.[^/]+$') then W.unloaded = false W.loadedAgain = (W.loadedAgain or 0) + 1 W.newTexture() end
        return nil
    end
    function FindFirstOf(class)
        if class == 'PlayerController' then return new({}, { class = 'PC' }) end
        if class == 'W_InfoCard_C' then return W.card end
        return nil
    end
    function FindAllOf(class)
        if class == 'EditableTextBox' then return W.boxes or {} end
        return {}
    end
    local statics = new({ GetRealTimeSeconds = function() return W.now end }, { class = 'GameplayStatics' })
    local realFind = StaticFindObject
    function StaticFindObject(path)
        if path == '/Script/Engine.Default__GameplayStatics' then return statics end
        return realFind(path)
    end
end

local function api(extra)
    local o = { key = 'T', log = function(text) W.logs[#W.logs + 1] = text end,
        favorite = function(id) return W.favorites[id] end,
        toggle = function(id)
            if W.favorites[id] == nil then return nil end
            W.favorites[id] = not W.favorites[id]
            W.toggles[#W.toggles + 1] = id
            return W.favorites[id]
        end }
    for k, v in pairs(extra or {}) do o[k] = v end
    return o
end

local U = dofile(here .. '/Scripts/favoriteui.lua')
local HIGHLIGHT, UPDATE = U.HIGHLIGHT, U.UPDATE

local function highlight(id)
    local handler = widget('InfoCardInputHandlerInventoryDrop', nil, { outer = W.window })
    local self = new({ get = function() return handler end }, {})
    local arg = new({ get = function() return { m_Id = id } end }, {})
    W.hooks[HIGHLIGHT](self, arg)
end
local function update()
    W.fd.children = {} -- the game clears the footer and fills it again
    W.fd.children[1] = (line())
    W.hooks[UPDATE](new({ get = function() return W.card end }, {}))
end
local function ours() return W.fd.children[#W.fd.children] end
local function labelOf(view) return view.m_LabelRight.text end

-- ---- the keys (pure) ----------------------------------------------------------------------------------------------------------
check('T binds to Key.T and its picture is PCT', U.bindName('T') == 'T' and U.pictureName('T') == 'T' and U.keyText('T') == 'T')
check('F7 binds as F7, has no picture', U.bindName('F7') == 'F7' and U.pictureName('F7') == nil and U.keyText('F7') == 'F7')
check('SpaceBar: its own bind and picture names, read as Space', U.bindName('SpaceBar') == 'SPACE' and U.pictureName('SpaceBar') == 'Space' and U.keyText('SpaceBar') == 'Space')
check('LeftControl', U.bindName('LeftControl') == 'LEFT_CONTROL' and U.pictureName('LeftControl') == 'L_Ctrl' and U.keyText('LeftControl') == 'L.Ctrl')
check('digits are spelled as the game spells them', U.bindName('Five') == 'FIVE' and U.pictureName('Five') == '5')
check('an odd key has neither bind nor picture, and still a text', U.bindName('NumPadSeven') == nil and U.pictureName('NumPadSeven') == nil
    and U.keyText('NumPadSeven') == 'Num Pad Seven')
check('nonsense is safe', U.bindName(nil) == nil and U.pictureName(5) == nil)

-- ---- install ------------------------------------------------------------------------------------------------------------------
world()
check('installs: both game hooks and the key', U.install(api()) == true and W.hooks[HIGHLIGHT] ~= nil and W.hooks[UPDATE] ~= nil and W.binds[84] ~= nil)

-- ---- an item under the mouse gets the line ------------------------------------------------------------------------------------
W.favorites[1001] = false
highlight(1001)
update()
local mine = ours()
check('the tooltip footer got a line of its own after the game\'s', #W.fd.children == 2 and mine ~= W.fd.children[1])
check('it reads Favorite, shows (3), label on the right of the key', labelOf(mine) == 'Favorite' and mine.vis == 3 and mine.m_LabelLeft.vis == 1
    and mine.m_LabelRight.vis == 3 and mine.m_LabelPosition == 2)
check('its key is the game\'s picture of T (picture mode)', mine.m_KeyIcon.brush ~= nil and mine.m_KeyVisualSwitcher.active == 1 and mine.m_KeyIcon.vis == 4 and mine.m_KeyIcon2.vis == 1
    and W.lookedFor:find('T_UI_InputPCT_D', 1, true) ~= nil)

-- ---- the game frees its key pictures between two openings of the inventory: the line gets the picture again each time ----------
W.newTexture() -- the picture the first line used is gone, the game made another one
W.fd.children = { W.fd.children[1] } -- the footer is rebuilt
update()
mine = ours()
check('the picture of the key was freed by the game: the next line has the new one, not the key as text',
    mine.m_KeyVisualSwitcher.active == 1 and mine.m_KeyIcon.vis == 4 and mine.m_KeyIcon.brush == W.tex)
W.unloaded = true -- the picture is not in memory at all this time
W.fd.children = { W.fd.children[1] }
update()
mine = ours()
check('the picture is not in memory: it is loaded, and the line has it', W.loadedAgain == 1 and mine.m_KeyVisualSwitcher.active == 1
    and mine.m_KeyIcon.brush == W.tex)

-- ---- the key marks it, the line turns to Unfavorite ---------------------------------------------------------------------------
W.binds[84]()
check('T marked the item under the mouse', W.toggles[1] == 1001 and W.favorites[1001] == true)
check('the line now reads Unfavorite', labelOf(mine) == 'Unfavorite')
check('a second press at once is one press (held keys repeat)', (function() W.binds[84]() return #W.toggles == 1 end)())
W.now = W.now + 1
W.binds[84]()
check('a press a moment later unmarks it', W.favorites[1001] == false and labelOf(mine) == 'Favorite' and #W.toggles == 2)
W.now = W.now + 1
W.binds[84]()
check('and marks it again', W.favorites[1001] == true)

-- ---- the footer is rebuilt: the line comes back with the right word ---------------------------------------------------------
update()
check('a rebuilt footer gets the line again, reading Unfavorite for a favorite', labelOf(ours()) == 'Unfavorite' and #W.fd.children == 2)

-- ---- a footer that was not cleared keeps one line of ours -------------------------------------------------------------------
local current = ours()
W.favorites[1001] = true
W.hooks[UPDATE](new({ get = function() return W.card end }, {})) -- the game's refresh, the footer as it is
check('a refresh that kept the footer adds no second line of ours', #W.fd.children == 2 and ours() == current)
W.favorites[1001] = false
W.hooks[UPDATE](new({ get = function() return W.card end }, {}))
check('and its word follows the item', labelOf(current) == 'Favorite' and #W.fd.children == 2)
W.favorites[1001] = true

-- ---- the mouse moves on -----------------------------------------------------------------------------------------------------
highlight(0)
update()
check('no item under the mouse: no line', #W.fd.children == 1)
W.now = W.now + 1
local before = #W.toggles
W.binds[84]()
check('and the key does nothing', #W.toggles == before)

-- ---- things that must not get the line or the key ---------------------------------------------------------------------------
highlight(2002) -- an item that cannot be read (an offer in a shop): the callbacks say nil
update()
check('an item that cannot be read gets no line', #W.fd.children == 1)
W.now = W.now + 1
W.binds[84]()
check('nor the key', #W.toggles == before)

W.favorites[3003] = false
highlight(3003)
W.cd.vis = 1 -- the tooltip is hidden
update()
check('a hidden tooltip gets no line', #W.fd.children == 1)
W.now = W.now + 1
W.binds[84]()
check('and the key does nothing', #W.toggles == before)
W.cd.vis = 3

W.boxes = { widget('EditableTextBox', nil, { focused = true }) } -- typing in a text box
W.now = W.now + 1
W.binds[84]()
check('typing in a text box: the key is the letter, not a mark', #W.toggles == before and W.favorites[3003] == false)
W.boxes = {}
W.now = W.now + 1
W.binds[84]()
check('with the text box left, it marks again', W.favorites[3003] == true)

W.wd.dead = true -- the window closed and was freed under a stale highlight
update()
W.now = W.now + 1
W.binds[84]()
update()
check('a freed window is never touched, and gets nothing', #touches == 0 and #W.fd.children == 1)
local gone = 0
for _, l in ipairs(W.logs) do if l:find('is gone', 1, true) then gone = gone + 1 end end
check('and the log says so once, not on every tooltip', gone == 1)
W.wd.dead = false

-- ---- no picture for the key: its name as text -------------------------------------------------------------------------------
world({ textures = false })
U.install(api({ key = 'F7' }))
W.favorites[1] = false
highlight(1)
update()
mine = ours()
check('F7 has no picture: the key is written in the line', mine.m_KeyName.text == 'F7' and mine.m_KeyVisualSwitcher.active == 0 and mine.m_KeyIcon.brush == nil
    and labelOf(mine) == 'Favorite' and mine.vis == 3)
check('F7 binds to Key.F7', W.binds[118] ~= nil)

world({ textures = false })
U.install(api({ key = 'T' }))
W.favorites[1] = false
highlight(1)
update()
check('a key with a picture name but no picture in the game falls back to text', ours().m_KeyName.text == 'T' and ours().m_KeyVisualSwitcher.active == 0)

-- ---- a key this mod cannot bind ----------------------------------------------------------------------------------------------
world()
check('an odd key: the line still shows, and the log says why', U.install(api({ key = 'NumPadSeven' })) == true and next(W.binds) == nil
    and #W.logs == 1 and W.logs[1]:find('NumPadSeven', 1, true) ~= nil)

-- ---- the game's functions missing ----------------------------------------------------------------------------------------------
world()
function RegisterHook() error('no such function') end
check('a hook that cannot be set: false, said in the log, nothing bound', U.install(api()) == false and #W.logs == 1 and next(W.binds) == nil)

print(string.format('favoriteui: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
