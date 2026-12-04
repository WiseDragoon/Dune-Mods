-- Mod Settings link 1.1 (dune-mods; ours, free to copy and change).
-- Lists this mod in Mod Settings (NckDotCom's in-game settings menu, https://www.nexusmods.com/duneawakening/mods/34),
-- when that mod is installed, through its public API: ModSettings/Scripts/api.lua, loaded from Mod Settings' own folder,
-- never copied. Mod Settings writes mod.ini itself, then calls onApply, which re-reads the file: the same path the
-- launcher's gear and the NBS Settings menu take. Without Mod Settings this does nothing.
--
-- 1.1: NBS Settings (the F10 menu) lists Mod Settings' mods too. After writing a mod's mod.ini it asks the mod to apply
-- through Mod Settings' shared variables, with request-menu 'nbs' and no payload. Mod Settings' own provider answers
-- requests only after a click on one of its Apply buttons, then refuses that menu ("Invalid settings menu"), so the
-- request stayed open and every later Mod Settings save was refused ("Previous settings change is still being applied";
-- DragBuild 0.3.0, 2026-12-03). The link answers NBS's requests itself: onApply('nbs'), then the reply and the ack.
--
-- Its API wants a WPS Framework app, and our mods have none. `newApp` below gives the calls api.lua 1.0.0 makes (id,
-- log, status, ready, gate('reflected'), defer, retry, hook) on plain UE4SS. If a later api.lua needs more, its
-- registration fails, the log says why, and only the menu entry is lost.
--
-- Use (the canonical copy is shared/mod_settings_link.lua; every mod ships it unchanged, tools/mod_settings_link_test.lua
-- checks that):
--   local link = dofile(ROOT .. '/Scripts/mod_settings_link.lua')
--   link.start({ id = 'MyMod', root = ROOT, log = log, onApply = function(menu) reload() return true end })
-- onApply returns true, or false and a reason, which Mod Settings shows. The mod.ini needs a [section], and only keys
-- with `; @type` integer / number / boolean / keybind are listed.
local M = { VERSION = '1.1' }

local API_VERSION = '1.0.0' -- the Mod Settings API this was written against (its api.lua's VERSION)
local CONTROLLER = '/Script/DuneSandbox.DunePlayerController'
local SHARED = 'NckDotCom/ModSettings/v2/' -- Mod Settings' shared variables (its transport.lua)

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local function exists(path)
    local f = io.open(path, 'rb')
    if f then f:close() end
    return f ~= nil
end

-- The few calls of a WPS Framework app that Mod Settings' api.lua and transport.lua make, on plain UE4SS.
function M.newApp(id, log)
    local app = { id = id }
    local status = { code = 'starting' }
    local function token(onCancel)
        local t = { active = true }
        function t:cancel()
            if self.active then
                self.active = false
                if onCancel then pcall(onCancel) end
            end
            return true
        end
        return t
    end

    function app:log(level, text) log('Mod Settings ' .. tostring(level) .. ': ' .. tostring(text)) end

    function app:status(code, message)
        if code then status = type(code) == 'table' and code or { code = code, message = message } end
        return status
    end

    -- The game's own classes are loaded (a native class: found once, it never goes away).
    function app:ready()
        local ok, c = pcall(StaticFindObject, CONTROLLER)
        return ok and valid(c)
    end

    -- A player in a loaded world: { controller, pawn }, or nil at the main menu.
    function app:gate(kind)
        if kind ~= nil and kind ~= 'reflected' then return nil end
        local ok, found = pcall(function()
            for _, pc in ipairs(FindAllOf('DunePlayerController') or {}) do
                if valid(pc) and pc:IsLocalController() then
                    local pawn = pc.Pawn
                    if valid(pawn) then return { controller = pc, pawn = pawn } end
                end
            end
        end)
        return ok and found or nil
    end

    function app:defer(ms, callback)
        assert(type(ms) == 'number' and ms >= 0 and type(callback) == 'function', 'Invalid deferred operation')
        local t = token()
        ExecuteInGameThreadWithDelay(math.floor(ms), function()
            if not t.active then return end
            t.active = false
            local ok, why = pcall(callback)
            if not ok then app:log('error', why) end
        end)
        return t
    end

    -- probe() every interval_ms until it is true (then on_ready), it errors (on_error) or max_attempts pass (on_timeout).
    function app:retry(o)
        assert(type(o.max_attempts) == 'number' and o.max_attempts >= 1, 'Bounded retry required')
        local pending, tries = nil, 0
        local task = token(function() if pending then pending:cancel() end end)
        local function fail(why)
            if o.on_error then pcall(o.on_error, why) else app:log('error', why) end
        end
        local function step()
            if not task.active then return end
            tries = tries + 1
            local ok, ready = pcall(o.probe)
            if not ok then
                task:cancel()
                fail(ready)
            elseif ready then
                task:cancel()
                local worked, why = pcall(o.on_ready)
                if not worked then fail(why) end
            elseif tries >= o.max_attempts then
                task:cancel()
                if o.on_timeout then pcall(o.on_timeout) end
            else
                pending = app:defer(o.interval_ms or 500, step)
            end
        end
        pending = app:defer(o.interval_ms or 500, step)
        return task
    end

    -- A hook on a native function (/Script/...), undone by the returned token's cancel().
    function app:hook(path, callback, options)
        if options and options.kind ~= nil and options.kind ~= 'native' then
            return nil, { message = 'Only native hooks are supported' }
        end
        local found, fn = pcall(StaticFindObject, path)
        if path:sub(1, 8) ~= '/Script/' or not found or not valid(fn) then
            return nil, { message = 'Function not found: ' .. path }
        end
        local t
        local ok, pre, post = pcall(RegisterHook, path, function(...)
            if t and not t.active then return end
            local worked, why = pcall(callback, ...)
            if not worked then app:log('error', why) end
        end)
        if not ok then return nil, { message = tostring(pre) } end
        t = token(function() UnregisterHook(path, pre, post) end)
        return t
    end

    return app
end

local function jsonText(s)
    return '"' .. tostring(s):gsub('[%z\1-\31\\"]', function(c) return string.format('\\u%04x', c:byte()) end) .. '"'
end

-- Answers NBS Settings' requests for this mod (see 1.1 above), every quarter of a second while the mod runs. Requests
-- from Mod Settings' own menu (request-menu main or ingame) are left to Mod Settings' provider. Returns a function that
-- stops it.
function M.answerNbs(app, id, onApply)
    local active = true
    local function get(k)
        local ok, v = pcall(function() return ModRef:GetSharedVariable(SHARED .. id .. '/' .. k) end)
        return ok and v or nil
    end
    local function set(k, v) pcall(function() ModRef:SetSharedVariable(SHARED .. id .. '/' .. k, v) end) end
    local function tick()
        if not active then return end
        local request, ack = tonumber(get('request')) or 0, tonumber(get('ack')) or 0
        if request ~= ack and get('request-menu') == 'nbs' then
            local ok, applied, why = pcall(onApply, 'nbs')
            if ok and applied ~= false then
                set('reply', '{"state":"complete","value":{"saved":true}}')
            else
                local message = not ok and tostring(applied) or tostring(why or 'could not apply the settings')
                set('reply', '{"error":{"message":' .. jsonText(message) .. '},"state":"failed"}')
            end
            set('ack', request)
        end
        app:defer(250, tick)
    end
    app:defer(250, tick)
    return function() active = false end
end

-- Registers the mod with Mod Settings if it is installed. Returns the registration (it finishes on its own once the
-- game is ready), or nil and why not.
function M.start(o)
    assert(type(o) == 'table' and type(o.id) == 'string' and type(o.root) == 'string', 'mod_settings_link: id, root')
    local log = o.log or function(text) print('[' .. o.id .. '] ' .. text .. '\n') end
    local mods = o.root:gsub('\\', '/'):match('^(.*)/[^/]+$')
    local apiPath = mods and (mods .. '/ModSettings/Scripts/api.lua')
    if not apiPath or not exists(apiPath) then return nil, 'Mod Settings is not installed' end
    local loaded, api = pcall(dofile, apiPath)
    if not loaded or type(api) ~= 'table' or type(api.register) ~= 'function' then
        log('Mod Settings link: could not load its API: ' .. tostring(api))
        return nil, 'Mod Settings API unavailable'
    end
    if api.VERSION ~= API_VERSION then
        log('Mod Settings link: written for its API ' .. API_VERSION .. ', found ' .. tostring(api.VERSION) .. '; trying')
    end
    local options = {}
    if o.onApply then
        options.onSave = function(values, changed, context)
            local applied, why = o.onApply(context and context.menu)
            if applied == false then return false, why or 'could not apply the settings' end
            return true
        end
    end
    -- The API finds the mod's folder from a Scripts file's path: this one's.
    local source = '@' .. o.root:gsub('\\', '/') .. '/Scripts/mod_settings_link.lua'
    local app = M.newApp(o.id, log)
    local ok, registration = pcall(api.register, app, source, options)
    if not ok then
        log('Mod Settings link: registration refused: ' .. tostring(registration))
        return nil, tostring(registration)
    end
    if o.onApply then
        local stop = M.answerNbs(app, o.id, o.onApply)
        local cancel = registration.cancel
        function registration:cancel(...)
            stop()
            return cancel(self, ...)
        end
    end
    log('Mod Settings link: listed once the game is ready')
    return registration
end

return M
