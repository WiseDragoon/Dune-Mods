-- WiseCore DEBUG build (build.sh debug adds this file as Scripts/debug.lua; the release zip never has it). It reads the
-- game and WiseCore's own state and writes nothing in the game: no row, no setting, no result changed.
-- For every build preview it logs what the game says (can it be placed, the reason text) next to what decides that:
--   * the console the player is connected to (BuildingPlayerCharacterComponent.m_ConnectedTotem, the field that raises
--     "Place a Sub-fief Console first" when it is empty),
--   * which console's land the game's own 3D claim test (TotemUtils) finds at the player, at the preview (several
--     heights) and at the crosshair, and whether the player may use it,
--   * every console's place and plots, the previewed row's flags (a WiseCore row against the game row it was copied
--     from), WiseCore's own state (which pieces went into the tables), the build-category restrictions the game sends,
--   * the game's own log lines about totems, claims and building (copied from DuneSandbox.log).
-- Everything goes to debug.log in WiseCore's folder (appended: a second launch does not erase the first), with
-- one-line summaries in UE4SS.log. F8 puts a marker and a full dump in the log: press it while the refusal is on screen.
-- Scripts/main.lua calls this as dofile(...)(ctx), ctx = { root, version, state = function() -> { found, applied, rows,
-- present, tablesFound, note } }.
return function(ctx)
local TAG = '[WiseCore DEBUG] '
local VERSION = tostring(ctx.version or '?')
local ROOT = ctx.root

local TICK_MS = 250            -- everything is read here, never inside a hook (hooks only store values)
local FULL_BEAT_S = 10         -- a full snapshot this often while a preview is out
local BEAT_S = 2               -- a line this often while a preview is out
local IDLE_BEAT_S = 30         -- ... and this often with none out
local GAMELOG_S = 20           -- DuneSandbox.log is read again this often, and 1.5 s after a verdict changes
local CAP_BYTES = 20 * 1024 * 1024
local INDICATOR = '/Game/Dune/Systems/Building/Widgets/W_CanBuildIndicator.W_CanBuildIndicator_C:'
local COMPONENT = '/Script/DuneSandbox.BuildingPlayerCharacterComponent:'
local KISMET = '/Script/Engine.Default__KismetSystemLibrary'
local TOTEM_UTILS = '/Script/DuneSandbox.Default__TotemUtils'
local PERMISSIONS = '/Script/DuneSandbox.Default__BaseManagementPermissionUtils'
local PLACEABLE_BRUSH = '/Script/DuneSandbox.PlaceableBrush'
local STEERED = 'PreviewSteeredBy'
local ZERO = { R = 0, G = 0, B = 0, A = 0 }

-- ---- small helpers (every read is guarded: a diagnostic must never be what breaks the game) --------------------------
local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function addressOf(o) return call(function() return o:GetAddress() end) end
local function nameOf(o) return call(function() return o:GetFName():ToString() end) end
local function classNameOf(o) return call(function() return o:GetClass():GetFName():ToString() end) end
local function vec(v)
    if v == nil then return nil end
    local x, y, z = call(function() return v.X end), call(function() return v.Y end), call(function() return v.Z end)
    if type(x) == 'number' and type(y) == 'number' and type(z) == 'number' then return { x = x, y = y, z = z } end
end
local function V(p) return { X = p.x, Y = p.y, Z = p.z } end
local function at(p) return p and string.format('%.0f,%.0f,%.0f', p.x, p.y, p.z) or 'n/a' end
local function hex(a) return a and string.format('0x%X', a) or 'n/a' end
local function str(v) if v == nil then return 'nil' end return tostring(v) end

local fixed = {}
local function permanent(path) -- class objects and defaults are never freed: found once
    if fixed[path] then return fixed[path] end
    local o = call(function() return StaticFindObject(path) end)
    if valid(o) then fixed[path] = o return o end
end

-- ---- the log: debug.log (everything) and UE4SS.log (summaries) ---------------------------------------------------------
local T0 = os.clock()
local file, written = io.open(ROOT .. '/debug.log', 'a'), 0
if file then written = call(function() return file:seek('end') end) or 0 end
local full = false
local function detail(text)
    if not file or full then return end
    if written > CAP_BYTES then
        full = true
        text = 'log full (' .. CAP_BYTES .. ' bytes): nothing more is written here'
    end
    local line = string.format('%s %8.2f | %s\n', os.date('%Y-%m-%d %H:%M:%S'), os.clock() - T0, text)
    if pcall(function() file:write(line) file:flush() end) then written = written + #line end
end
local function say(text) print(TAG .. text .. '\n') detail(text) end

