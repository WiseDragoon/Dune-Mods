-- Damage Numbers (single-player): floating numbers where your hits land, showing the damage each did, and optionally
-- the damage you take, at a size of your choice. They are the game's own numbers, which it ships switched off.
--
-- How (measured in game through the DevBridge and read in the exe, 2026-11-29, build 26592269; MODDING-NOTES "Damage
-- numbers"):
-- - Every HUD layer has a W_DamageNumberControllerWidget_C. The game hands it every hit the player deals and takes
--   (amount, where it landed, crit, shield, the damage type's color), and it draws a W_SingleDamageNumber_C there, but
--   only while its two flags are on (dealt, taken). Only the developer cheats
--   DuneCheatManager:ToggleOverheadDebugInfoAndDamageNumbers and ToggleIncomingDamageNumbers flip them (through the
--   HUD), and the game builds a new HUD layer with both off at every map load. So the mod flips them on each new
--   widget, with a cheat manager it builds inside the widget's player controller. The first cheat also flips a debug
--   flag of the HUD's; nothing was seen to change with it.
-- - The game keeps its HUD in a 16:9 box in the middle of wider screens, but places the numbers in full-screen
--   coordinates: on a 32:9 screen they landed a quarter of the screen right of their target. The mod moves the widget
--   out of the box into the HUD layer's full-screen root overlay, where the two agree on any screen shape.
-- - A number scales itself every frame by its distance, between its MinScale (1.5, at 30 m and beyond) and MaxScale
--   (4, up close). New numbers take those from their class default, so the size setting scales the class default's two
--   values, from the game's own (kept in UE4SS shared variables, so a mod restart never scales them twice).
-- - A quirk left alone: the widget binds itself to the player's damage events twice, and once more when it is moved,
--   so the game draws each number 3 times, exactly on top of each other (one number on screen).
-- - Training Dummies (Scripts/dummies.lua): a WiseCore piece in the build menu's Special section, with a hidden soldier
--   inside each placed one that takes the hits and never dies or moves; its armor is a setting.
-- Settings: mod.ini, the launcher's gear, or the NBS Settings menu (F10), which applies them at once.
-- Cost: twice a second, a listing of the number widgets (0.35 ms); once a second a listing of the placed dummies, and
-- ten times a second a look at each dummy's body. No UObject is kept between passes, except native
-- class objects, which the engine never frees.
--
-- RULE (from the Elevator, and a DevBridge probe that crashed the game while this was researched): check valid(o)
-- before using any object from a property, a lookup or a function's return. UE4SS's GetFName, GetClass and GetOuter on
-- a null object crash the game, and pcall cannot catch that.
local TAG = '[DamageNumbers] '
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local rules = dofile(ROOT .. '/Scripts/numbers.lua')
local NBS = dofile(ROOT .. '/Scripts/nbs_settings_client.lua')
local dummies = dofile(ROOT .. '/Scripts/dummies.lua')

local WIDGET = 'W_DamageNumberControllerWidget_C'
local NUMBER_CLASS = '/Game/Dune/GUI/Widgets/HUD/DamageNumbers/W_SingleDamageNumber.W_SingleDamageNumber_C'
local NUMBER_DEFAULT = '/Game/Dune/GUI/Widgets/HUD/DamageNumbers/W_SingleDamageNumber.Default__W_SingleDamageNumber_C'
local CHEATS = '/Script/DuneSandbox.DuneCheatManager'
local OVERLAY = '/Script/UMG.Overlay'
local FILL = 0               -- EHorizontalAlignment and EVerticalAlignment: Fill
local EVERY_MS = 500         -- the HUD is looked at this often
local OWN_MIN, OWN_MAX = 'DamageNumbers/OwnMinScale', 'DamageNumbers/OwnMaxScale' -- shared: the game's own scales

local function log(text) print(TAG .. text .. '\n') end
local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o) -- a live UObject (UE4SS userdata, or a test double with IsValid)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function addressOf(o) return call(function() return o:GetAddress() end) end

-- Native class objects: the engine never frees them, so they are found once and kept.
local classes = {}
local function class(path)
    if classes[path] then return classes[path] end
    local c = call(function() return StaticFindObject(path) end)
    if valid(c) then classes[path] = c return c end
end

-- ---- settings (mod.ini, edited in the launcher or the NBS Settings menu) ------------------------------------------
local function readIni(path)
    local values = {}
    local f = io.open(path, 'r')
    if not f then return values end
    local section = ''
    for line in f:lines() do
        line = line:match('^%s*(.-)%s*$')
        local name = line:match('^%[(.-)%]$')
        if name then
            section = name
        elseif section == 'DamageNumbers' and line ~= '' and not line:match('^[;#]') then
            local k, v = line:match('^(.-)%s*=%s*(.-)$')
            if k then values[k] = v end
        end
    end
    f:close()
    return values
end

local cfg
local function loadSettings() cfg = rules.settings(readIni(ROOT .. '/mod.ini')) end
local function settingsText()
    return string.format('damage dealt %s, damage taken %s, size %d%%, dummy armor %d%%', cfg.dealt and 'on' or 'off',
        cfg.taken and 'on' or 'off', cfg.size, cfg.armor)
end

-- ---- the game's side ---------------------------------------------------------------------------------------------
local widgets = {} -- the number widgets set up so far, by full name (unique to each HUD layer): { on = { dealt, taken } }

-- The game's own scales: from the shared variables once read, else from the class default (before this mod changes it).
local function ownScales(cdo)
    local own = rules.own(call(function() return ModRef:GetSharedVariable(OWN_MIN) end),
        call(function() return ModRef:GetSharedVariable(OWN_MAX) end))
    if own then return own end
    own = rules.own(call(function() return cdo.MinScale end), call(function() return cdo.MaxScale end))
    if own then
        pcall(function() ModRef:SetSharedVariable(OWN_MIN, own.min) end)
        pcall(function() ModRef:SetSharedVariable(OWN_MAX, own.max) end)
    end
    return own
end

-- The size setting, onto the scales new numbers start with. Only while a HUD is up: the number's class is loaded with
-- it, and a lookup that misses costs 35 ms.
local function applySize()
    local cdo = call(function() return StaticFindObject(NUMBER_DEFAULT) end)
    if not valid(cdo) then return false end
    local own = ownScales(cdo)
    if not own then return false end
    local s = rules.scales(own, cfg.size)
    return pcall(function() cdo.MinScale, cdo.MaxScale = s.min, s.max end)
end

-- Whole numbers: the game writes up to three decimals ("2,509.04"). A hook can't change a Blueprint call's values in
-- this UE4SS (it gets a copy: tried live), so the text is rewritten instead: SetNumberData marks a number as fresh, and
-- its next Tick, before it is drawn, rounds its text (numbers.lua, wholeText). Registered once the number's class is
-- loaded (with the first HUD). Cost: a table lookup per number on screen per frame.
local fresh = {} -- number widgets given a new number since their last tick, by address
local hooked = {}
local function hook(fn, callback)
    if hooked[fn] then return true end
    hooked[fn] = pcall(RegisterHook, NUMBER_CLASS .. ':' .. fn, function(self)
        pcall(callback, call(function() return self:get() end))
    end)
    return hooked[fn]
end
local function wholeNumbers()
    local marked = hook('SetNumberData', function(w)
        local a = valid(w) and addressOf(w)
        if a then fresh[a] = true end
    end)
    local rounded = hook('Tick', function(w)
        local a = valid(w) and addressOf(w)
        if not a or not fresh[a] then return end
        fresh[a] = nil
        local text = call(function() return w.NumberText end)
        if not valid(text) then return end
        local whole = rules.wholeText(call(function() return text:GetText():ToString() end))
        if whole then text:SetText(FText(whole)) end
    end)
    return marked and rounded
end

-- Out of the HUD's 16:9 box, into the HUD layer's full-screen root overlay, filling it. True once it is there.
local function fullScreen(w)
    local tree = call(function() return w:GetOuter() end)
    if not valid(tree) then return false end
    local layer = call(function() return tree:GetOuter() end)
    if not valid(layer) then return false end
    local layerTree = call(function() return layer.WidgetTree end)
    if not valid(layerTree) then return false end
    local root = call(function() return layerTree.RootWidget end)
    local overlay = class(OVERLAY)
    if not valid(root) or not overlay or not call(function() return root:IsA(overlay) end) then return false end
    local parent = call(function() return w:GetParent() end)
    if valid(parent) and addressOf(parent) == addressOf(root) then return true end
    if not pcall(function() w:RemoveFromParent() end) then return false end
    local slot = call(function() return root:AddChildToOverlay(w) end)
    if not valid(slot) then return false end
    pcall(function() slot:SetHorizontalAlignment(FILL) end)
    pcall(function() slot:SetVerticalAlignment(FILL) end)
    return true
end

-- One of the game's two switches, through a cheat manager inside the widget's player controller (the cheat wants a
-- live object whose outer is the controller). True if the cheat ran.
local function flip(pc, which)
    local cheats = class(CHEATS)
    if not cheats then return false end
    local cm = call(function() return StaticConstructObject(cheats, pc) end)
    if not valid(cm) then return false end
    return pcall(function()
        if which == 'dealt' then cm:ToggleOverheadDebugInfoAndDamageNumbers() else cm:ToggleIncomingDamageNumbers() end
    end)
end

-- Every live number widget of the local player: a new one (a map load) goes full screen and gets the size, and each
-- gets its switches flipped to the settings.
local function pass()
    for _, w in ipairs(call(function() return FindAllOf(WIDGET) end) or {}) do
        if valid(w) then
            local pc = call(function() return w.m_PlayerController:Get() end)
            if valid(pc) and call(function() return pc:IsLocalController() end) == true then
                local key = call(function() return w:GetFullName() end)
                if key then
                    local st = widgets[key]
                    if not st then
                        st = { on = { dealt = false, taken = false } }
                        widgets[key] = st
                        local full, sized = fullScreen(w), applySize()
                        fresh = {}
                        local whole = sized and wholeNumbers()
                        log(string.format('new HUD: full screen %s, size %s, whole numbers %s (%s)', full and 'yes' or 'NO',
                            sized and (cfg.size .. '%') or 'NOT SET', whole and 'yes' or 'NO', settingsText()))
                    end
                    for _, which in ipairs(rules.flips(st.on, cfg)) do
                        if flip(pc, which) then st.on[which] = not st.on[which]
                        else log('could not switch the ' .. which .. ' numbers ' .. (cfg[which] and 'on' or 'off')) end
                    end
                end
            end
        end
    end
end

-- The mod's version and author, from mod.json.
local function manifest()
    local f = io.open(ROOT .. '/mod.json', 'r')
    local text = f and f:read('a') or ''
    if f then f:close() end
    return { version = text:match('"version"%s*:%s*"([^"]*)"') or '?', author = text:match('"author"%s*:%s*"([^"]*)"') or '' }
end

-- ---- start -------------------------------------------------------------------------------------------------------
loadSettings()
local about = manifest()
-- mod.ini changed (the NBS Settings menu or Mod Settings wrote it): read it again and apply it.
local function applySettings()
    loadSettings()
    applySize()
    dummies.setArmor(cfg.armor)
    log('settings applied: ' .. settingsText())
    return true -- the switches follow in the next pass
end
local menu = NBS.new({
    id = 'DamageNumbers', name = 'Damage Numbers', version = about.version, author = about.author,
    folder = ROOT:match('([^/]+)$'), ini = 'mod.ini', onApply = applySettings,
})
pcall(menu.status, menu, 'on', '')
-- Mod Settings (NckDotCom's menu), when installed: same file, same apply.
pcall(function() dofile(ROOT .. '/Scripts/mod_settings_link.lua').start({ id = 'DamageNumbers', root = ROOT, log = log,
    onApply = applySettings }) end)

local lastError, errors, linkFailed = nil, 0, false
LoopInGameThreadWithDelay(EVERY_MS, function()
    local ok, err = pcall(pass)
    if not ok then
        errors = errors + 1
        if err ~= lastError or errors % 120 == 1 then
            log('error (' .. errors .. '): ' .. tostring(err))
            pcall(menu.warn, menu, tostring(err))
        end
        lastError = err
    end
    local linked, why = pcall(menu.step, menu)
    if not linked and not linkFailed then
        linkFailed = true
        log('NBS Settings link error: ' .. tostring(why))
    end
end)

dummies.start({ log = log, armor = cfg.armor })

log(string.format('ready (%s): %s', about.version, settingsText()))
