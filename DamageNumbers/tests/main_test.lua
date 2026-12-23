-- Offline test of DamageNumbers/Scripts/main.lua against a fake UE4SS and a fake game, built from what was measured on
-- 2026-11-29 and 2026-12-23: each HUD layer's number widget sits, hidden, in the layer's 16:9 box (a grid panel) under the
-- layer's root overlay; the game tells the controller of each hit with two calls, which can be hooked; new numbers take
-- their scales from the class default (1.5 / 4); old HUD layers linger in FindAllOf with a dead controller; the class
-- template has no controller at all.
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
local OVERLAY, GRID = new(Class, { name = 'Overlay' }), new(Class, { name = 'GridPanel' })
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
method(Widget, 'GetVisibility', function(w) return w.visibility end)
method(Widget, 'SetVisibility', function(w, v) w.visibility = v w.shown = (w.shown or 0) + 1 end)
-- the game's own function: a number with the values the widget holds at that moment (none for an amount of 0)
method(Widget, 'CreateDamageNumberWidget', function(w, color, amount, offset)
    if amount == 0 then return end
    local c, at = color.SpecifiedColor, w.LocalHitLocation
    w.drawn[#w.drawn + 1] = string.format('%s at %d,%d,%d%+d color %.2f,%.2f,%.2f%s%s%s', amount, at.X, at.Y, at.Z, offset, c.r, c.G, c.B,
        w['Local Was Crit'] and ' crit' or '', w['Local Was Shielded'] and ' shielded' or '', w['Local Incoming Damage'] and ' taken' or '')
end)

local Controller = {}
method(Controller, 'IsLocalController', function() return true end)
local function controller() return new(Controller, {}) end

-- ---- UE4SS globals ------------------------------------------------------------------------------------------------
local numberClassLoaded, misses = false, 0
local hooks = {}
function RegisterHook(name, fn)
    if hooks[name] then error('hooked twice: ' .. name) end
    hooks[name] = fn
    return 1, 2
end
local all = {}
function StaticFindObject(path)
    if path == '/Script/UMG.Overlay' then return OVERLAY end
    if path:find('Default__W_SingleDamageNumber_C', 1, true) and numberClassLoaded then return CDO end
    for _, w in ipairs(all) do if not w.gone and w.fullName:match('^%S+ (.+)$') == path then return w end end
    misses = misses + 1
    return NULL
end
function FindAllOf(name)
    if name ~= 'W_DamageNumberControllerWidget_C' then return nil end
    return #all > 0 and all or nil -- UE4SS gives nil when there are none
end

