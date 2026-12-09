-- Offline test of DamageNumbers/Scripts/main.lua against a fake UE4SS and a fake game, built from what was measured on
-- 2026-11-29: each HUD layer's number widget sits in the layer's 16:9 box (a grid panel) under the layer's root
-- overlay; its two flags start off at every map load, and only the two cheats flip them, for every widget bound to the
-- controller's HUD; new numbers take their scales from the class default (1.5 / 4); old HUD layers linger in FindAllOf
-- with a dead controller; the class template has no controller at all.
-- Run from the repository root: lua5.4 DamageNumbers/tests/main_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b) return math.abs(a - b) < 1e-9 end

-- ---- files: the mod's mod.ini goes to a temporary copy ------------------------------------------------------------
local realOpen, redirect = io.open, {}
io.open = function(path, mode) return realOpen(redirect[path] or path, mode) end
local function readFile(path) local f = realOpen(path, 'r') local s = f:read('a') f:close() return s end
local function writeFile(path, s) local f = realOpen(path, 'w') f:write(s) f:close() end
local iniText = readFile('DamageNumbers/mod.ini')
local iniFile = os.tmpname()
writeFile(iniFile, iniText)
redirect['DamageNumbers/mod.ini'] = iniFile

-- ---- UE4SS shared variables: the NBS Settings menu's side, and the game's own scales --------------------------------
local shared = {}
ModRef = {
    GetSharedVariable = function(_, k) return shared[k] end,
    SetSharedVariable = function(_, k, v) shared[k] = v end,
}

