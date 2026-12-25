-- WiseCore 0.1: buildable pieces for mods, without NBS Core (open source; the plan and research: CORE-PLAN.md).
-- At game start it reads every enabled mod's WiseCore/pieces.lua (Scripts/pieces.lua documents the format), waits
-- for the game's build tables, and adds each piece: its row (a copy of a game piece, made by the engine), its own
-- cost, its place in the WiseCore tab and its section, its unlock, its icon. At the main menu it loads the pieces'
-- models so that build previews can draw them (tables.lua T.modelMesh), then dresses the pieces (model, hidden
-- parts) on every placed piece and build preview. All of this before a world loads: a world whose pieces are
-- missing their row loads them as their base game piece (the game's own recovery), and they stay so once saved.
--
-- Cost: while waiting for the tables, one listing of the data tables every 500 ms (start-up only). Then one listing
-- of each base class every 250 ms (a few pieces: well under 0.1 ms), and a row check every 5 s. Pieces with a placementGate add
-- one shared-variable read and one row lookup per gated piece every frame; with no gated piece, nothing.
local TAG = '[WiseCore] '
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local MODS = ROOT:match('^(.*)/[^/]+$')
local VERSION = '1.1.9'
local TAB, TAB_TITLE, TAB_ICON = 'WiseCore', 'WiseCore', ROOT .. '/Icons/WiseCore.png'
local WAIT_MS, LOOK_MS, CHECK_MS = 500, 250, 5000
local GATE_MS = 16                              -- a piece's placement gate follows its mod's shared variable within a frame
local GATE_VAR = 'WiseCore.PlacementGate.'      -- + the piece's row: 1 = open, 0 or nothing = closed

local function log(text) print(TAG .. text .. '\n') end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function read(path)
    local f = io.open(path, 'rb')
    if not f then return nil end
    local text = f:read('a')
    f:close()
    return text
end

-- DEBUG build only: `build.sh debug` adds Scripts/debug.lua (the release zip never has it). It only reads and logs
-- (to debug.log in this folder); `state` is WiseCore's own view for it.
local function loadDebug(state)
    if not read(ROOT .. '/Scripts/debug.lua') then return end
    local ok, err = pcall(function() dofile(ROOT .. '/Scripts/debug.lua')({ root = ROOT, version = VERSION, state = state }) end)
    log(ok and ('DEBUG build: placement diagnostics go to ' .. ROOT .. '/debug.log') or ('DEBUG build: debug.lua failed: ' .. tostring(err)))
end

if type(WC_Version) ~= 'function' or WC_Version() < 2 then
    log('native core missing or too old (dlls/main.dll): WiseCore does nothing')
    loadDebug(function() return { found = {}, applied = {}, rows = {}, note = 'native core missing or too old' } end)
    return
end

local P = dofile(ROOT .. '/Scripts/pieces.lua')
local T = dofile(ROOT .. '/Scripts/tables.lua')
local L = dofile(ROOT .. '/Scripts/looks.lua')
L.log = log

local found, notes = P.collect(MODS, read)
for _, n in ipairs(notes) do log(n) end
local edits, editNotes = P.collectRows(MODS, read)
for _, n in ipairs(editNotes) do log(n) end
if #found == 0 and #edits == 0 then
    log('ready (' .. VERSION .. '): no pieces in the enabled mods')
    loadDebug(function() return { found = {}, applied = {}, rows = {}, note = 'no pieces in the enabled mods' } end)
    return
end
log(string.format('%d piece(s) found%s; waiting for the build tables', #found, #edits > 0 and (' and ' .. #edits .. ' row edit(s)') or ''))

local rows, sections, sectionSeen = {}, {}, {}
for _, e in ipairs(found) do
    rows[#rows + 1] = e.piece.row
    if not sectionSeen[e.piece.section] then sectionSeen[e.piece.section] = true sections[#sections + 1] = e.piece.section end
end

-- The mods' row files: each edit in each of its tables, on its own (a bad one does not stop the others). What happened to a row is
-- logged once, so that the passes that put the rows back after a rebuilt table (and the retries of an edit that failed) are quiet.
local editsApplied, logged = 0, {}
local function applyEdits(tbls, onlyLoading)
    editsApplied = 0
    local stillLoading = false
    for _, e in ipairs(edits) do
        if not onlyLoading or e.state == 'loading' then
            local states, failure = {}, nil
            e.state = 'done'
            for _, path in ipairs(e.edit.tables or { e.edit.class or e.edit.asset }) do
                local short = path:match('%.([%w_]+)$')
                local ok, state
                if e.edit.tables then ok, state = pcall(T.editRow, tbls, path, e.edit) else ok, state = pcall(T.editObject, path, e.edit) end
                if not ok then failure = short .. ': ' .. tostring(state) e.state = 'failed' break end
                if state == 'loading' then e.state = 'loading' end
                states[#states + 1] = short .. ' ' .. state
            end
            local what = e.edit.row and 'row ' .. e.edit.row or e.edit.class and 'class' or 'asset'
            local text = failure and (e.mod .. ' ' .. what .. ' NOT edited: ' .. failure)
                or string.format('%s %s: %s', e.mod, what, table.concat(states, ', '))
            if not logged[text] then logged[text] = true log(text) end
        end
        if e.state == 'done' then editsApplied = editsApplied + 1 end
        stillLoading = stillLoading or e.state == 'loading'
    end
    return stillLoading
end
-- What was loading at the start is asked for again soon (a saved world must not load before its vehicle's class is edited), but never in the
-- pass that loaded it.
local function finishLoading(tbls)
    ExecuteInGameThreadWithDelay(WAIT_MS, function() if applyEdits(tbls, true) then finishLoading(tbls) end end)
end

-- The game plays a hum beside every static mesh of some models, but not beside the parts on a list in its ambient sound settings. The
-- shared files (silent_view.lua, ghost.lua) and the ATM draw such models with a ControlPointMeshComponent, a plain mesh part the game uses
-- for little else: it goes on that list, which the game's own files leave it off (read 2026-12-24). Done once, before a world loads.
local SILENT_PART, LISTED = '/Script/Landscape.ControlPointMeshComponent', '/Script/DuneSandbox.BuildableStaticSocketComponent'
local SOUNDS = { 'BP_ProceduralEnvironmentSettings', 'BP_ProceduralEnvironmentSettings_PolarCap' }
local function silenceParts(tries)
    local waiting = false
    for _, name in ipairs(SOUNDS) do
        local path = '/Game/Dune/Audio/Settings/' .. name .. '.' .. name .. '_C'
        local _, state = pcall(T.editObject, path, { class = path, lists = { m_IgnoredStaticMeshClasses = { add = SILENT_PART, after = LISTED } } })
        local again = state == 'loading' and tries > 1
        waiting = waiting or again
        local text = name .. (state == 'edited' and ': the silent part is on its list' or ': NOT edited, models drawn by mods may hum: ' .. tostring(state))
        if not again and not logged[text] then logged[text] = true log(text) end
    end
    if waiting then ExecuteInGameThreadWithDelay(WAIT_MS, function() silenceParts(tries - 1) end) end
end

-- Everything into the tables. Each piece on its own: one bad piece doesn't stop the others.
local applied = {} -- row -> { entry, class, classPath } for the pieces that went in
local function applyAll(tbls)
    local failed = T.keep(tbls)
    if #failed > 0 then log('build tables NOT kept alive: ' .. table.concat(failed, ', ')) end
    local added = 0
    for _, e in ipairs(found) do
        local ok, class, text, classPath = pcall(T.apply, tbls, e, TAB)
        if ok then
            added = added + 1
            log(text)
            applied[e.piece.row] = { entry = e, class = class, classPath = classPath }
        else
            log(e.mod .. ' piece ' .. e.piece.row .. ' NOT added: ' .. tostring(class))
        end
    end
    applyEdits(tbls)
    if #found > 0 then
        local icon = read(TAB_ICON) and TAB_ICON or nil
        local ok, text = pcall(T.applyTab, tbls, TAB, TAB_TITLE, sections, icon)
        log(ok and text or ('tab NOT added: ' .. tostring(text)))
    end
    return added
end

-- The pieces' models, loaded so that build previews can draw them (T.modelMesh), and their looks. Needs a player
-- controller for the console command: the main menu's, so this still happens before any world loads.
local function loadLooks(pc)
    for _, e in ipairs(found) do
        local a = applied[e.piece.row]
        local p = e.piece
        if a then
            local look = { row = p.row, class = a.class }
            if p.model then
                local ok, mesh, geometry = pcall(T.modelMesh, p.model.mesh, pc)
                if ok then
                    local part = p.model.part or 'SM_Base'
                    look.model = { part = part, mesh = mesh, meshName = p.model.mesh:match('%.([^.]+)$'),
                        location = p.model.location, rotation = p.model.rotation, scale = p.model.scale }
                    look.preview = geometry
                    look.template = a.classPath .. ':' .. part .. '_GEN_VARIABLE'
                    if not geometry then
                        log(p.row .. ': its model was loaded before WiseCore (or without its non-Nanite geometry): '
                            .. 'its build preview shows ' .. p.base .. ' instead')
                    end
                else
                    log(p.row .. ': model NOT loaded: ' .. tostring(mesh))
                end
            end
            -- the meshes the piece's mod draws as ghosts beside the preview: loaded the same way, kept alive, nothing shown by us
            if p.previewMeshes then
                local ready = 0
                for _, path in ipairs(p.previewMeshes) do
                    local ok, mesh, geometry = pcall(T.modelMesh, path, pc)
                    if not ok then
                        log(p.row .. ': preview mesh NOT loaded: ' .. tostring(mesh))
                    elseif not geometry then
                        log(p.row .. ': preview mesh ' .. path:match('%.([^.]+)$') .. ' was loaded before WiseCore (or without its non-Nanite geometry): '
                            .. 'its ghost would not be drawn')
                    else
                        ready = ready + 1
                    end
                end
                log(string.format('%s: %d of %d preview mesh(es) ready for ghosts', p.row, ready, #p.previewMeshes))
            end
            if p.hide then
                look.hide = {}
                for _, h in ipairs(p.hide) do look.hide[h] = true end
            end
            if look.model or look.hide then L.add(look) end
        end
    end
end

local tbls, lastWait, presence = nil, nil, nil
local function say(text) if text ~= lastWait then log(text) lastWait = text end end
local function looks()
    local ok, err = pcall(L.pass)
    if not ok then log('looks: ' .. tostring(err)) end
    -- the pieces' rows are looked for in the tables a few at a time, so that a whole pass lasts CHECK_MS at most and the game
    -- never waits for all of them at once (the check as one piece took 60 ms every 5 s); a pass done, the next one starts
    if not presence then
        local made, fresh = pcall(T.presence, tbls, rows)
        presence = made and fresh or nil
    end
    if presence then
        local checked, present, why, done = pcall(presence.step, math.max(1, math.ceil(presence.total / (CHECK_MS / LOOK_MS))))
        if not checked or not present or done then presence = nil end
        if checked and present and done and editsApplied < #edits then
            -- a row edit that failed (a table or an asset not loaded yet?) is tried again once a pass: it has no row to be missed by the check
            -- (the tables are the ones already found and kept alive: listing every data table again each pass is the hitch 1.1.4 removed)
            if valid(tbls.tabs) then applyEdits(tbls) end
        elseif checked and not present then
            -- the tables the game has now, not the ones we edited: those can be freed ones (a world load)
            local found, fresh, waiting = pcall(T.find)
            if found and fresh then
                tbls, lastWait = fresh, nil
                log('a piece row went missing (' .. tostring(why) .. '; a table was rebuilt?): adding them again')
                applyAll(tbls)
            else
                say('a piece row went missing (' .. tostring(why) .. '), waiting for the tables: ' .. tostring(found and waiting or fresh))
            end
        end
    end
    ExecuteInGameThreadWithDelay(LOOK_MS, looks)
end

-- The placement gates (pieces' `placementGate`): each frame, a gated piece's row follows its mod's shared variable. The row is
-- looked up in the live table each time (a world load can have replaced the table we edited), and a row that was rebuilt
-- closed is opened again by the next pass.
local gateWarned = {}
local function gatePass()
    local live = T.live('placeables')
    if valid(live) then
        for _, e in ipairs(found) do
            local row = e.piece.row
            if e.piece.placementGate and applied[row] then
                local ok, err = pcall(function()
                    local v = ModRef:GetSharedVariable(GATE_VAR .. row)
                    local struct = live:FindRow(row)
                    if struct then T.setGate(struct, row, v == 1 or v == true) end
                end)
                if not ok and not gateWarned[row] then
                    gateWarned[row] = true
                    log(row .. ': placement gate: ' .. tostring(err))
                end
            end
        end
    end
    ExecuteInGameThreadWithDelay(GATE_MS, gatePass)
end
local function startGates()
    local any = false
    for _, e in ipairs(found) do if e.piece.placementGate and applied[e.piece.row] then any = true end end
    if not any then return end
    if type(ModRef) ~= 'table' and type(ModRef) ~= 'userdata' then
        log('placement gates: no ModRef, so no mod can open them')
        return
    end
    log('placement gates: following the shared variables ' .. GATE_VAR .. '<row>')
    ExecuteInGameThreadWithDelay(GATE_MS, gatePass)
end

local function waitForMenu()
    local pc = FindFirstOf('PlayerController')
    if valid(pc) then
        loadLooks(pc)
        local previews = 0
        for _, byRow in pairs(L.byClass) do for _, look in pairs(byRow) do if look.preview then previews = previews + 1 end end end
        log(string.format('models loaded: %d piece(s) show their model on build previews', previews))
        ExecuteInGameThreadWithDelay(LOOK_MS, looks)
        return
    end
    say('waiting for the main menu to load the models')
    ExecuteInGameThreadWithDelay(WAIT_MS, waitForMenu)
end

local function wait()
    local ok, t, why = pcall(T.find)
    if ok and t then
        tbls = t
        local added = applyAll(tbls)
        log(string.format('ready (%s): %d of %d piece(s) in the WiseCore tab%s', VERSION, added, #found,
            #edits > 0 and string.format(', %d of %d row edit(s) done', editsApplied, #edits) or ''))
        startGates()
        finishLoading(tbls)
        silenceParts(10)
        waitForMenu()
        return
    end
    say(ok and why or tostring(t))
    ExecuteInGameThreadWithDelay(WAIT_MS, wait)
end
ExecuteInGameThreadWithDelay(WAIT_MS, wait)
loadDebug(function()
    local ok, present = pcall(T.present, tbls, rows)
    local groups = tbls and select(2, pcall(T.groupStatus, tbls, rows))
    return { found = found, applied = applied, rows = rows, present = ok and present, tablesFound = tbls ~= nil,
        groups = type(groups) == 'table' and groups or nil }
end)