-- A HUD layer, as the game builds one at a map load: the widget in the 16:9 grid, hidden.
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
        parent = panel(GRID), visibility = 1, drawn = {}, rebuilt = 0,
        m_PlayerController = { Get = function() return (pc and not pc.dead) and pc or NULL end },
    })
    all[#all + 1] = w
    numberClassLoaded = true -- the number's class loads with the HUD
    return w, root
end
local function apply(text)
    writeFile(iniFile, text)
    shared['NBS/Settings/v1/DamageNumbers/request'] = (shared['NBS/Settings/v1/DamageNumbers/request'] or 0) + 1
end

-- A hit, as the game reports it: the hooked call's parameters, each read with get().
local DEALT, TAKEN = '/Script/DuneSandbox.DunePlayerController:ClientDealtDamage', '/Script/DuneSandbox.DunePlayerController:ClientReceiveDamage'
local DamageType = {}
method(DamageType, 'GetCDO', function(t) return t.cdo end)
local HEAT = new(DamageType, { cdo = new({}, { m_DamageNumberColor = { R = 255, G = 170, B = 108, A = 255 } }) })
local function hit(fn, amount, o)
    o = o or {}
    local function p(v) return { get = function() return v end } end
    hooks[fn](p(NULL), p({ X = 10, Y = 20, Z = 30 }), p(amount), p(o.crit or false), p(o.shielded or false), p(o.type or HEAT), p(o.shield or 0.0))
end

-- ---- start: no HUD yet (main menu, loading) -----------------------------------------------------------------------
dofile('DamageNumbers/Scripts/main.lua')
check(loop and loop.ms == 500, 'the HUD\'s loop, twice a second')
check(#loops == 2 and loops[2].ms == 100, 'the training dummies\' loop, ten times a second')
check(logged('ready (1.0.3): damage dealt on, damage taken off, size 50%, dummy armor 0%'), 'ready, with the default settings')
tick(3)
check(shared['NBS/Settings/v1/mods'] == 'DamageNumbers;', 'listed in the NBS Settings menu (on its first pass)')
check(next(hooks) == nil and misses == 0, 'nothing done without a HUD, and no lookup that misses (35 ms each)')

-- The class template is listed too: no controller, left alone.
local template = new(Widget, { fullName = 'W_DamageNumberControllerWidget_C /Game/.../W_DuneHUDLayer.W_DuneHUDLayer_C:WidgetTree.W_DamageNumberControllerWidget',
    visibility = 1, rebuilt = 0, m_PlayerController = { Get = function() return NULL end } })
all[#all + 1] = template
tick()
check(template.visibility == 1 and next(hooks) == nil, 'the template is left alone')

-- ---- a map loads: a HUD with the number widget --------------------------------------------------------------------
local pc1 = controller()
local w1, root1 = hud(pc1)
tick()
check(w1.parent == root1 and w1.slot.h == 0 and w1.slot.v == 0, 'moved into the full-screen overlay, filling it')
check(w1.visibility == 3, 'shown, and never in the mouse\'s way')
check(near(CDO.MinScale, 0.75) and near(CDO.MaxScale, 2), 'new numbers at 50% of the game\'s scales')
check(shared['DamageNumbers/OwnMinScale'] == 1.5 and shared['DamageNumbers/OwnMaxScale'] == 4, 'the game\'s own scales kept')
check(logged('new HUD: full screen yes, size 50%, hits yes'), 'logged')

-- ---- hits: one number each ---------------------------------------------------------------------------------------
check(hooks[DEALT] and hooks[TAKEN], 'both of the game\'s hit calls hooked')
hit(DEALT, 106.275)
check(#w1.drawn == 1 and w1.drawn[1] == '106.0 at 10,20,30+30 color 1.00,0.67,0.42', 'one hit, one whole number, in the damage type\'s color')
hit(DEALT, 2509.5, { crit = true })
check(w1.drawn[2] == '2510.0 at 10,20,30+30 color 1.00,0.67,0.42 crit', 'a crit, rounded half up')
hit(DEALT, 648.75, { shielded = true, shield = 105.25 })
check(#w1.drawn == 4 and w1.drawn[3]:find('^649.0 .* shielded$') and w1.drawn[4] == '105.0 at 10,20,30-30 color 0.00,0.00,1.00 shielded',
    'a shield\'s part is a second number, blue, on the other side')
hit(DEALT, 0.0, { shielded = true, shield = 50.0 })
check(#w1.drawn == 5 and w1.drawn[5]:find('^50.0 '), 'all of it on the shield: only the shield\'s number')
hit(DEALT, 0.5)
check(w1.drawn[6]:find('^0.5 '), 'under 1: the decimals kept')
hit(DEALT, 7.0, { type = NULL })
check(w1.drawn[7]:find('color 1.00,1.00,1.00', 1, true), 'no damage type: white')
hit(TAKEN, 12.0)
check(#w1.drawn == 7, 'damage taken is off')
w1.visibility = 1
tick()
check(w1.visibility == 3 and w1.shown == 2, 'hidden by the game: shown again')
tick(4)
check(w1.shown == 2 and w1.rebuilt == 1, 'then left as it is: nothing set or moved again')

-- ---- settings from the NBS Settings menu, applied at once ---------------------------------------------------------
apply((iniText:gsub('ShowDamageTaken=false', 'ShowDamageTaken=true'):gsub('Size=50', 'Size=25')))
tick(2)
check(near(CDO.MinScale, 0.375) and near(CDO.MaxScale, 1), 'size 25%: the scales checked live')
hit(TAKEN, 12.5)
check(w1.drawn[8] == '13.0 at 10,20,30+30 color 1.00,0.67,0.42 taken', 'damage taken switched on')
check(shared['NBS/Settings/v1/DamageNumbers/reply']:find('complete', 1, true), 'the menu told it worked')
check(logged('settings applied: damage dealt on, damage taken on, size 25%, dummy armor 0%'), 'logged')

-- ---- the next map: a new controller and HUD; the old layer lingers with a dead controller -------------------------
pc1.dead = true
CDO.MinScale, CDO.MaxScale = 1.5, 4.0 -- had the class been loaded again, its default would be the game's own again
w1.gone = true
local before = misses
hit(DEALT, 5.0) hit(DEALT, 5.0) hit(DEALT, 5.0)
check(#w1.drawn == 8 and misses == before + 1, 'hits while the map is left: nothing drawn, one lookup that misses')
local pc2 = controller()
local w2, root2 = hud(pc2)
tick()
hit(DEALT, 5.0) hit(TAKEN, 6.0)
check(w2.parent == root2 and w2.visibility == 3 and #w2.drawn == 2, 'the new HUD set up: full screen, both kinds drawn on it')
check(near(CDO.MinScale, 0.375) and near(CDO.MaxScale, 1), 'the size applied again, from the game\'s own scales')
check(#w1.drawn == 8 and w1.shown == 2, 'the old widget left alone')

-- switching off
apply((iniText:gsub('ShowDamageDealt=true', 'ShowDamageDealt=false'):gsub('ShowDamageTaken=false', 'ShowDamageTaken=true')))
tick(2)
hit(DEALT, 5.0) hit(TAKEN, 6.0)
check(#w2.drawn == 3 and w2.drawn[3]:find('taken'), 'damage dealt switched off')
apply(iniText)
tick(2)
hit(DEALT, 5.0) hit(TAKEN, 6.0)
check(#w2.drawn == 4 and not w2.drawn[4]:find('taken') and near(CDO.MaxScale, 2), 'back to the defaults')

-- ---- a HUD the mod can't move: still drawn on ---------------------------------------------------------------------
pc2.dead = true
local pc3 = controller()
local w3 = hud(pc3, { noTree = true })
tick()
hit(DEALT, 5.0)
check(#w3.drawn == 1 and w3.rebuilt == 0, 'no widget tree: not moved, still drawn on')
check(logged('new HUD: full screen NO'), 'logged')
pc3.dead = true
local pc4 = controller()
local w4, root4 = hud(pc4, { rootClass = GRID })
tick()
hit(DEALT, 5.0)
check(#w4.drawn == 1 and w4.parent ~= root4 and w4.rebuilt == 0, 'a root that is not an overlay: not moved, still drawn on')

-- ---- the mod started again in the same session: the scales are never scaled twice ----------------------------------
pc4.dead = true
apply((iniText:gsub('Size=50', 'Size=50')))
loops, hooks = {}, {}
dofile('DamageNumbers/Scripts/main.lua')
local pc5 = controller()
local w5 = hud(pc5)
tick()
check(w5.visibility == 3 and near(CDO.MinScale, 0.75) and near(CDO.MaxScale, 2), 'a restart takes the game\'s scales from the shared variables')

check(#touches == 0, 'no UE4SS method is ever used on a null or dead object (would crash the game)\n' .. (touches[1] or ''))
print = function(...) io.stdout:write(table.concat({ ... }, '\t') .. '\n') end
print(passed .. ' checks passed')
os.remove(iniFile)
