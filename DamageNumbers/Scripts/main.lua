-- Damage Numbers (single-player): floating numbers where your hits land, showing the damage each did, and optionally
-- the damage you take, at a size of your choice. They are the game's own numbers, which it ships switched off.
--
-- How (measured in game through the DevBridge and read in the game's files, 2026-11-29 and 2026-12-23, build 27483329;
-- MODDING-NOTES "Damage numbers"):
-- - Every HUD layer has a W_DamageNumberControllerWidget_C, which draws the numbers (a W_SingleDamageNumber_C each, up for
--   2.5 s). The game would hand it every hit itself, but only while two flags of its are on, which only developer cheats
--   flip. They stay OFF: that way every hit is drawn three times, and each drawing walks all the numbers up, copying their
--   list twice a step. Nine people burning (130 hits a second) went from 52 frames a second to 3.
-- - The game tells the player's controller of every hit with ClientDealtDamage and ClientReceiveDamage. The mod hooks the
--   two and has the widget draw each hit once, with its own CreateDamageNumberWidget: 130 a second then cost 9 frames.
--   The colors are the game's: the damage type's m_DamageNumberColor, and blue for what a shield took.
-- - The game writes up to three decimals ("2,509.04"), none for a whole amount: the mod hands it the amount rounded.
-- - The game keeps its HUD in a 16:9 box in the middle of wider screens, but places the numbers in full-screen
--   coordinates: on a 32:9 screen they landed a quarter of the screen right of their target. The mod moves the widget
--   out of the box into the HUD layer's full-screen root overlay, where the two agree on any screen shape.
-- - A number scales itself every frame by its distance, between its MinScale (1.5, at 30 m and beyond) and MaxScale
--   (4, up close). New numbers take those from their class default, so the size setting scales the class default's two
--   values, from the game's own (kept in UE4SS shared variables, so a mod restart never scales them twice).
-- - Training Dummies (Scripts/dummies.lua): a WiseCore piece in the build menu's Special section, with a hidden soldier
--   inside each placed one that takes the hits and never dies or moves; its armor is a setting.
-- Settings: mod.ini, the launcher's gear, or the NBS Settings menu (F10), which applies them at once.
-- Cost: 0.1 ms a hit; twice a second, a listing of the number widgets (0.35 ms); once a second a listing of the placed
-- dummies, and ten times a second a look at each dummy's body. No UObject is kept between passes, except native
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
local NUMBER_DEFAULT = '/Game/Dune/GUI/Widgets/HUD/DamageNumbers/W_SingleDamageNumber.Default__W_SingleDamageNumber_C'
local HITS = { dealt = '/Script/DuneSandbox.DunePlayerController:ClientDealtDamage',
    taken = '/Script/DuneSandbox.DunePlayerController:ClientReceiveDamage' }
local OVERLAY = '/Script/UMG.Overlay'
local FILL = 0               -- EHorizontalAlignment and EVerticalAlignment: Fill
local SHOWN = 3              -- ESlateVisibility: HitTestInvisible (seen, never in the mouse's way)
local ASIDE = 30             -- a number's place off the hit, in cm on each axis; a shield's goes to the other side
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
local widgets = {} -- the number widgets set up so far, by full name (unique to each HUD layer)
local current     -- the path of the one on screen: the hits are drawn on it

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

-- One hit, drawn as one number, and a second one in blue for what a shield took. A path that no longer leads to a widget (a
-- map being left) is dropped, not looked up again: a miss costs 35 ms.
local function draw(which, hit)
    if not cfg[which] or not current then return end
    local w = call(function() return StaticFindObject(current) end)
    if not valid(w) then current = nil return end
    w.LocalHitLocation = hit.at
    w['Local Was Crit'], w['Local Was Shielded'], w['Local Incoming Damage'] = hit.crit, hit.shielded, which == 'taken'
    w:CreateDamageNumberWidget(rules.color(hit.color), rules.whole(hit.amount), ASIDE)
    if hit.shield ~= 0 then w:CreateDamageNumberWidget(rules.color(rules.SHIELD), rules.whole(hit.shield), -ASIDE) end
end

-- The damage type's color for its numbers (0 to 255 each), or nil.
local function colorOf(damageType)
    local cdo = valid(damageType) and call(function() return damageType:GetCDO() end)
    local c = valid(cdo) and call(function() return cdo.m_DamageNumberColor end)
    return c and call(function() return { r = c.R, g = c.G, b = c.B } end)
end

-- The game's two calls that tell the player's controller of a hit. Hooked once, with the first HUD.
local hooked, lastHitError = {}, nil
local function hookHits()
    for which, fn in pairs(HITS) do
        hooked[which] = hooked[which] or pcall(RegisterHook, fn, function(_, at, amount, crit, shielded, damageType, shield)
            local ok, err = pcall(function()
                local v = at:get()
                draw(which, { at = { X = v.X, Y = v.Y, Z = v.Z }, amount = amount:get(), crit = crit:get(), shielded = shielded:get(),
                    color = colorOf(damageType:get()), shield = shield:get() })
            end)
            if not ok and err ~= lastHitError then log('a hit could not be shown: ' .. tostring(err)) lastHitError = err end
        end)
    end
    return hooked.dealt and hooked.taken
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

-- Every live number widget of the local player: a new one (a map load) goes full screen, gets the size and is shown.
local function pass()
    for _, w in ipairs(call(function() return FindAllOf(WIDGET) end) or {}) do
        if valid(w) then
            local pc = call(function() return w.m_PlayerController:Get() end)
            if valid(pc) and call(function() return pc:IsLocalController() end) == true then
                local key = call(function() return w:GetFullName() end)
                if key then
                    current = key:match('^%S+ (.+)$')
                    if not widgets[key] then
                        widgets[key] = true
                        local full, sized, hits = fullScreen(w), applySize(), hookHits()
                        log(string.format('new HUD: full screen %s, size %s, hits %s (%s)', full and 'yes' or 'NO',
                            sized and (cfg.size .. '%') or 'NOT SET', hits and 'yes' or 'NO', settingsText()))
                    end
                    -- The game builds it hidden, and hides it whenever both of its flags are off.
                    if call(function() return w:GetVisibility() end) ~= SHOWN then pcall(function() w:SetVisibility(SHOWN) end) end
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
    return true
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
