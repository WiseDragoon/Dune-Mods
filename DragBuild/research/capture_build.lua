-- DragBuild research (DevBridge, 2026-12-02): watch what the game does when the player builds by hand.
-- ONLY READS: no game value is written and nothing is placed. Temporary: it stops itself after 15 minutes.
--   start:  tools/bridge.sh DragBuild/research/capture_build.lua
--   report: tools/bridge.sh -e 'return S.dragcap.report()'
--   stop:   tools/bridge.sh -e 'return S.dragcap.stop("done")'
-- Every line also goes to DevBridge/bridge/dragcap.txt, so a crash or restart does not lose it.
--
-- What it records:
--   * every BuildingSystemAction object the game creates. A hook on ServerPerformAction never fires in single-player
--     (StorageSorter/research/watch_actions.lua), so new objects are watched instead. Each one gets the player's brush
--     at creation, then all reflected fields and the raw object bytes on the next tick, once the game has filled it;
--   * left mouse button down and up (PlayerController:IsInputKeyDown, polled every frame), with the brush state, only
--     while a build brush is out;
--   * pieces the player's building component reports added (OnBuildingPieceAdded), with their world transform;
--   * the server's debug answers to actions (ClientAfterServerExecuctionDebugResponse, raw ActionResult bytes);
--   * the resource amounts the build menu is sent (ClientUpdateAvailableBuildingResources), whenever they change.
--
-- House rules (MODDING-NOTES "UE4SS Lua traps"): valid() before any use of an object; typed reflection getters only
-- after checking the property kind; no UObject kept across frames (the controller is found again by path every time).
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/dragcap.txt'
local LIMIT_S = 15 * 60
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local hasN = N.available()

if S.dragcap and S.dragcap.on then return 'already capturing (' .. #S.dragcap.lines .. ' lines so far)' end

local cap = { on = true, lines = {}, hooks = {}, count = {}, started = os.clock() }
S.dragcap = cap

local function out(line)
    line = string.format('%8.3f %s', os.clock() - cap.started, line)
    if #cap.lines < 4000 then cap.lines[#cap.lines + 1] = line end
    local f = io.open(FILE, 'a')
    if f then
        f:write(line, '\n')
        f:close()
    end
end

-- ---- formatting ------------------------------------------------------------------------------------------------
local function num(x) return type(x) == 'number' and string.format('%.2f', x) or tostring(x) end
local function vec(v) return '(' .. num(v.X) .. ', ' .. num(v.Y) .. ', ' .. num(v.Z) .. ')' end
local function rot(r) return '(P ' .. num(r.Pitch) .. ', Y ' .. num(r.Yaw) .. ', R ' .. num(r.Roll) .. ')' end
local function quat(q) return string.format('(%.5f, %.5f, %.5f, %.5f)', q.X, q.Y, q.Z, q.W) end
local function xform(t) return 'T' .. vec(t.Translation) .. ' Q' .. quat(t.Rotation) .. ' S' .. vec(t.Scale3D) end
local function safe(fn)
    local ok, s = pcall(fn)
    return ok and tostring(s) or ('<' .. tostring(s) .. '>')
end

-- ---- the player, always found again (by path once known: a hit costs about 0.005 ms) -----------------------------
local pcPath
local stop -- forward
local function playerController()
    if pcPath then
        local pc = StaticFindObject(pcPath)
        if valid(pc) then return pc end
        pcPath = nil
        stop('the player controller is gone (world changed)')
        return nil
    end
    local pc = FindFirstOf('DunePlayerController')
    if valid(pc) then
        pcPath = full(pc):match('^%S+ (.+)$')
        return pc
    end
    return nil
end

local function buildParts()
    local pc = playerController()
    local pawn = pc and pc.Pawn
    if not valid(pawn) then return nil end
    local bc = pawn.m_DuneBuildSystemComponent
    if not valid(bc) then return nil end
    local bh = bc.m_BrushHandler
    return bc, (valid(bh) and bh or nil)
end

