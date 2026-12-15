-- Model Viewer: shows the game's models one at a time beside a console built in the player's base, to pick models
-- for mods (a WiseCore piece's model takes a model's path).
--
-- The console (WiseCore/pieces.lua: a small storage container with the hand-scanner console model):
--   Title: "Model Viewer (12 / 340): <search>", then the model's name, its folder, its size and the number keys.
--   E: next model; F: previous model; hold E: save the model's path to picked.txt; hold F: Manage, where renaming the
--   console sets the search (words, in any order, found in the model's path; never renamed: every model).
--   Number keys while the player looks at it: 1 / 2 the previous / next folder, 3 / 4 ten models back / on. The
--   hotbar's 1-8 are off meanwhile.
-- The model: a StaticMeshActor (or, for a skeletal mesh, a SkeletalMeshActor) we spawn (Movable, no collision) on the
-- console's right, which is the player's left as they face it, its bottom on the floor. Full size, unless it is bigger
-- than the preview size (3 x 3 building tiles, 2 walls high by default): then it is shown smaller, the same on every
-- axis, and the title says so. A character on the game's human skeleton plays a standing idle. Never saved: made
-- again on every world load.
-- Settings (mod.ini; the launcher's gear or the NBS Settings menu, live): the preview's width and depth in tiles,
-- its height in walls, and its distance from the console in cm.
-- Models: every static and skeletal mesh in the game's asset registry (about 24,000 + 2,400), listed the first time
-- a console is found. Searching "skeletal" lists the skeletal ones (characters, vehicles, creatures).
local TAG = '[ModelViewer] '
-- The viewer console is a WiseCore piece (WiseCore/pieces.lua): an actor of the Small Storage Container's class (shared
-- with the game's containers) whose building type (row) is ours. Both are written into saves: never change them.
local CONSOLE = 'BP_SpiceSiloContainer_C'
local CONSOLE_ROW = 'WC_ModelViewer'
-- The models stand in the direction the build arrow pointed when the console was built (the piece's +Y) and face the
-- piece's +X, whatever the console's model looks like (the user relies on this: 0.4.2 moved them, 2026-12-02).
local SCAN_MS = 1000
local TILE, WALL = 512, 384 -- cm: a building tile's side, a wall's height
local LOOK_S = 0.3 -- the player looks at a console while the game polled its prompt this recently
local KEYS = { ONE = { 'folder', -1 }, TWO = { 'folder', 1 }, THREE = { 'step', -10 }, FOUR = { 'step', 10 } }
local LEGEND = '1 2  folder back / on     3 4  ten back / on'

local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local catalog = dofile(ROOT .. '/Scripts/catalog.lua')
local game = dofile(ROOT .. '/Scripts/game.lua')
local prompts = dofile(ROOT .. '/Scripts/prompts.lua')
local NBS = dofile(ROOT .. '/Scripts/nbs_settings_client.lua')
local PICKED = ROOT .. '/picked.txt' -- written by the mod; the launcher keeps it when it updates the mod

local function log(text) print(TAG .. text .. '\n') end

-- ---- settings (mod.ini: the launcher's gear, or the NBS Settings menu, which applies them at once) ---------------
-- FIT: the biggest model shown at full size, in cm along the model's own axes (it is turned like the piece, so its
-- X is towards the player: depth; its Y is side to side: width). GAP: from the console's middle to the model.
local FIT, GAP

local function readIni(path)
    local values, section = {}, ''
    local f = io.open(path, 'r')
    if not f then return values end
    for line in f:lines() do
        line = line:match('^%s*(.-)%s*$')
        local name = line:match('^%[(.-)%]$')
        if name then
            section = name
        elseif line ~= '' and not line:match('^[;#]') then
            local k, v = line:match('^(.-)%s*=%s*(.-)$')
            if k then values[section .. '.' .. k] = v end
        end
    end
    f:close()
    return values
end

local function loadSettings()
    local ini = readIni(ROOT .. '/mod.ini')
    local function number(key, default, lo, hi) -- whole numbers within [lo, hi]
        local v = tonumber(ini['ModelViewer.' .. key])
        if v == nil then return default end
        return math.floor(math.max(lo, math.min(hi, v)))
    end
    FIT = { x = number('Depth', 3, 1, 20) * TILE, y = number('Width', 3, 1, 20) * TILE, z = number('Height', 2, 1, 10) * WALL }
    GAP = number('Distance', 120, 50, 3000)
end
loadSettings()

local function settingsText()
    return string.format('preview %d x %d tiles, %d walls high; %d cm from the console', FIT.y / TILE, FIT.x / TILE,
        FIT.z / WALL, GAP)
end

-- The mod's version and author, from mod.json.
local function manifest()
    local f = io.open(ROOT .. '/mod.json', 'r')
    local text = f and f:read('a') or ''
    if f then f:close() end
    return { version = text:match('"version"%s*:%s*"([^"]*)"') or '?', author = text:match('"author"%s*:%s*"([^"]*)"') or '' }
end

-- ---- state -------------------------------------------------------------------------------------------------------
-- models: the catalog's entries, once listed. views: per console (by address) { piece = { x, y, z, yaw }, search,
-- results (entry indices), at (position in results), previews = { static = path, skeletal = path }, shown (the path
-- it shows), bounds, animated (a character playing the idle), saved (the path saved last), prompt (the prompt
-- component's path) }. spare: hidden previews of removed consoles, by kind, for reuse.
local models, unlisted = nil, false
local world, views, spare = nil, {}, { static = {}, skeletal = {} }
local looking = { key = nil, at = -math.huge }

local function current(view)
    local i = view.results and view.results[view.at]
    return i and models[i] or nil
end

-- The view's preview for a kind of model, made (or taken from the spares) the first time it is needed.
local function preview(view, kind, pawn)
    local path = view.previews[kind]
    if path and game.find(path) == nil then path = nil end
    if not path and pawn then path = table.remove(spare[kind]) or game.spawnPreview(pawn, view.piece, kind) end
    view.previews[kind] = path
    return path
end

-- The model the console's search and position point at, on the preview beside the console (of the model's kind;
-- the other kind's preview is hidden).
local function show(view, pawn)
    local e = current(view)
    for kind, path in pairs(view.previews) do
        if not (e and e.kind == kind) then game.showPreview(path, false) end
    end
    if not e then return end
    local path = preview(view, e.kind, pawn)
    if not path then return end
    if e.path ~= view.shown then
        view.bounds, view.animated = game.showModel(path, e.path, e.kind)
        view.shown = e.path
    end
    if view.bounds then
        view.scale = catalog.fit(view.bounds, FIT)
        local p, yaw = catalog.spot(view.piece, catalog.scaled(view.bounds, view.scale), GAP)
        game.placePreview(path, p, yaw, view.scale)
    end
    game.showPreview(path, view.bounds ~= nil)
end

-- The model's real size, and the scale it is shown at when it is too big for the viewer's space.
local function sizeText(view)
    if not view.bounds then return 'does not load' end
    local text = catalog.size(view.bounds)
    if view.scale < 1 then text = text .. string.format('   (shown at %d%%)', math.max(1, math.floor(view.scale * 100 + 0.5))) end
    return text
end

local function title(view)
    if models == nil then
        return unlisted and 'Model Viewer: the game did not list its models' or 'Model Viewer (listing the models...)'
    end
    local count = view.results and #view.results or 0
    if count == 0 then
        return 'Model Viewer: no model matches "' .. view.search .. '"\nRename this console in Manage to search'
    end
    local e = current(view)
    local kind = e.kind == 'skeletal' and (view.animated and '   (character)' or '   (skeletal)') or ''
    local lines = {
        string.format('Model Viewer (%d / %d): %s', view.at, count, view.search ~= '' and view.search or 'all models'),
        e.name .. kind .. (view.saved == e.path and '   (saved)' or ''),
        (e.folder:gsub('^/Game/', '')),
        sizeText(view),
        LEGEND,
    }
    if view.search == '' then lines[#lines + 1] = 'Rename this console in Manage to search' end
    return table.concat(lines, '\n')
end

local function retitle(view)
    local prompt = game.find(view.prompt)
    if prompt then game.setHeader(prompt, title(view)) end
end

local function go(view, at)
    if at < 1 then return end
    view.at = at
    show(view)
    retitle(view)
end

-- Hold E: the model's path goes to picked.txt, ready for a WiseCore piece's model (or an NBS item's StaticMesh line); a character
-- (a skeletal mesh playing the idle) is tagged so.
local function save(view)
    local e = current(view)
    if not e then return end
    local old = io.open(PICKED, 'r')
    if old then old:close() end
    local new = old == nil
    local f, err = io.open(PICKED, 'a')
    if not f then return log('could not write picked.txt: ' .. tostring(err)) end
    if new then f:write('; Models saved with the Model Viewer (hold E). A WiseCore piece takes the path: model = { mesh = "<path>" }\n'
        .. '; (skeletal meshes: SkeletalMesh = <path>; "character": one that plays the standing idle).\n') end
    local tag = e.kind == 'skeletal' and (view.animated and ', character' or ', skeletal') or ''
    f:write(string.format('%s    ; %s%s\n', e.path, view.bounds and catalog.size(view.bounds) or 'does not load', tag))
    f:close()
    view.saved = e.path
    log('saved ' .. e.path)
    retitle(view)
end

-- ---- the console's prompt and keys -------------------------------------------------------------------------------
local function isOurs(actor)
    return game.call(function() return actor:GetClass():GetFName():ToString() end) == CONSOLE
        and game.rowOf(actor) == CONSOLE_ROW
end

local function onUse(line, actor)
    local view = views[actor:GetAddress()]
    local count = view and view.results and #view.results or 0
    if count == 0 then return end
    if line == 'next' then return go(view, catalog.step(view.at, 1, count)) end
    if line == 'previous' then return go(view, catalog.step(view.at, -1, count)) end
    if line == 'save' then return save(view) end
end

local function onLook(actor)
    local key = actor:GetAddress()
    if views[key] then looking.key, looking.at = key, os.clock() end
end

local function lookedAt()
    if os.clock() - looking.at > LOOK_S then return nil end
    return views[looking.key]
end

local function onKey(name)
    local view = lookedAt()
    local count = view and view.results and #view.results or 0
    if count == 0 then return end
    local how, n = KEYS[name][1], KEYS[name][2]
    if how == 'folder' then return go(view, catalog.folderStep(models, view.results, view.at, n)) end
    go(view, catalog.step(view.at, n, count))
end

-- ---- the scan: consoles, their search, previews and prompts --------------------------------------------------------
local function scan()
    local pc, pawn = game.player()
    if not pc then return end
    local w = game.worldKey(pawn)
    if w ~= world then world, views, spare = w, {}, { static = {}, skeletal = {} } end -- the old world's previews went with it
    local pieces = game.pieces(CONSOLE, CONSOLE_ROW)
    if #pieces > 0 and models == nil and not unlisted then
        local list = game.meshes()
        if list == nil then
            unlisted = true
            return log('the game\'s asset registry did not answer: no models to show')
        end
        local started = os.clock()
        models = catalog.build(list)
        log(string.format('%d models listed (%.0f ms)', #models, (os.clock() - started) * 1000))
    end
    local lines = {}
    -- only where one stands: the game's Manage class is not loaded in a map without a base, and looking for it there costs two misses of
    -- 28 ms every second (the Storage Sorter's stutter after travelling to Arrakeen, 2026-12-14)
    if #pieces > 0 then
        for _, name in ipairs({ 'next', 'previous', 'save', 'manage' }) do lines[#lines + 1] = prompts.class(name) end
    end
    local seen = {}
    for _, piece in ipairs(pieces) do
        seen[piece.key] = true
        local view = views[piece.key] or { at = 1, previews = {} }
        views[piece.key] = view
        view.piece = { x = piece.x, y = piece.y, z = piece.z, yaw = piece.yaw }
        local search = game.customName(piece.actor)
        if models and search ~= view.search then
            local keep = current(view)
            view.search, view.results, view.at = search, catalog.search(models, search), 1
            for k, i in ipairs(view.results) do
                if keep and models[i] == keep then view.at = k break end
            end
        end
        for kind, path in pairs(view.previews) do
            if game.find(path) == nil then view.previews[kind], view.shown = nil, nil end
        end
        if models then show(view, pawn) end
        local prompt = game.prompt(piece.actor)
        if prompt then
            view.prompt = game.pathOf(prompt)
            if #lines == 4 then game.setPrompts(prompt, lines) end
            game.setHeader(prompt, title(view))
        end
        game.hideDecals(piece.actor)
    end
    for key, view in pairs(views) do
        if not seen[key] then
            for kind, path in pairs(view.previews) do
                game.showPreview(path, false)
                table.insert(spare[kind], path)
            end
            views[key] = nil
        end
    end
end

-- ---- start -------------------------------------------------------------------------------------------------------
local promptsOn = prompts.install({ isOurs = isOurs, onUse = onUse, onLook = onLook, log = log })

for name in pairs(KEYS) do
    RegisterKeyBind(Key[name], function()
        ExecuteInGameThread(function()
            local ok, err = pcall(onKey, name)
            if not ok then log('key error: ' .. tostring(err)) end
        end)
    end)
end

-- While the player looks at a viewer console, the hotbar's keys 1-8 are off (`muted`: only while we switched them).
local muted = false
LoopInGameThreadWithDelay(100, function()
    local want = lookedAt() ~= nil
    if want == muted then return end
    local ok, err = pcall(function()
        if want then muted = game.muteShortcuts(true) else game.muteShortcuts(false) muted = false end
    end)
    if not ok then muted = false log('hotbar switch error: ' .. tostring(err)) end
end)

-- The NBS Settings menu (F10), when installed: it shows mod.ini's settings, writes the file and asks us to apply it.
-- The previews follow at once, so the menu works as a live preview.
local about = manifest()
-- mod.ini changed (the NBS Settings menu or Mod Settings wrote it): read it again and apply it.
local function applySettings()
    loadSettings()
    for _, view in pairs(views) do
        show(view)
        retitle(view)
    end
    log('settings applied: ' .. settingsText())
    return true
end
local menu = NBS.new({
    id = 'ModelViewer', name = 'Model Viewer', version = about.version, author = about.author,
    folder = ROOT:match('([^/]+)$'), ini = 'mod.ini', onApply = applySettings,
})
-- Mod Settings (NckDotCom's menu), when installed: same file, same apply.
-- (the link is WiseCore's: Scripts/shared/mod_settings_link.lua, found by NativeSharedFolder)
local linked, linkWhy = pcall(function()
    dofile(NativeSharedFolder() .. '/mod_settings_link.lua').start({ id = 'ModelViewer', root = ROOT, log = log, onApply = applySettings })
end)
if not linked then log('Mod Settings link: ' .. tostring(linkWhy)) end
pcall(menu.status, menu, promptsOn and 'on' or 'part',
    promptsOn and '' or 'prompts are off: a game interaction class is missing (see the UE4SS log)')

local lastError, errors, linkFailed = nil, 0, false
LoopInGameThreadWithDelay(SCAN_MS, function()
    local ok, err = pcall(scan)
    if not ok then
        errors = errors + 1
        if err ~= lastError or errors % 60 == 1 then
            log('scan error (' .. errors .. '): ' .. tostring(err))
            pcall(menu.warn, menu, 'scan error: ' .. tostring(err))
        end
        lastError = err
    end
    local linked, why = pcall(menu.step, menu)
    if not linked and not linkFailed then
        linkFailed = true
        log('NBS Settings link error: ' .. tostring(why))
    end
end)

log(string.format('ready (%s): prompts %s; %s', about.version, promptsOn and 'on' or 'OFF', settingsText()))