-- ---- state ---------------------------------------------------------------------------------------------------------
local S = {
    verdict = { can = nil, canT = -1, reason = nil, reasonT = -1, frames = 0, reasons = 0, hooked = false, nextTry = 0 },
    native = {},            -- the component's own verdict functions, if they ever fire from Lua
    last = { key = nil, beat = -10, idleBeat = -100, connected = false, claim = false, claimAt = 0, preview = false },
    world = nil,            -- the player controller's address: a new one is a new world
    seenRows = {},          -- rows dumped when first previewed
    totems = { byAddr = {}, n = 0 },
    mark = false, gameLogDue = nil, errors = 0, lastError = nil, events = 0,
}
local V_ = S.verdict

-- ---- the game's placeable rows -------------------------------------------------------------------------------------
local function placeableRow(name)
    for _, subsystem in ipairs(call(function() return FindAllOf('BuildingSubsystem') end) or {}) do
        local dt = valid(subsystem) and call(function() return subsystem.m_PlaceableDataTable end)
        local row = valid(dt) and call(function() return dt:FindRow(name) end)
        if row then return row end
    end
end

local FLAGS = { 'm_bRequiresTotem', 'm_bMustBeAttachedToSocket', 'm_bForceAutoAlign', 'm_AllowRotationByPlayer' }
local NAMES = { 'm_BuildableFaction', 'm_BuildableGroupType', 'm_BuildableTier' }
local function rowFields(name)
    local row = placeableRow(name)
    if not row then return nil end
    local f = {}
    for _, k in ipairs(FLAGS) do local v = call(function() return row[k] end) f[k] = v == nil and '?' or tostring(v) end
    for _, k in ipairs(NAMES) do f[k] = call(function() return row[k].Name:ToString() end) or '?' end
    local checks = {}
    local list = call(function() return row.m_CanBePlacedFunctions end)
    local n = list and call(function() return list:GetArrayNum() end)
    for i = 1, type(n) == 'number' and n or 0 do
        local c = call(function() return list[i] end)
        checks[#checks + 1] = valid(c) and (nameOf(c) or '?') or tostring(c)
    end
    f.checks = table.concat(checks, ', ')
    return f
end

local function describeRow(name)
    local f = rowFields(name)
    if not f then return name .. ': no such row in the placeable table' end
    return string.format('%s: requiresTotem=%s mustBeOnSocket=%s forceAutoAlign=%s rotatable=%s faction=%s group=%s tier=%s checks=[%s]',
        name, f.m_bRequiresTotem, f.m_bMustBeAttachedToSocket, f.m_bForceAutoAlign, f.m_AllowRotationByPlayer,
        f.m_BuildableFaction, f.m_BuildableGroupType, f.m_BuildableTier, f.checks)
end

-- What a WiseCore row has that its base game row (the one it was copied from) has not. Faction, group and tier are
-- meant to differ; a flag or a check function that differs is not.
local function diffRows(row, base)
    local a, b = rowFields(row), rowFields(base)
    if not a then return row .. ': no row' end
    if not b then return row .. ' against ' .. base .. ': the base row is missing' end
    local diffs = {}
    local keys = { 'm_bRequiresTotem', 'm_bMustBeAttachedToSocket', 'm_bForceAutoAlign', 'm_AllowRotationByPlayer', 'm_BuildableFaction',
        'm_BuildableGroupType', 'm_BuildableTier', 'checks' }
    for _, k in ipairs(keys) do
        if a[k] ~= b[k] then diffs[#diffs + 1] = k .. ': ' .. b[k] .. ' -> ' .. a[k] end
    end
    return row .. ' against its base ' .. base .. ': ' .. (#diffs > 0 and table.concat(diffs, '; ') or 'identical')
end

-- WiseCore's own view (Scripts/main.lua): the pieces found, which went into the tables, whether their rows are there.
local function wisecore()
    local ok, st = pcall(ctx.state)
    return ok and type(st) == 'table' and st or { found = {}, applied = {}, rows = {} }
end
-- The build groups (CDT_BuildableGroupData). A piece whose <row>_Group is not in the table the game reads is refused with
-- "Place a Sub-fief Console first" at every spot (the reporter's bug, fixed in 1.0.2: the game's table was another copy,
-- loaded again without our rows). Returns the text and a key that changes when the picture does.
local function groupsText()
    local g = wisecore().groups
    if type(g) ~= 'table' then return 'build groups: not checked (WiseCore has no tables yet)', 'unchecked' end
    local missing = g.missing or {}
    local same = g.live ~= nil and g.live == g.stored
    local text = string.format('build groups: the game reads table %s, WiseCore edited %s (%s), %d group(s) missing%s',
        hex(g.live), hex(g.stored), g.live == nil and 'the game has none loaded' or (same and 'the same table' or 'NOT the same table'),
        #missing, #missing > 0 and (': ' .. table.concat(missing, ', ')) or '')
    return text, hex(g.live) .. '|' .. hex(g.stored) .. '|' .. #missing
end
local function baseOf(row)
    for _, e in ipairs(wisecore().found or {}) do
        if e.piece and e.piece.row == row then return e.piece.base end
    end
end

-- Rows worth a line at every world start besides WiseCore's own: the game's, to compare with.
local VANILLA_ROWS = { 'SpiceSilo_Placeable', 'StorageContainer_Placeable', 'MediumWaterCistern_Placeable', 'Totem_Small_Placeable',
    'Totem_Placeable', 'NBS_AutoMiner' }

-- ---- consoles (DunePlaceableTotem) and the game's claim test -------------------------------------------------------
local function plotsOf(t)
    local data = call(function() return t.m_LandclaimSegmentsInfo.m_LandclaimSegmentsData end)
    local n = data and call(function() return #data end)
    if type(n) ~= 'number' then return nil, '?' end
    local cells = {}
    for i = 1, math.min(n, 60) do
        local x = call(function() return data[i].m_GridLocation.X end)
        local y = call(function() return data[i].m_GridLocation.Y end)
        if type(x) == 'number' and type(y) == 'number' then cells[#cells + 1] = '(' .. x .. ',' .. y .. ')' end
    end
    return n, table.concat(cells, ' ')
end

local function describeTotem(id, t)
    local plots, cells = plotsOf(t)
    return string.format('console %s: %s %s at %s, %s plot(s) %s, entity %s', id, classNameOf(t) or '?', hex(addressOf(t)),
        at(vec(call(function() return t:K2_GetActorLocation() end))), str(plots), cells or '',
        str(call(function() return t.EntityId.m_Id end)))
end

-- 'T1', 'T2'... for a console, in the order seen; the first sight is described in the log.
local function totemName(t)
    if not valid(t) then return 'none' end
    local a = addressOf(t)
    if not a then return '?' end
    local id = S.totems.byAddr[a]
    if not id then
        S.totems.n = S.totems.n + 1
        id = 'T' .. S.totems.n
        S.totems.byAddr[a] = id
        detail(describeTotem(id, t))
    end
    return id
end

local function allTotems()
    local list = {}
    for _, t in ipairs(call(function() return FindAllOf('DunePlaceableTotem') end) or {}) do
        if valid(t) then list[#list + 1] = t end
    end
    return list
end

-- The console whose land the game's own 3D test finds at a point (nil: none), and whether the player may use it.
local function claimAt(pc, p)
    local tu = permanent(TOTEM_UTILS)
    local t = tu and call(function() return tu:GetLocationLandclaimTotemImmediate(pc, V(p)) end)
    if valid(t) then return t end
end
local function allowed(t, pawn)
    local perm = permanent(PERMISSIONS)
    local ok = perm and valid(t) and valid(pawn) and call(function() return perm:IsActorAllowedToAccessLandclaimImmediate(t, pawn) end)
    return ok
end

-- "T1(ok)" / "T1(NOT allowed)" / "none"
local function claimText(pc, pawn, p)
    local t = claimAt(pc, p)
    if not t then return 'none', nil end
    local ok = allowed(t, pawn)
    return totemName(t) .. (ok == true and '(ok)' or ok == false and '(NOT allowed)' or '(allowed?)'), t
end

-- ---- the game's log ------------------------------------------------------------------------------------------------
local G = { path = nil, offset = nil, tried = false }
-- The game's log is nearly silent about building (a handful of lines a session), so a line is kept when it names the
-- topic; the generic words (fail, invalid, limit) are left out: BattlEye and the online services fill the log with them.
local TOPICS = { 'totem', 'landclaim', 'claim', 'fief', 'placeable', 'placement', 'buildable', 'building', 'canbeplaced',
    'plot', 'structure limit', 'restriction' }
local NOISE = { 'shaderlibrary', 'battleye' }
local function interesting(line)
    local l = line:lower()
    for _, k in ipairs(NOISE) do if l:find(k, 1, true) then return false end end
    for _, k in ipairs(TOPICS) do if l:find(k, 1, true) then return true end end
    return false
end
local function gameLogPath()
    if G.path or G.tried then return G.path end
    G.tried = true
    local dir
    local ksl = permanent(KISMET)
    local s = ksl and call(function() return ksl:GetProjectSavedDirectory() end)
    if s ~= nil then dir = type(s) == 'string' and s or call(function() return s:ToString() end) end
    if not dir or dir == '' then
        local base = os.getenv('LOCALAPPDATA')
        dir = base and (base .. '/DuneSandbox/Saved/') or nil
    end
    if not dir then return nil end
    dir = dir:gsub('\\', '/')
    if dir:sub(-1) ~= '/' then dir = dir .. '/' end
    G.path = dir .. 'Logs/DuneSandbox.log'
    return G.path
end

-- Copies the game's log lines about building and claims that are new since the last call. `whole`: from the start.
local function copyGameLog(why, whole, cap)
    local path = gameLogPath()
    if not path then return end
    local f = io.open(path, 'rb')
    if not f then
        if not G.missing then G.missing = true detail('game log: cannot open ' .. path) end
        return
    end
    local size = call(function() return f:seek('end') end) or 0
    local from = G.offset or 0
    if whole then from = 0 end
    if size < from then from = 0 end                       -- the game started a new log
    local want = size - from
    if want > 4 * 1024 * 1024 then from = size - 4 * 1024 * 1024 want = 4 * 1024 * 1024 end
    local data = ''
    if want > 0 and pcall(function() f:seek('set', from) end) then data = f:read(want) or '' end
    f:close()
    G.offset = size
    local n, shown = 0, 0
    for line in data:gmatch('[^\r\n]+') do
        if interesting(line) then
            n = n + 1
            if shown < (cap or 60) then
                shown = shown + 1
                detail('GAMELOG ' .. why .. ': ' .. line:sub(1, 300))
            end
        end
    end
    if n > shown then detail(string.format('GAMELOG %s: %d more matching line(s) not shown', why, n - shown)) end
end

-- ---- the game's verdict: hooks only store -------------------------------------------------------------------------
local function hookVerdict(now)
    if V_.hooked or now < V_.nextTry then return end
    V_.nextTry = now + 5
    local ok = pcall(RegisterHook, INDICATOR .. 'ShowCanPlaceIndicator', function(_, can)
        V_.can, V_.canT, V_.frames = call(function() return can:get() end), os.clock(), V_.frames + 1
    end)
    if not ok then return end
    local ok2 = pcall(RegisterHook, INDICATOR .. 'SetBlockedReason', function(_, reason)
        V_.reason, V_.reasonT, V_.reasons = call(function() return reason:get():ToString() end) or '', os.clock(), V_.reasons + 1
    end)
    V_.hooked = true
    say('hooked the build indicator: ShowCanPlaceIndicator ok, SetBlockedReason ' .. (ok2 and 'ok' or 'FAILED'))
end

-- The component's own verdict functions: the game calls them natively, so they should never fire from Lua; if one
-- does, its text is the exact reason.
for _, name in ipairs({ 'UpdateCanBePlacedWidget', 'OnUpdateBrushCanBePlaced', 'OnUpdateHighlightedBuildable' }) do
    local ok = pcall(RegisterHook, COMPONENT .. name, function(_, can, reason)
        local n = S.native[name] or { calls = 0 }
        n.calls, n.can, n.t = n.calls + 1, call(function() return can:get() end), os.clock()
        n.reason = call(function() return reason:get():ToString() end)
        S.native[name] = n
    end)
    detail('hook ' .. name .. ': ' .. (ok and 'registered' or 'FAILED'))
end

-- The result of a placement action the player sent (a refusal arrives here when the game asks for the callback).
local RESULT_NAMES = { [100] = 'Fail', [103] = 'Overlaps', [104] = 'LandClaim', [113] = 'NoTotem', [116] = 'MissingMaterials',
    [130] = 'OverMaxAllowedDistance' }
do
    local enum = permanent('/Script/DuneSandbox.EBuildingSystemActionResult')
    if enum then
        pcall(function() enum:ForEachName(function(name, value) RESULT_NAMES[value] = (name:ToString():gsub('^.*::', '')) end) end)
    end
end
for _, class in ipairs({ 'PlayerActionSystemHandler', 'BuildingSystemActionHandler' }) do
    for _, fn in ipairs({ 'ClientListenActionResponse', 'ClientListenActionResponseUnreliable' }) do
        local ok = pcall(RegisterHook, '/Script/DuneSandbox.' .. class .. ':' .. fn, function(_, payload, code)
            S.events = S.events + 1
            if S.events > 3000 then return end
            local c = call(function() return code:get() end)
            say(string.format('ACTION RESPONSE (%s:%s): result %s = %s, payload %s', class, fn, str(c),
                RESULT_NAMES[c] or '?', str(call(function() return classNameOf(payload:get()) end))))
        end)
        detail('hook ' .. class .. ':' .. fn .. ': ' .. (ok and 'registered' or 'not registered'))
    end
end

-- Something was built: the success side of the picture.
for _, spec in ipairs({
    { 'OnPlaceableSpawned', function(p) local o = call(function() return p:get() end)
        return valid(o) and string.format('%s (%s) at %s', classNameOf(o) or '?', str(call(function() return o.m_BuildingType.Name:ToString() end)),
            at(vec(call(function() return o:K2_GetActorLocation() end)))) or 'invalid' end },
    { 'OnBuildingSpawnComplete', function(p) local o = call(function() return p:get() end)
        return valid(o) and (classNameOf(o) or '?') or 'invalid' end },
}) do
    local ok = pcall(RegisterHook, COMPONENT .. spec[1], function(_, p)
        S.events = S.events + 1
        if S.events <= 3000 then say('BUILT (' .. spec[1] .. '): ' .. str(call(function() return spec[2](p) end))) end
    end)
    detail('hook ' .. spec[1] .. ': ' .. (ok and 'registered' or 'FAILED'))
end

-- The build-category restrictions the server sends (limits by category, per server and per map).
do
    local ok = pcall(RegisterHook, COMPONENT .. 'OnReceivedDeployableRestrictionsResponse', function(_, _, statuses)
        S.events = S.events + 1
        if S.events > 3000 then return end
        local s = call(function() return statuses:get() end)
        local parts = {}
        for _, field in ipairs({ 'RestrictionStatusesInServer', 'RestrictionStatusesInCurrentMap' }) do
            local items = {}
            local m = s and call(function() return s[field] end)
            if m then pcall(function() m:ForEach(function(k, v)
                if #items < 40 then items[#items + 1] = str(call(function() return k:get() end)) .. '=' .. str(call(function() return v:get() end)) end
            end) end) end
            parts[#parts + 1] = field .. ' {' .. table.concat(items, ', ') .. '}'
        end
        say('RESTRICTIONS received: ' .. table.concat(parts, ' '))
    end)
    detail('hook OnReceivedDeployableRestrictionsResponse: ' .. (ok and 'registered' or 'FAILED'))
end

-- ---- what is out now -----------------------------------------------------------------------------------------------
-- The player's build state: { pc, pawn, comp, h, brush, preview, row, kind } (fields missing when not there).
local function context()
    local c = {}
    c.pc = call(function() return FindFirstOf('DunePlayerController') end)
    if not valid(c.pc) then c.pc = nil return c, 'no player controller' end
    c.pawn = call(function() return c.pc.Pawn end)
    if not valid(c.pawn) then c.pawn = nil return c, 'no pawn' end
    c.pawnClass = classNameOf(c.pawn)
    c.comp = call(function() return c.pawn.m_DuneBuildSystemComponent end)
    if not valid(c.comp) then c.comp = nil return c, 'the pawn (' .. str(c.pawnClass) .. ') has no build component' end
    c.h = call(function() return c.comp.m_BrushHandler end)
    if not valid(c.h) then c.h = nil return c, 'no brush handler' end
    c.brush = call(function() return c.h.m_BuildableBrush end)
    if not valid(c.brush) then c.brush = nil return c end
    local placeable = permanent(PLACEABLE_BRUSH)
    c.brushClass = classNameOf(c.brush)
    if placeable and call(function() return c.brush:IsA(placeable) end) == true then
        c.preview = call(function() return c.brush.m_PlaceableBlueprint end)
        if valid(c.preview) then
            c.previewClass = classNameOf(c.preview)
            c.row = call(function() return c.preview.m_BuildingType.Name:ToString() end)
            c.kind = 'placeable'
        else
            c.preview = nil
        end
    else
        c.kind = 'building piece'
        c.row = call(function() return c.brush.m_BuildableType.Name:ToString() end)
    end
    return c
end

-- The point under the crosshair: { p, normalZ, actor, part } or nil.
local function crosshair(c)
    local cam = call(function() return c.pc.PlayerCameraManager end)
    if not valid(cam) then return nil end
    local from = vec(call(function() return cam:GetCameraLocation() end))
    local turn = call(function() return cam:GetCameraRotation() end)
    local pitch, yaw = call(function() return turn.Pitch end), call(function() return turn.Yaw end)
    local kismet = permanent(KISMET)
    if not (from and kismet and type(pitch) == 'number' and type(yaw) == 'number') then return nil end
    local p, y = math.rad(pitch), math.rad(yaw)
    local to = { x = from.x + math.cos(p) * math.cos(y) * 3000, y = from.y + math.cos(p) * math.sin(y) * 3000,
        z = from.z + math.sin(p) * 3000 }
    local ignore, hit = {}, {}
    if valid(c.brush) then ignore[#ignore + 1] = c.brush end
    if valid(c.preview) then ignore[#ignore + 1] = c.preview end
    local struck = call(function()
        return kismet:LineTraceSingle(c.pawn, V(from), V(to), 0, false, ignore, 0, hit, true, ZERO, ZERO, 0)
    end)
    if struck ~= true then return nil end
    local point = vec(call(function() return hit.ImpactPoint end))
    if not point then return nil end
    local normal = vec(call(function() return hit.ImpactNormal end))
    local actor = call(function() return hit.HitObjectHandle.Actor:Get() end)
    local part = call(function() return hit.Component:Get() end)
    return { p = point, nz = normal and normal.z, actor = valid(actor) and classNameOf(actor) or nil,
        part = valid(part) and classNameOf(part) or nil }
end


-- What decides whether the moment changed, read every tick (cheap): where the player and the preview are, the console
-- the game says the player is connected to, and which console its claim test finds at the player and at the preview.
local function measure(c)
    local m = {}
    m.pawnAt = c.pawn and vec(call(function() return c.pawn:K2_GetActorLocation() end))
    m.previewAt = c.brush and vec(call(function() return c.brush:K2_GetActorLocation() end))
    local connected = c.comp and call(function() return c.comp.m_ConnectedTotem end)
    m.connected = valid(connected) and totemName(connected) or 'none'
    m.atPawn = m.pawnAt and claimText(c.pc, c.pawn, m.pawnAt) or 'n/a'
    m.atPreview = m.previewAt and claimText(c.pc, c.pawn, m.previewAt) or 'n/a'
    m.key = string.format('%s|%s|%s|%s|%s|%s', str(c.row), str(V_.can), str(V_.reason), m.connected, m.atPreview, m.atPawn)
    -- the console is empty but the game's own test finds one at the preview (or the other way round): the two should agree
    m.mismatch = c.brush ~= nil and m.atPreview ~= 'n/a' and (m.connected == 'none') ~= (m.atPreview == 'none')
    m.text = string.format('%s can=%s reason="%s" connected=%s claim@pawn=%s claim@preview=%s%s', c.row or 'no preview',
        str(V_.can), str(V_.reason), m.connected, m.atPawn, m.atPreview,
        m.mismatch and ' MISMATCH(connected vs claim test at preview)' or '')
    return m
end

local function age(t) return t >= 0 and string.format('%.2fs ago', os.clock() - t) or 'never' end

-- The full picture of the moment, in the log (the dearer reads: the crosshair, the heights, every console's distance).
local function snapshot(c, why, m)
    local previewYaw = c.brush and call(function() return c.brush:K2_GetActorRotation().Yaw end)
    local cross = c.pawn and c.brush and crosshair(c)
    local translate = c.h and vec(call(function() return c.h.m_FreeTranslate end))
    local steered = call(function() return ModRef:GetSharedVariable(STEERED) end)
    local brushAt = c.brush and addressOf(c.brush)
    local resources = c.comp and call(function() return c.comp.m_AvailableResourcesHandler end)
    local subscribed = valid(resources) and call(function() return resources.m_SubscribedResourcesTotem end)
    local reference = valid(resources) and call(function() return resources.m_SubscribedResourcesReferencePlaceable end)
    local heights = {}
    if m.previewAt then
        for _, dz in ipairs({ -300, -100, 0, 100, 300 }) do
            heights[#heights + 1] = (dz >= 0 and '+' or '') .. dz .. '=' ..
                claimText(c.pc, c.pawn, { x = m.previewAt.x, y = m.previewAt.y, z = m.previewAt.z + dz })
        end
    end
    local atCross, atCross100 = 'n/a', 'n/a'
    if cross then
        atCross = claimText(c.pc, c.pawn, cross.p)
        atCross100 = claimText(c.pc, c.pawn, { x = cross.p.x, y = cross.p.y, z = cross.p.z + 100 })
    end

    detail(string.format('SNAPSHOT [%s] %s: row=%s preview=%s brush=%s', why, c.kind or 'no preview', str(c.row), str(c.previewClass),
        str(c.brushClass)))
    local base = c.row and baseOf(c.row)
    if base then
        detail('  row now: ' .. describeRow(c.row))
        detail('  ' .. diffRows(c.row, base))
    end
    detail(string.format('  verdict: can=%s (set %s), reason="%s" (set %s); indicator calls: %d verdicts, %d reasons; hooked=%s',
        str(V_.can), age(V_.canT), str(V_.reason), age(V_.reasonT), V_.frames, V_.reasons, tostring(V_.hooked)))
    detail('  ' .. groupsText())
    for name, n in pairs(S.native) do
        detail(string.format('  component %s fired from Lua %d time(s): can=%s reason="%s"', name, n.calls, str(n.can), str(n.reason)))
    end
    detail(string.format('  player: pawn %s at %s; controller %s', str(c.pawnClass), at(m.pawnAt), hex(c.pc and addressOf(c.pc))))
    detail(string.format('  preview: at %s yaw %s, free translate %s, steered by another mod: %s',
        at(m.previewAt), previewYaw and string.format('%.1f', previewYaw) or 'n/a', at(translate),
        (steered and steered ~= 0) and (steered == brushAt and 'THIS preview' or ('another preview ' .. hex(steered))) or 'no'))
    detail(string.format('  crosshair: %s, surface normal z %s, actor %s, part %s', at(cross and cross.p),
        cross and cross.nz and string.format('%.2f', cross.nz) or 'n/a', str(cross and cross.actor), str(cross and cross.part)))
    detail(string.format('  connected console (m_ConnectedTotem): %s; build resources subscribed to: %s, reference: %s',
        m.connected, valid(subscribed) and totemName(subscribed) or 'none', valid(reference) and totemName(reference) or 'none'))
    detail(string.format('  claim test at: pawn=%s, preview=%s, crosshair=%s, crosshair+100=%s', m.atPawn, m.atPreview, atCross, atCross100))
    detail('  claim test at the preview, heights (cm): ' .. (#heights > 0 and table.concat(heights, '  ') or 'n/a'))
    local near, from = {}, m.previewAt or m.pawnAt
    for _, t in ipairs(allTotems()) do
        local l = vec(call(function() return t:K2_GetActorLocation() end))
        if l and from then
            near[#near + 1] = string.format('%s %.0f cm away (dz %.0f)', totemName(t), math.sqrt((l.x - from.x) ^ 2 + (l.y - from.y) ^ 2), l.z - from.z)
        end
    end
    detail('  consoles from the ' .. (m.previewAt and 'preview' or 'player') .. ': ' .. (#near > 0 and table.concat(near, '; ') or 'none found'))
end

-- ---- world start / marker dump -----------------------------------------------------------------------------------
local function dumpWorld(c, why)
    detail(string.rep('-', 100))
    say(string.format('WORLD DUMP (%s): WiseCore DEBUG build %s, %s', why, VERSION, os.date('%Y-%m-%d %H:%M:%S')))
    local language = call(function()
        local lib = permanent('/Script/Engine.Default__KismetInternationalizationLibrary')
        local l = lib and lib:GetCurrentLanguage()
        return type(l) == 'string' and l or l:ToString()
    end)
    detail('game language: ' .. str(language) .. '; mod folder: ' .. ROOT .. '; game log: ' .. str(gameLogPath()))
    local settings = permanent('/Script/DuneSandbox.Default__BuildingSettings')
    detail('building settings: m_MaxNumLandclaimSegments=' .. str(settings and call(function() return settings.m_MaxNumLandclaimSegments end)))
    local totems = allTotems()
    detail(#totems .. ' console(s) in the world:')
    for i, t in ipairs(totems) do
        if i <= 30 then
            local id = totemName(t)
            local ok = c.pawn and allowed(t, c.pawn)
            detail(string.format('  %s may be used by this player: %s', id, str(ok)))
        end
    end
    local wc = wisecore()
    local pieces, appliedCount = wc.found or {}, 0
    for _ in pairs(wc.applied or {}) do appliedCount = appliedCount + 1 end
    detail(string.format('WiseCore: %d piece(s) found, %d applied to the tables, build tables found: %s, every piece row present: %s%s',
        #pieces, appliedCount, str(wc.tablesFound), str(wc.present), wc.note and (' (' .. wc.note .. ')') or ''))
    detail((groupsText()))
    for _, e in ipairs(pieces) do
        local a = wc.applied and e.piece and wc.applied[e.piece.row]
        detail(string.format('  %s (mod %s): from %s, applied=%s, class %s', str(e.piece and e.piece.row), str(e.mod),
            str(e.piece and e.piece.base), tostring(a ~= nil), str(a and a.class)))
    end
    for _, e in ipairs(pieces) do
        if e.piece then
            detail('row ' .. describeRow(e.piece.row))
            detail('  ' .. diffRows(e.piece.row, e.piece.base))
        end
    end
    for _, name in ipairs(VANILLA_ROWS) do detail('row ' .. describeRow(name)) end
    detail(string.format('hooks: build indicator %s', V_.hooked and 'on' or 'not yet (hooked when the first preview is out)'))
    copyGameLog('world', true, 150)
end

-- ---- one pass ------------------------------------------------------------------------------------------------------
local function tick()
    local now = os.clock()
    local c, why = context()
    -- A world dump when a new player controller or a new character (one with a build component, not a vehicle) is there:
    -- at the main menu there is a controller but no character, and "may this player use the console" needs the character.
    local worldId = c.pc and addressOf(c.pc)
    local characterId = c.comp and addressOf(c.pawn)
    if worldId and worldId ~= S.world then
        S.world = worldId
        S.dumpWhy = 'player controller ' .. hex(worldId)
    end
    if characterId and characterId ~= S.character then
        S.character = characterId
        S.dumpWhy = (S.dumpWhy and (S.dumpWhy .. ', ') or '') .. 'character ' .. hex(characterId)
    end
    if S.dumpWhy and c.comp then
        dumpWorld(c, S.dumpWhy)
        S.dumpWhy = nil
    end
    local out = c.brush ~= nil
    if out then hookVerdict(now) end
    if out and c.row and not S.seenRows[c.row] then
        S.seenRows[c.row] = true
        detail('FIRST PREVIEW of ' .. c.row .. ' (' .. str(c.kind) .. '): ' .. describeRow(c.row))
        local base = baseOf(c.row)
        if base then detail('  a WiseCore piece: ' .. diffRows(c.row, base)) end
    end

    if now - (S.last.groupsAt or -100) >= BEAT_S then
        S.last.groupsAt = now
        local text, key = groupsText()
        if key ~= S.last.groupsKey then
            S.last.groupsKey = key
            say(text)
            S.gameLogDue = now + 1.5
        end
    end

    local m = measure(c)
    if S.mark then
        S.mark = false
        snapshot(c, 'MARK F8', m)
        say('USER MARK (F8): ' .. m.text)
        dumpWorld(c, 'F8')
        S.gameLogDue = now + 1.5
    end

    if out then
        S.last.idleBeat = now
        if m.key ~= S.last.key or not S.last.preview then
            snapshot(c, S.last.preview and 'change' or 'preview out', m)
            S.last.full = now
            S.last.key, S.last.beat = m.key, now
            say(m.text)
            S.gameLogDue = now + 1.5
        elseif now - S.last.beat >= BEAT_S then
            S.last.beat = now
            if now - (S.last.full or -100) >= FULL_BEAT_S then
                S.last.full = now
                snapshot(c, 'beat', m)
            end
            detail('HEARTBEAT ' .. m.text)
        end
        S.last.preview = true
    else
        if S.last.preview then
            S.last.preview, S.last.key = false, nil
            say('preview put away')
        end
        local key = m.connected .. '|' .. m.atPawn
        if key ~= S.last.connectedKey then
            say(string.format('NO PREVIEW: connected console %s, claim test at the player %s (player at %s; %s)', m.connected,
                m.atPawn, at(m.pawnAt), why or 'ok'))
            S.last.connectedKey, S.last.idleBeat = key, now
            S.gameLogDue = now + 1.5
        elseif now - S.last.idleBeat >= IDLE_BEAT_S then
            S.last.idleBeat = now
            detail(string.format('IDLE connected console %s, claim test at the player %s, player at %s', m.connected, m.atPawn, at(m.pawnAt)))
        end
    end

    if S.gameLogDue and now >= S.gameLogDue then
        S.gameLogDue = nil
        copyGameLog('after a change')
        S.last.gameLog = now
    elseif now - (S.last.gameLog or now) >= GAMELOG_S then
        S.last.gameLog = now
        copyGameLog('periodic', false, 30)
    end
end

-- ---- start ---------------------------------------------------------------------------------------------------------
detail(string.rep('=', 100))
say(string.format('DEBUG build of WiseCore %s ready: read-only diagnostics, log %s/debug.log (everything) and UE4SS.log (summaries); F8 marks a moment', VERSION, ROOT))

pcall(function()
    RegisterKeyBind(Key.F8, function() S.mark = true end)
end)

LoopInGameThreadWithDelay(TICK_MS, function()
    local ok, err = pcall(tick)
    if not ok then
        S.errors = S.errors + 1
        if err ~= S.lastError or S.errors % 100 == 1 then say('error (' .. S.errors .. '): ' .. tostring(err)) end
        S.lastError = err
    end
end)
end