-- Offset and size of the ghosts handler's snapped ghost, from reflection (for its raw bytes).
local GHOST_OFF, GHOST_SIZE
do
    local c = StaticFindObject('/Script/DuneSandbox.BuildingSystemGhostsHandler')
    if valid(c) then
        c:ForEachProperty(function(p)
            if fname(p) == 'm_SnappedPotentialBuildGhost' then
                GHOST_OFF = p:GetOffset_Internal()
                GHOST_SIZE = hasN and N.layout(p) or nil
            end
        end)
    end
end

local function brushState(withGhostBytes)
    local bc, bh = buildParts()
    if not bh then return 'no build component' end
    local parts = { 'mode=' .. safe(function() return bh.m_BuildingMode end) }
    local b = bh.m_BuildableBrush
    if valid(b) then
        parts[#parts + 1] = 'brush=' .. fname(b:GetClass())
        parts[#parts + 1] = 'type=' .. safe(function() return b.m_BuildableType.Name:ToString() end)
        parts[#parts + 1] = 'holo=' .. safe(function() return b:IsHologram() end)
        parts[#parts + 1] = 'at=' .. safe(function() return vec(b:K2_GetActorLocation()) end)
        parts[#parts + 1] = 'rot=' .. safe(function() return rot(b:K2_GetActorRotation()) end)
    else
        parts[#parts + 1] = 'brush=none'
    end
    local snap = bh.m_SnappedToBuildable
    parts[#parts + 1] = 'snappedTo=' .. (valid(snap) and full(snap) or 'none') .. '#' .. safe(function() return bh.m_SnappedToIndex end)
    parts[#parts + 1] = 'freeRot=' .. safe(function() return rot(bh.m_FreeRotation) end)
    parts[#parts + 1] = 'freeTr=' .. safe(function() return vec(bh.m_FreeTranslate) end)
    local gh = bc.m_GhostsHandler
    if valid(gh) then
        local okT, target = pcall(function() return gh.m_SnappedPotentialBuildGhost.TargetBuildable end)
        parts[#parts + 1] = 'ghostTarget=' .. ((okT and valid(target)) and full(target) or 'none')
        local n = 0
        pcall(function() gh.m_ValidGhostActorPositions:ForEach(function() n = n + 1 end) end)
        parts[#parts + 1] = 'ghosts=' .. n
        if withGhostBytes and hasN and GHOST_OFF and GHOST_SIZE then
            local raw = N.read(gh:GetAddress() + GHOST_OFF, GHOST_SIZE)
            parts[#parts + 1] = '\n      snappedGhost raw ' .. (raw and N.hex(raw) or '?')
        end
    end
    local pred = bc.m_CurrentClientPredictedBuildableBrush
    parts[#parts + 1] = 'predictedBrush=' .. (valid(pred) and full(pred) or 'none')
    return table.concat(parts, ' ')
end

local function brushOut()
    local _, bh = buildParts()
    return bh ~= nil and valid(bh.m_BuildableBrush)
end

-- ---- dumping an action ---------------------------------------------------------------------------------------------
local SIMPLE = { BoolProperty = true, ByteProperty = true, EnumProperty = true, IntProperty = true, Int8Property = true,
    Int16Property = true, Int64Property = true, UInt16Property = true, UInt32Property = true, UInt64Property = true,
    FloatProperty = true, DoubleProperty = true }
local TEXTS = { StrProperty = true, NameProperty = true, TextProperty = true }

local function isStringEnum(st)
    local s = st
    for _ = 1, 4 do
        if not valid(s) then return false end
        if fname(s) == 'StringEnumValue' then return true end
        local ok, sup = pcall(function() return s:GetSuperStruct() end)
        if not ok then return false end
        s = sup
    end
    return false
end

local function structValue(v, sname, addr, size)
    if sname == 'Vector' then return vec(v) end
    if sname == 'Rotator' then return rot(v) end
    if sname == 'Transform' then return xform(v) end
    if sname == 'BuildableInfo' then
        local a, c = v.m_BuildableActor, v.m_BuildingComponent
        return string.format('{hash=%s actor=%s comp=%s index=%s}', tostring(v.m_PositionHash),
            valid(a) and full(a) or 'none', valid(c) and full(c) or 'none', tostring(v.m_BuildingComponentIndex))
    end
    if hasN and addr then
        local raw = N.read(addr, math.min(size or 16, 128))
        return 'raw ' .. (raw and N.hex(raw) or '?')
    end
    return '?'
end

local function dump(obj, stopAt)
    local list = {}
    local c = obj:GetClass()
    for _ = 1, 8 do
        if not valid(c) then break end
        local level = fname(c)
        if level == stopAt then break end
        c:ForEachProperty(function(p)
            local name = fname(p)
            local kind = p:GetClass():GetFName():ToString()
            local ok, value = pcall(function()
                if SIMPLE[kind] then return tostring(obj[name]) end
                if TEXTS[kind] then return '"' .. obj[name]:ToString() .. '"' end
                if kind == 'ObjectProperty' then
                    local o = obj[name]
                    return valid(o) and full(o) or 'none'
                end
                if kind == 'StructProperty' then
                    local st = p:GetStruct()
                    local sname = valid(st) and fname(st) or '?'
                    local v = obj[name]
                    if isStringEnum(st) then return sname .. ':' .. v.Name:ToString() end
                    return sname .. ' ' .. structValue(v, sname, obj:GetAddress() + p:GetOffset_Internal(),
                        hasN and N.layout(p) or nil)
                end
                return '(' .. kind .. ')'
            end)
            list[#list + 1] = string.format('    %s.%s = %s', level, name, ok and tostring(value) or ('<' .. tostring(value) .. '>'))
        end)
        local ok, sup = pcall(function() return c:GetSuperStruct() end)
        c = ok and sup or nil
    end
    return list
end

-- ---- 1. new building actions ---------------------------------------------------------------------------------------
-- For walls (DragBuild 0.2): the game's snap points (ghost instances of the brush's piece) near a placement, and each
-- piece's model bounds once.
local function yawOf(q) -- a rotation about Z only
    local y = math.deg(2 * math.atan(q.Z, q.W)) % 360
    return y > 180 and y - 360 or y
end
local function ghostsNear(at)
    local _, bc = buildParts()
    local gh = bc and bc.m_GhostsHandler
    local h = valid(gh) and gh.m_GhostBuildingComponent
    if not valid(h) then return 'no ghost component' end
    local n, near = h:GetInstanceCount(), {}
    for i = 0, n - 1 do
        local t = {}
        if h:GetInstanceTransform(i, t, true) and t.Translation then
            local p = t.Translation
            local d = math.sqrt((p.X - at.X) ^ 2 + (p.Y - at.Y) ^ 2 + (p.Z - at.Z) ^ 2)
            if d < 1300 then near[#near + 1] = { d = d, s = string.format('(%.0f, %.0f, %.0f) yaw %.0f', p.X - at.X, p.Y - at.Y, p.Z - at.Z, yawOf(t.Rotation)) } end
        end
    end
    table.sort(near, function(a, b) return a.d < b.d end)
    local seen, list = {}, {}
    for _, g in ipairs(near) do
        if not seen[g.s] then seen[g.s] = true list[#list + 1] = g.s end -- the HISM repeats each ghost (LODs)
        if #list >= 24 then break end
    end
    return string.format('%d instances; within 13 m, relative to the piece: %s', n, table.concat(list, ' | '))
end
cap.bounds = {}
local function meshBounds(row)
    if cap.bounds[row] then return end
    cap.bounds[row] = true
    local _, bh = buildParts()
    local b = bh and bh.m_BuildableBrush
    local c = valid(b) and b.m_ModuleMeshComponent
    local m = valid(c) and c.StaticMesh
    if not valid(m) then return end
    local box = m:GetBoundingBox()
    out(string.format('MESH %s: %s, bounds X %.0f..%.0f, Y %.0f..%.0f, Z %.0f..%.0f', row, fname(m), box.Min.X, box.Max.X,
        box.Min.Y, box.Max.Y, box.Min.Z, box.Max.Z))
end

NotifyOnNewObject('/Script/DuneSandbox.BuildingSystemAction', function(action)
    if S.dragcap ~= cap or not cap.on then return true end -- unregisters (on its next call, see MODDING-NOTES)
    local ok, err = pcall(function()
        if not valid(action) then return end
        local cls = fname(action:GetClass())
        cap.count[cls] = (cap.count[cls] or 0) + 1
        local seq = cap.count[cls]
        if cls == 'BuildingSystemActionGetLastPlacedBy' and seq > 2 then return end -- hover info, frequent
        -- The game makes a FillHologram action every frame while a build brush is out (the client's check of the piece
        -- under the crosshair: 7761 in 3 minutes on 2026-12-02), so keep at most one every 2 s.
        if cls == 'BuildingSystemActionFillHologram' then
            if cap.lastFill and os.clock() - cap.lastFill < 2 then return end
            cap.lastFill = os.clock()
        end
        local path = full(action):match('^%S+ (.+)$')
        out(string.format('NEW %s #%d | brush now: %s', cls, seq, brushState(true)))
        ExecuteInGameThread(function()
            if S.dragcap ~= cap then return end
            local ok2, err2 = pcall(function()
                local a = path and StaticFindObject(path)
                if not valid(a) then
                    out('  ' .. cls .. ' #' .. seq .. ': gone before it could be read')
                    return
                end
                out('  ' .. cls .. ' #' .. seq .. ' (next tick) ' .. path)
                for _, l in ipairs(dump(a, 'PlayerActionSystemMessage')) do out(l) end
                if cls == 'BuildingSystemActionAddModule' then
                    local row = a.m_BuildableType.Name:ToString()
                    local okM, errM = pcall(meshBounds, row)
                    if not okM then out('  (bounds: ' .. tostring(errM) .. ')') end
                    local l = a.m_LocationZeroOrigin
                    local okG, g = pcall(ghostsNear, { X = l.X, Y = l.Y, Z = l.Z })
                    out('  GHOSTS ' .. (okG and g or ('error ' .. tostring(g))))
                end
                if hasN then
                    local raw = N.read(a:GetAddress(), 0x210)
                    out('    raw[0x210] ' .. (raw and N.hex(raw) or '?'))
                end
                out('  brush after: ' .. brushState(false))
            end)
            if not ok2 then out('  ERROR reading ' .. cls .. ': ' .. tostring(err2)) end
        end)
    end)
    if not ok then out('ERROR in the new-action callback: ' .. tostring(err)) end
    return false
end)

-- ---- 2. left mouse button, while a build brush is out -----------------------------------------------------------
local key = { KeyName = FName('LeftMouseButton') }
local down, downAt, quiet = false, 0, 0
cap.loop = LoopInGameThreadWithDelay(1, function()
    if S.dragcap ~= cap or not cap.on then return end
    if os.clock() - cap.started > LIMIT_S then
        stop('15-minute limit')
        return
    end
    local pc = playerController()
    if not pc then return end
    local ok, now = pcall(function() return pc:IsInputKeyDown(key) end)
    if not ok or now == down then return end
    down = now
    if not brushOut() then
        quiet = quiet + 1 -- clicks outside build mode are only counted
        return
    end
    if now then
        downAt = os.clock()
        out('LMB DOWN | ' .. brushState(false))
    else
        out(string.format('LMB UP after %.3f s | %s', os.clock() - downAt, brushState(false)))
    end
end)

-- ---- 3. hooks ----------------------------------------------------------------------------------------------------
local function hook(path, pre)
    local ok, a, b = pcall(RegisterHook, path, function(...)
        if S.dragcap ~= cap or not cap.on then return end
        local okp, errp = pcall(pre, ...)
        if not okp then out('ERROR in hook ' .. path .. ': ' .. tostring(errp)) end
    end)
    if ok then
        cap.hooks[#cap.hooks + 1] = { path, a, b }
    else
        out('hook failed ' .. path .. ': ' .. tostring(a))
    end
end

hook('/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnBuildingPieceAdded', function(_, comp, index)
    local c, i = comp:get(), index:get()
    local s = 'PIECE ADDED comp=' .. (valid(c) and full(c) or 'none') .. ' index=' .. tostring(i)
    if valid(c) then
        local t = {}
        local okT = pcall(function() return c:GetInstanceTransform(i, t, true) end)
        if okT and t.Translation then s = s .. ' world ' .. safe(function() return xform(t) end) end
        local owner = c:GetOwner()
        if valid(owner) then
            s = s .. ' | owner ' .. full(owner) .. ' at ' .. safe(function() return vec(owner:K2_GetActorLocation()) end)
                .. ' rot ' .. safe(function() return rot(owner:K2_GetActorRotation()) end)
        end
    end
    out(s)
end)

hook('/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnBuildingSpawnComplete', function(_, building)
    local b = building:get()
    out('BUILDING SPAWN COMPLETE ' .. (valid(b) and full(b) or 'none'))
end)

hook('/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnPlaceableSpawned', function(_, placeable)
    local p = placeable:get()
    out('PLACEABLE SPAWNED ' .. (valid(p) and full(p) or 'none'))
end)

hook('/Script/DuneSandbox.PlayerActionSystemHandler:ClientAfterServerExecuctionDebugResponse', function(_, result, handle, dontLog)
    local s = 'ACTION RESULT handle=' .. safe(function() return handle:get() end) .. ' dontLog=' .. safe(function() return dontLog:get() end)
    if hasN then
        local raw = N.read(result:get():GetStructAddress(), 104)
        if raw then
            local texts = {}
            for o = 0, 104 - 16, 8 do
                local arr = N.array(raw, o)
                if arr.data > 0x10000 and arr.count > 1 and arr.count <= 512 and arr.max >= arr.count then
                    local w = N.read(arr.data, (arr.count - 1) * 2)
                    if w then texts[#texts + 1] = string.format('+%d "%s"', o, (w:gsub('\0', ''))) end
                end
            end
            s = s .. ' ' .. table.concat(texts, ' ') .. ' raw ' .. N.hex(raw)
        end
    end
    out(s)
end)

hook('/Script/DuneSandbox.BuildingSystemAvailableResourcesHandler:ClientUpdateAvailableBuildingResources',
    function(_, placeable, queryType, types, amounts)
        local ts, as = {}, {}
        types:get():ForEach(function(_, e) ts[#ts + 1] = e:get().Name:ToString() end)
        amounts:get():ForEach(function(_, e) as[#as + 1] = e:get() end)
        local items = {}
        for i = 1, #ts do items[#items + 1] = ts[i] .. '=' .. tostring(as[i]) end
        local p = placeable:get()
        local line = 'RESOURCES query=' .. safe(function() return queryType:get() end) .. ' placeable='
            .. (valid(p) and full(p) or 'none') .. ' | ' .. table.concat(items, ', ')
        if line ~= cap.lastResources then
            cap.lastResources = line
            out(line)
        end
    end)

-- ---- report and stop -------------------------------------------------------------------------------------------
stop = function(why)
    if not cap.on then return 'already stopped' end
    cap.on = false
    for _, h in ipairs(cap.hooks) do pcall(UnregisterHook, h[1], h[2], h[3]) end
    cap.hooks = {}
    if cap.loop then
        pcall(CancelDelayedAction, cap.loop)
        cap.loop = nil
    end
    out('STOP: ' .. tostring(why) .. string.format(' (%d clicks outside build mode ignored)', quiet))
    return 'stopped: ' .. tostring(why)
end
cap.stop = stop

function cap.report()
    local counts = {}
    for k, v in pairs(cap.count) do counts[#counts + 1] = k .. '=' .. v end
    table.sort(counts)
    return string.format('%s, %d lines, actions: %s\n%s', cap.on and 'capturing' or 'stopped', #cap.lines,
        table.concat(counts, ' '), table.concat(cap.lines, '\n'))
end

local settings = StaticFindObject('/Script/DuneSandbox.Default__BuildingSettings')
out(string.format('START %s UTC | native helper %s | hooks %d | timers: threshold %s, default fill %s | %s',
    os.date('!%Y-%m-%d %H:%M:%S'), tostring(hasN), #cap.hooks,
    valid(settings) and num(settings.m_BuildAndFillStartThresholdTimerInSeconds) or '?',
    valid(settings) and num(settings.m_DefaultBuildAndFillTimeInSeconds) or '?', brushState(false)))
return string.format('capturing: %d hooks, mouse polling on, native helper %s', #cap.hooks, tostring(hasN))
