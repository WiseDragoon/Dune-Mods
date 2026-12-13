-- Offline test for shared/mod_settings_link.lua, against the installed Mod Settings (its real api.lua, transport.lua,
-- store.lua and json.lua) with UE4SS mocked: run from the repository root with
--   lua5.4 tools/mod_settings_link_test.lua [path to the installed ModSettings folder]
-- For each of our mods with a mod.ini it builds a Mods folder in a temporary directory (the mod's mod.json and mod.ini,
-- the link, and a symbolic link to Mod Settings), registers the mod, and plays Mod Settings' side: the menu's
-- discovery (describe), a save that changes a value (the mod's onApply runs and the menu is told it worked), a save
-- the mod refuses (the menu gets the reason), and a world without Mod Settings (nothing happens). It also checks that
-- every mod ships the canonical link unchanged.
local MODSETTINGS = arg[1] or (os.getenv('HOME') .. '/Downloads/Mods/Dune/Dune Launcher/Mods/ModSettings')
local MODS = { 'DamageNumbers', 'DragBuild', 'Elevator', 'GameTweaks', 'ModelViewer', 'MorePlots', 'PlacementSnap', 'Portals', 'StorageSorter' }
local READ_FROM_WISECORE = { Elevator = true, ModelViewer = true, Portals = true, StorageSorter = true } -- mods that read the link from WiseCore/Scripts/shared instead of shipping a copy

local passed, failed = 0, 0
local function check(cond, what)
    if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end
end
local function read(path)
    local f = io.open(path, 'rb')
    if not f then return nil end
    local s = f:read('a')
    f:close()
    return s
end
local function write(path, s)
    local f = assert(io.open(path, 'wb'))
    f:write(s)
    f:close()
end

if not read(MODSETTINGS .. '/Scripts/api.lua') then
    print('SKIP: Mod Settings not found at ' .. MODSETTINGS)
    os.exit(0)
end

-- ---- the copies ---------------------------------------------------------------------------------------------------
local canonical = assert(read('shared/mod_settings_link.lua'), 'run from the repository root')
for _, id in ipairs(MODS) do
    if READ_FROM_WISECORE[id] then
        check(read(id .. '/Scripts/mod_settings_link.lua') == nil, id .. ' ships no copy (it reads WiseCore\'s)')
    else
        check(read(id .. '/Scripts/mod_settings_link.lua') == canonical, id .. ' ships the canonical link unchanged')
    end
end

-- ---- a fake UE4SS ---------------------------------------------------------------------------------------------------
local shared, queue, hooks, logs, now = {}, {}, {}, {}, 0
local inGame = false
local function object(name, extra)
    local o = { name = name, address = math.random(1, 1 << 40) }
    function o:IsValid() return true end
    function o:GetAddress() return self.address end
    for k, v in pairs(extra or {}) do o[k] = v end
    return o
end
local NULL = { IsValid = function() return false end }
local known = {
    ['/Script/DuneSandbox.DunePlayerController'] = object('DunePlayerController class'),
    ['/Script/DuneSandbox.ButtonWidget:HandleClicked'] = object('HandleClicked'),
}
local pc = object('pc', { Pawn = object('pawn'), IsLocalController = function() return true end })

local function install()
    ModRef = {
        GetSharedVariable = function(_, k) return shared[k] end,
        SetSharedVariable = function(_, k, v) shared[k] = v end,
    }
    ExecuteInGameThreadWithDelay = function(ms, fn) queue[#queue + 1] = { at = now + ms, fn = fn } end
    StaticFindObject = function(path) return known[path] or NULL end
    FindAllOf = function(name) if name == 'DunePlayerController' and inGame then return { pc } end end
    local nextId = 0
    RegisterHook = function(path, fn)
        nextId = nextId + 2
        hooks[#hooks + 1] = { path = path, fn = fn, pre = nextId - 1, post = nextId }
        return nextId - 1, nextId
    end
    UnregisterHook = function(path, pre)
        for i, h in ipairs(hooks) do if h.path == path and h.pre == pre then table.remove(hooks, i) return end end
    end
end
install()

-- runs the game thread for ms milliseconds of fake time
local function run(ms)
    local stop = now + ms
    while true do
        table.sort(queue, function(a, b) return a.at < b.at end)
        local job = queue[1]
        if not job or job.at > stop then break end
        table.remove(queue, 1)
        now = math.max(now, job.at)
        job.fn()
    end
    now = stop
end

-- a click on a Mod Settings Apply button: what the menu does before asking a mod to apply
local Transport = dofile(MODSETTINGS .. '/Scripts/transport.lua')
local Link = dofile('shared/mod_settings_link.lua')
local menuApp = Link.newApp('ModSettings', function() end) -- the menu's own side, on the same fake game thread
local function clickApply()
    local button = object('apply button')
    Transport.register_save_button(button)
    for _, h in ipairs(hooks) do
        if h.path == '/Script/DuneSandbox.ButtonWidget:HandleClicked' then
            h.fn({ get = function() return button end })
        end
    end
end
local function request(id, payload)
    local result
    local t, why = Transport.request(menuApp, id, 'ModSettings', payload, { callback = function(r) result = r end })
    check(t ~= nil, id .. ': the menu could send ' .. payload.op .. ' (' .. tostring(why and why.message) .. ')')
    if payload.op == 'save' then clickApply() end
    run(2000)
    return result
end

-- ---- each mod -------------------------------------------------------------------------------------------------------
local tmp = os.tmpname()
os.remove(tmp)
local mods = tmp .. '/Mods'
assert(os.execute('mkdir -p "' .. mods .. '/ModSettings"'))
assert(os.execute('rmdir "' .. mods .. '/ModSettings" && ln -s "' .. MODSETTINGS .. '" "' .. mods .. '/ModSettings"'))

for _, id in ipairs(MODS) do
    local root = mods .. '/' .. id
    assert(os.execute('mkdir -p "' .. root .. '/Scripts"'))
    write(root .. '/mod.json', assert(read(id .. '/mod.json')))
    local ini = assert(read(id .. '/mod.ini'))
    write(root .. '/mod.ini', ini)
    if not READ_FROM_WISECORE[id] then write(root .. '/Scripts/mod_settings_link.lua', canonical) end -- (the link only needs the path of a Scripts file)

    local applied, answer = {}, true
    local reg, why = Link.start({ id = id, root = root, log = function(s) logs[#logs + 1] = s end,
        onApply = function(menu) applied[#applied + 1] = menu return answer, answer == false and 'not now' or nil end })
    check(reg ~= nil, id .. ': registration started (' .. tostring(why) .. ')')
    run(1000)
    check(reg and reg.registered == true, id .. ': registered once the game was ready (' .. tostring(reg and reg.error) .. ')')
    check(shared['NckDotCom/ModSettings/v2/' .. id .. '/descriptor'] ~= nil, id .. ': its descriptor is published')

    -- the menu discovers it
    local found = false
    for _, p in ipairs(Transport.discover()) do if p.owner == id then found = true end end
    check(found, id .. ': listed by the menu')
    local d = request(id, { op = 'describe' })
    check(d and d.state == 'complete' and d.value.folder == id and d.value.file == 'mod.ini' and d.value.callback == true,
        id .. ': described with its folder, mod.ini and a callback')

    -- a save in game that changes the first annotated value: the menu writes the file, then asks the mod to apply
    inGame = true
    local Store = dofile(MODSETTINGS .. '/Scripts/store.lua')
    local doc = Store.parse(ini)
    local f = doc.fields[1]
    local values = {}
    for k, v in pairs(doc.values) do values[k] = v end
    values[f.key] = f.type == 'keybind' and (doc.values[f.key] == 'F' and 'G' or 'F')
        or (doc.values[f.key] ~= f.max and f.max or f.min)
    write(root .. '/mod.ini', Store.format(doc, values))
    local r = request(id, { op = 'save', menu = 'ingame' })
    check(r and r.state == 'complete' and r.value.saved == true, id .. ': a save is applied and the menu told so')
    check(#applied == 1 and applied[1] == 'ingame', id .. ': onApply ran once, in game')

    -- a save the mod refuses: the menu shows why
    local doc2 = Store.parse(read(root .. '/mod.ini'))
    values[f.key] = doc.values[f.key]
    write(root .. '/mod.ini', Store.format(doc2, values))
    answer = false
    r = request(id, { op = 'save', menu = 'ingame' })
    check(r and r.state == 'failed' and tostring(r.error and r.error.message):find('not now', 1, true),
        id .. ': a refused save reaches the menu with its reason')
    check(#applied == 2, id .. ': onApply ran again')

    -- the refused change is offered again ("changed since the last successful callback"), then nothing is
    answer = true
    r = request(id, { op = 'save', menu = 'ingame' })
    check(r and r.state == 'complete' and #applied == 3, id .. ': the refused change is applied on the next save')
    r = request(id, { op = 'save', menu = 'ingame' })
    check(r and r.state == 'complete' and #applied == 3, id .. ': an unchanged save does not call onApply')

    -- NBS Settings (F10) asks through Mod Settings' variables, request-menu 'nbs' and no payload (link 1.1): the link
    -- answers it, and Mod Settings' next save still goes through (with 1.0 the request stayed open and blocked them all)
    local P = 'NckDotCom/ModSettings/v2/' .. id .. '/'
    local rev = (shared[P .. 'request'] or 0) + 1
    shared[P .. 'request-menu'] = 'nbs'
    shared[P .. 'request'] = rev
    run(1000)
    check(shared[P .. 'ack'] == rev and tostring(shared[P .. 'reply']):find('"complete"', 1, true)
        and applied[#applied] == 'nbs', id .. ': an NBS Settings request is applied and answered')
    r = request(id, { op = 'save', menu = 'ingame' })
    check(r and r.state == 'complete', id .. ': Mod Settings saves still go through after it')

    reg:cancel()
    check(shared['NckDotCom/ModSettings/v2/' .. id .. '/descriptor'] == nil, id .. ': cancelled, the descriptor is gone')
    local queued = #queue
    run(1000)
    check(#queue == 0 or #queue < queued, id .. ': cancelled, nothing keeps polling')
    inGame = false
end
for _, h in ipairs(hooks) do check(false, 'a hook outlived its registration: ' .. h.path) end

-- ---- without Mod Settings -------------------------------------------------------------------------------------------
local bare = tmp .. '/Bare/Mods/DamageNumbers'
assert(os.execute('mkdir -p "' .. bare .. '/Scripts"'))
local before = #queue
local reg, why = Link.start({ id = 'DamageNumbers', root = bare, onApply = function() return true end })
check(reg == nil and why == 'Mod Settings is not installed', 'without Mod Settings: nothing registered')
check(#queue == before and #hooks == 0, 'without Mod Settings: nothing scheduled, no hooks')

os.execute('rm -rf "' .. tmp .. '"')
print(string.format('%d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