-- ---- logs and the loop --------------------------------------------------------------------------------------------
local logs = {}
print = function(s) logs[#logs + 1] = s end
local function logged(text) for _, l in ipairs(logs) do if l:find(text, 1, true) then return true end end return false end
local loop, loops = nil, {}
function LoopInGameThreadWithDelay(ms, fn)
    loops[#loops + 1] = { ms = ms, fn = fn }
    if ms == 500 then loop = loops[#loops] end -- the HUD's; the training dummies have their own (100 ms)
    return #loops
end
local function tick(n) for _ = 1, n or 1 do for _, l in ipairs(loops) do l.fn() end end end

-- ---- objects. UE4SS's own methods on a null object crash the game, and so may anything on a dead one: every such use
-- is recorded and fails the test at the end.
local touches = {}
local function touched(what) touches[#touches + 1] = what .. debug.traceback('', 3) end
local NULL = setmetatable({}, { __index = function(_, k)
    if k == 'IsValid' then return function() return false end end
    touched('null.' .. tostring(k))
    return function() return NULL end
end })
local nextAddr = 0x1000
local Base = {}
function Base.IsValid(o) return not o.dead end
function Base.GetAddress(o) if o.dead then touched('dead.GetAddress') end return o.addr end
local function new(kind, t)
    nextAddr = nextAddr + 0x10
    t.addr = nextAddr
    return setmetatable(t, { __index = function(_, k) return kind[k] or Base[k] end })
end
local function method(kind, name, fn)
    kind[name] = function(o, ...)
        if o.dead then touched('dead.' .. name) end
        return fn(o, ...)
    end
end

local Class = {}
local OVERLAY, GRID, CHEATS = new(Class, { name = 'Overlay' }), new(Class, { name = 'GridPanel' }), new(Class, { name = 'DuneCheatManager' })
local CDO = new({}, { MinScale = 1.5, MaxScale = 4.0 })

local Slot = {}
method(Slot, 'SetHorizontalAlignment', function(s, v) s.h = v end)
method(Slot, 'SetVerticalAlignment', function(s, v) s.v = v end)

local Panel = {}
method(Panel, 'IsA', function(p, c) return p.class == c end)
method(Panel, 'AddChildToOverlay', function(p, w)
    if p.class ~= OVERLAY then error('not an overlay') end
    w.parent, w.slot = p, new(Slot, {})
    w.rebuilt = w.rebuilt + 1 -- re-added: the game constructs it again
    return w.slot
end)
local function panel(class) return new(Panel, { class = class }) end

local Tree = {}
method(Tree, 'GetOuter', function(t) return t.outer or NULL end)

local Widget = {}
method(Widget, 'GetOuter', function(w) return w.tree or NULL end)
method(Widget, 'GetFullName', function(w) return w.fullName end)
method(Widget, 'GetParent', function(w) return w.parent or NULL end)
method(Widget, 'RemoveFromParent', function(w) w.parent = nil end)

local Controller = {}
method(Controller, 'IsLocalController', function() return true end)
local function controller() return new(Controller, { widgets = {}, hudDebug = false }) end

-- The cheats, as measured: through the controller's HUD, every widget bound to it flips (the first cheat also flips
-- the HUD's debug flag). They do nothing unless the cheat manager's outer is a controller.
local Cheats, constructed = {}, 0
method(Cheats, 'ToggleOverheadDebugInfoAndDamageNumbers', function(cm)
    if getmetatable(cm.outer) == nil or not cm.outer.widgets then return end
    for _, w in ipairs(cm.outer.widgets) do w.flags.dealt = not w.flags.dealt end
    cm.outer.hudDebug = not cm.outer.hudDebug
end)
method(Cheats, 'ToggleIncomingDamageNumbers', function(cm)
    if not cm.outer.widgets then return end
    for _, w in ipairs(cm.outer.widgets) do w.flags.taken = not w.flags.taken end
end)

-- ---- UE4SS globals ------------------------------------------------------------------------------------------------
local numberClassLoaded, misses = false, 0
local hooks = {}
function RegisterHook(name, fn)
    if not numberClassLoaded then error('no such function (its class is not loaded)') end
    if hooks[name] then error('hooked twice: ' .. name) end
    hooks[name] = fn
    return 1, 2
end
function FText(s) return { text = s } end
function StaticFindObject(path)
    if path == '/Script/UMG.Overlay' then return OVERLAY end
    if path == '/Script/DuneSandbox.DuneCheatManager' then return CHEATS end
    if path:find('Default__W_SingleDamageNumber_C', 1, true) and numberClassLoaded then return CDO end
    misses = misses + 1
    return NULL
end
function StaticConstructObject(class, outer)
    if class ~= CHEATS then return NULL end
    if outer.dead then touched('construct in a dead controller') end
    constructed = constructed + 1
    return new(Cheats, { outer = outer })
end
local all = {}
function FindAllOf(name)
    if name ~= 'W_DamageNumberControllerWidget_C' then return nil end
    return #all > 0 and all or nil -- UE4SS gives nil when there are none
end

-- A HUD layer, as the game builds one at a map load: the widget in the 16:9 grid, both flags off.
local layers = 0
local function hud(pc, o)
    o = o or {}
    layers = layers + 1
    local root = panel(o.rootClass or OVERLAY)
    local layer = new({}, { WidgetTree = new({}, { RootWidget = root }) })
    local w = new(Widget, {
        fullName = 'W_DamageNumberControllerWidget_C /Engine/Transient.W_DuneHUDLayer_C_' .. layers
            .. '.WidgetTree.W_DamageNumberControllerWidget',
        tree = (not o.noTree) and new(Tree, { outer = layer }) or nil,
        parent = panel(GRID), flags = { dealt = false, taken = false }, rebuilt = 0,
        m_PlayerController = { Get = function() return (pc and not pc.dead) and pc or NULL end },
    })
    if pc then pc.widgets[#pc.widgets + 1] = w end
    all[#all + 1] = w
    numberClassLoaded = true -- the number's class loads with the HUD
    return w, root
end
local function apply(text)
    writeFile(iniFile, text)
    shared['NBS/Settings/v1/DamageNumbers/request'] = (shared['NBS/Settings/v1/DamageNumbers/request'] or 0) + 1
end

-- ---- start: no HUD yet (main menu, loading) -----------------------------------------------------------------------
dofile('DamageNumbers/Scripts/main.lua')
check(loop and loop.ms == 500, 'the HUD\'s loop, twice a second')
check(#loops == 2 and loops[2].ms == 100, 'the training dummies\' loop, ten times a second')
check(logged('ready (1.0.2): damage dealt on, damage taken off, size 50%, dummy armor 0%'), 'ready, with the default settings')
tick(3)
check(shared['NBS/Settings/v1/mods'] == 'DamageNumbers;', 'listed in the NBS Settings menu (on its first pass)')
check(constructed == 0 and misses == 0, 'nothing done without a HUD, and no lookup that misses (35 ms each)')

-- The class template is listed too: no controller, left alone.
local template = new(Widget, { fullName = 'W_DamageNumberControllerWidget_C /Game/.../W_DuneHUDLayer.W_DuneHUDLayer_C:WidgetTree.W_DamageNumberControllerWidget',
    flags = { dealt = false, taken = false }, rebuilt = 0, m_PlayerController = { Get = function() return NULL end } })
all[#all + 1] = template
tick()
check(not template.flags.dealt and constructed == 0, 'the template is left alone')

-- ---- a map loads: a HUD with the number widget --------------------------------------------------------------------
local pc1 = controller()
local w1, root1 = hud(pc1)
tick()
check(w1.parent == root1 and w1.slot.h == 0 and w1.slot.v == 0, 'moved into the full-screen overlay, filling it')
check(w1.flags.dealt and not w1.flags.taken and pc1.hudDebug, 'damage dealt on, damage taken off')
check(near(CDO.MinScale, 0.75) and near(CDO.MaxScale, 2), 'new numbers at 50% of the game\'s scales')
check(shared['DamageNumbers/OwnMinScale'] == 1.5 and shared['DamageNumbers/OwnMaxScale'] == 4, 'the game\'s own scales kept')
check(logged('new HUD: full screen yes, size 50%, whole numbers yes'), 'logged')

-- ---- whole numbers: a fresh number's text rounded on its next tick, once ------------------------------------------
local NUMBER = '/Game/Dune/GUI/Widgets/HUD/DamageNumbers/W_SingleDamageNumber.W_SingleDamageNumber_C'
check(hooks[NUMBER .. ':SetNumberData'] and hooks[NUMBER .. ':Tick'], 'hooks on the number\'s SetNumberData and Tick')
local Text = {}
method(Text, 'GetText', function(t) return { ToString = function() return t.s end } end)
method(Text, 'SetText', function(t, ft) t.s = ft.text t.sets = (t.sets or 0) + 1 end)
local function number(text) local n = new({}, { NumberText = new(Text, { s = text }) }) return n, { get = function() return n end } end
local n1, p1 = number('2,509.04 ')
hooks[NUMBER .. ':Tick'](p1)
check(n1.NumberText.s == '2,509.04 ', 'not fresh: left alone')
hooks[NUMBER .. ':SetNumberData'](p1)
hooks[NUMBER .. ':Tick'](p1)
check(n1.NumberText.s == '2,509 ', 'fresh: rounded on its next tick')
n1.NumberText.s = '9,102.145! '
hooks[NUMBER .. ':Tick'](p1)
check(n1.NumberText.s == '9,102.145! ' and n1.NumberText.sets == 1, 'only once per new number')
hooks[NUMBER .. ':SetNumberData'](p1)
hooks[NUMBER .. ':Tick'](p1)
check(n1.NumberText.s == '9,102! ', 'a pooled number given a new one: rounded again')
local n2, p2 = number('0.5 ')
hooks[NUMBER .. ':SetNumberData'](p2)
hooks[NUMBER .. ':Tick'](p2)
check(n2.NumberText.s == '0.5 ' and not n2.NumberText.sets, 'under 1: left alone')
hooks[NUMBER .. ':SetNumberData']({ get = function() return NULL end })
hooks[NUMBER .. ':Tick']({ get = function() return NULL end })
local made = constructed
tick(4)
check(constructed == made and w1.flags.dealt and w1.rebuilt == 1, 'then left as it is: nothing flipped or moved again')

-- ---- settings from the NBS Settings menu, applied at once ---------------------------------------------------------
apply((iniText:gsub('ShowDamageTaken=false', 'ShowDamageTaken=true'):gsub('Size=50', 'Size=25')))
tick(2)
check(near(CDO.MinScale, 0.375) and near(CDO.MaxScale, 1), 'size 25%: the scales checked live')
check(w1.flags.taken and w1.flags.dealt, 'damage taken switched on')
check(shared['NBS/Settings/v1/DamageNumbers/reply']:find('complete', 1, true), 'the menu told it worked')
check(logged('settings applied: damage dealt on, damage taken on, size 25%, dummy armor 0%'), 'logged')

-- ---- the next map: a new controller and HUD; the old layer lingers with a dead controller -------------------------
pc1.dead = true
CDO.MinScale, CDO.MaxScale = 1.5, 4.0 -- had the class been loaded again, its default would be the game's own again
local pc2 = controller()
local w2, root2 = hud(pc2)
tick()
check(w2.parent == root2 and w2.flags.dealt and w2.flags.taken, 'the new HUD set up: full screen, both on')
check(near(CDO.MinScale, 0.375) and near(CDO.MaxScale, 1), 'the size applied again, from the game\'s own scales')
check(w1.flags.dealt and w1.flags.taken, 'the old widget left alone')

-- switching off
apply((iniText:gsub('ShowDamageDealt=true', 'ShowDamageDealt=false'):gsub('ShowDamageTaken=false', 'ShowDamageTaken=true')))
tick(2)
check(not w2.flags.dealt and w2.flags.taken and not pc2.hudDebug, 'damage dealt switched off (and the debug flag with it)')
apply(iniText)
tick(2)
check(w2.flags.dealt and not w2.flags.taken and near(CDO.MaxScale, 2), 'back to the defaults')

-- ---- a HUD the mod can't move: still switched on ------------------------------------------------------------------
pc2.dead = true
local pc3 = controller()
local w3 = hud(pc3, { noTree = true })
tick()
check(w3.flags.dealt and w3.rebuilt == 0, 'no widget tree: not moved, still on')
check(logged('new HUD: full screen NO'), 'logged')
pc3.dead = true
local pc4 = controller()
local w4, root4 = hud(pc4, { rootClass = GRID })
tick()
check(w4.flags.dealt and w4.parent ~= root4 and w4.rebuilt == 0, 'a root that is not an overlay: not moved, still on')

-- ---- the mod started again in the same session: the scales are never scaled twice ----------------------------------
pc4.dead = true
apply((iniText:gsub('Size=50', 'Size=50')))
loops = {}
dofile('DamageNumbers/Scripts/main.lua')
local pc5 = controller()
local w5 = hud(pc5)
tick()
check(w5.flags.dealt and near(CDO.MinScale, 0.75) and near(CDO.MaxScale, 2), 'a restart takes the game\'s scales from the shared variables')

check(#touches == 0, 'no UE4SS method is ever used on a null or dead object (would crash the game)\n' .. (touches[1] or ''))
print = function(...) io.stdout:write(table.concat({ ... }, '\t') .. '\n') end
print(passed .. ' checks passed')
os.remove(iniFile)
