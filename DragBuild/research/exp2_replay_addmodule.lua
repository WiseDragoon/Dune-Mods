-- DragBuild experiment 2 (DevBridge, 2026-12-02): does a Lua-built AddModule place a piece where the ACTION says, with
-- the player's brush aimed somewhere else?
-- Sends ONE BuildingSystemActionAddModule, as a HOLOGRAM (a free placeholder the user can fill or remove with the build
-- tool): an Atreides foundation on one of the two empty cells next to the foundation built in experiment 1 (+A, 512 cm
-- along the grid's yaw, behind the first wall; +B, along yaw + 90 degrees, behind the filled wall), whichever the
-- brush is NOT on. Fields copied from the game's own action (capture_2026-12-02_summary.txt), only the location changed.
-- First run (20:04): the user aimed at +B, the only target then, so it waited 5 minutes; the two walls look the same.
--   arm:    tools/bridge.sh DragBuild/research/exp2_replay_addmodule.lua
--   status: tools/bridge.sh -e 'return S.exp2.report()'
--   disarm: tools/bridge.sh -e 'return S.exp2.stop("by hand")'
-- It fires once, when the player's brush is the Atreides foundation, snapped to a building (green), has moved since
-- arming (so it never fires while the user is away), and is still for 1.5 s, at least 2 m from the target. It refuses
-- to send if the target cell already holds a piece. It logs why it is waiting (each change once), disarms after
-- firing or after 5 minutes, and reports in game (a Communinet message) and in DevBridge/bridge/exp2.txt.
-- House rules: valid() before any use of an object; objects found again by path; nothing kept across frames.
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/exp2.txt'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
local hasN = N.available()
-- Runs 1-3 (20:11-20:18) all targeted +A, behind the first wall: refused with 104 Fail_LandClaim. The game's own
-- TotemUtils:GetLocationLandclaimTotemImmediate says +A lies outside the base's claim (the claim ends 376 cm from the
-- new foundation's centre that way), while the brush stood inside it: the server judges the action's target cell.
-- So only +B, fully inside the claim, is a target now.
local TARGETS = {
    { name = 'behind the wall you filled', X = 247693.46, Y = -176560.95, Z = 8611.80 }, -- +B
}
local YAW = 170.0
local ROW = 'Atreides_Outpost_Foundation'
local BUILDING = '/Game/Dune/Maps/Arrakis/SOC_1/Survival_1.Survival_1:PersistentLevel.BP_DuneBuildingBase_C_2147372809'
local ORIGIN = 2 -- EPieceSelectionOrigin::Extended, as the game sent for the foundation next to an existing one
local HOLOGRAM = true
local LIMIT_S = 300

-- EBuildingSystemActionResult (live, 2026-12-02): 1-3 succeed, 100 and up fail.
local RESULTS = { [0] = 'Empty', 'Success', 'Success_Update', 'Success_NeedsClaimConfirmation' }
for i, n in ipairs({ 'Fail', 'Fail_Stability', 'Fail_Stability_NoData', 'Fail_Overlaps', 'Fail_LandClaim',
    'Fail_LoadingBuildingData', 'Fail_InsideCollision', 'Fail_DisallowedBuildLimit', 'Fail_NoSocketData',
    'Fail_IncorrectSocketType', 'Fail_OverlapPlayer', 'Fail_OverlapQuicksand', 'Fail_OverlapTotem', 'Fail_NoTotem',
    'Fail_NoPermissions', 'Fail_NotConnectedToNonHologram', 'Fail_MissingMaterials', 'Fail_DifferentTotem',
    'Fail_ItemDamaged', 'Fail_NearServerBorder', 'Fail_NoAccessToBuildable', 'Fail_Datatable', 'Fail_NotTheOwner',
    'Fail_CantMoveOrPickup', 'Fail_Landscape', 'Fail_FullyInsideTerrain', 'Fail_ReachedBuildableStructureLimitInServer',
    'Fail_ReachedBuildableStructureLimitInMap', 'Fail_ReachedBuildableStructureComposedLimitInServer',
    'Fail_ReachedBuildableStructureComposedLimitInMap', 'Fail_OverMaxAllowedDistance', 'Fail_IncorrectSurfaceOrientation',
    'Fail_IncompatibleBuildableToReplace', 'Fail_BuildingBlueprintTotemNotConnected',
    'Fail_BuildingBlueprintInvalidPlaceableStability', 'Fail_BuildingBlueprintInvalidBuildingPieceConnection',
    'Fail_InvalidMap', 'Fail_NoSwatchToCustomize', 'Fail_CantCustomizeBuildings', 'Fail_CantFindPieceToCustomize',
    'Fail_PlayerReserveInventoryNotEmpty', 'Fail_InvalidDataOrObject', 'Fail_HashMatch', 'Fail_NoValidPotentialGhosts',
    'Fail_NoBuildableFound', 'Fail_FullHealth', 'Fail_NotAffectedByBuildingTool', 'Fail_NotHologram',
    'Fail_MoveNotPlaceable', 'Fail_CantBeHologram', 'Fail_AssetNotPreloaded', 'Fail_CantLoadOwnedActors',
    'Fail_NotElegibleToPickUp', 'Fail_NotElegibleToRemove', 'Fail_DoesntOwnSwatch',
    'Fail_IncompatibleSwatchWithPlaceable', 'Fail_ReachedGlobalPlaceableLimit', 'Fail_ReachedGlobalBuildingPieceLimit' }) do
    RESULTS[99 + i] = n
end

if S.exp2 and S.exp2.on then return 'already armed' end
local exp = { on = true, lines = {}, started = os.clock(), hooks = {} }
S.exp2 = exp

local function out(line)
    line = string.format('%7.3f %s', os.clock() - exp.started, line)
    exp.lines[#exp.lines + 1] = line
    local f = io.open(FILE, 'a')
    if f then
        f:write(line, '\n')
        f:close()
    end
end
local function num(x) return type(x) == 'number' and string.format('%.2f', x) or tostring(x) end
local function vec(v) return '(' .. num(v.X) .. ', ' .. num(v.Y) .. ', ' .. num(v.Z) .. ')' end
local function dist2d(a, b) return math.sqrt((a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2) end

local function tell(text)
    local comm = FindFirstOf('CommuninetComponent') -- on the player's state (StorageSorter's G.showMessage)
    if not valid(comm) then return end
    pcall(function()
        comm:ClientCommuninetMessage({ Name = FName('DACNotification') }, { Name = FName('WeatherChannel') }, {},
            os.time(), {}, { text })
    end)
end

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

local function parts()
    local pc = playerController()
    local pawn = pc and pc.Pawn
    if not valid(pawn) then return nil end
    local bc = pawn.m_DuneBuildSystemComponent
    if not valid(bc) then return nil end
    local bh = bc.m_BrushHandler
    if not valid(bh) then return nil end
    return pc, bc, bh
end

-- Pieces of any nearby building whose instance stands within 100 cm of a cell, at foundation level (+-100 cm).
local function occupants(cell)
    local found = {}
    local icls = StaticFindObject('/Script/DuneSandbox.DuneInstancedBuildingComponent')
    for _, b in ipairs(FindAllOf('BuildingBase') or {}) do
        if valid(b) then
            local l = b:K2_GetActorLocation()
            if math.abs(l.X - cell.X) < 15000 and math.abs(l.Y - cell.Y) < 15000 then
                for _, e in ipairs(b:K2_GetComponentsByClass(icls) or {}) do
                    local comp = e
                    if type(e) == 'userdata' and not valid(e) then comp = e:get() end
                    if valid(comp) then
                        local mesh = comp.StaticMesh
                        local mname = valid(mesh) and fname(mesh) or '?'
                        for i = 0, comp:GetInstanceCount() - 1 do
                            local t = {}
                            if comp:GetInstanceTransform(i, t, true) and t.Translation then
                                local p = t.Translation
                                if dist2d(p, cell) < 100 and math.abs(p.Z - cell.Z) < 100 then
                                    found[#found + 1] = string.format('%s %s#%d at %s', fname(comp), mname, i, vec(p))
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return found
end

local function hook(path, pre)
    local ok, a, b = pcall(RegisterHook, path, function(...)
        if S.exp2 ~= exp or not exp.on then return end
        local okp, errp = pcall(pre, ...)
        if not okp then out('ERROR in hook ' .. path .. ': ' .. tostring(errp)) end
    end)
    if ok then exp.hooks[#exp.hooks + 1] = { path, a, b } else out('hook failed ' .. path .. ': ' .. tostring(a)) end
end

local function fire(pc, bc, bh, brush, at)
    exp.fired = true
    -- The empty cell farthest from the brush (at least 2 m away).
    local order = { table.unpack(TARGETS) }
    table.sort(order, function(p, q) return dist2d(p, at) > dist2d(q, at) end)
    local TARGET
    for _, cell in ipairs(order) do
        local here = occupants(cell)
        out(string.format('cell %s %s: %.0f cm from the brush, %d piece(s) at foundation level %s', cell.name,
            vec(cell), dist2d(cell, at), #here, table.concat(here, ' | ')))
        if not TARGET and #here == 0 and dist2d(cell, at) >= 200 then TARGET = cell end
    end
    if not TARGET then
        tell('DragBuild test: no empty cell away from your aim, nothing was sent.')
        stop('no empty target away from the brush; nothing sent')
        return
    end
    out('target: ' .. TARGET.name)
    local handler = pcPath and StaticFindObject(pcPath .. '.BuildingSystemActionHandler')
    local building = StaticFindObject(BUILDING)
    local cls = StaticFindObject('/Script/DuneSandbox.BuildingSystemActionAddModule')
    local gh = bc.m_GhostsHandler
    if not (valid(handler) and valid(building) and valid(cls) and valid(gh)) then
        stop('missing handler, building, class or ghosts handler; nothing sent')
        return
    end
    -- Watch the outcome: the piece-added callback and the server's debug answer (if any).
    hook('/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnBuildingPieceAdded', function(_, comp, index)
        local c, i = comp:get(), index:get()
        local s = 'PIECE ADDED ' .. (valid(c) and full(c) or 'none') .. ' index ' .. tostring(i)
        if valid(c) then
            local t = {}
            if c:GetInstanceTransform(i, t, true) and t.Translation then s = s .. ' at ' .. vec(t.Translation) end
        end
        out(s)
    end)
    -- The server answers a refused action only when the action asks for a callback (m_bIsRequestWithCallback, read at
    -- +0xc5 by PerformServerAction 0x499f460 before calling 0x49abc30). ActionResult is 104 bytes with one reflected
    -- field: keep its bytes and decode every string-shaped field (StorageSorter/research/watch_results.lua).
    hook('/Script/DuneSandbox.PlayerActionSystemHandler:ClientAfterServerExecuctionDebugResponse', function(_, result, handle, dontLog)
        local s = 'SERVER ANSWER handle ' .. tostring(handle:get()) .. ' dontLog ' .. tostring(dontLog:get())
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
                s = s .. ' | ' .. table.concat(texts, ' ') .. ' | raw ' .. N.hex(raw)
            end
        end
        out(s)
    end)
    -- A refused action is answered here (PerformServerAction → 0x497d980 → 0x49abc30, which calls this function by
    -- name through ProcessEvent with { message object, result code }), not through the debug answer above.
    for _, fn in ipairs({ 'ClientListenActionResponse', 'ClientListenActionResponseUnreliable' }) do
        hook('/Script/DuneSandbox.PlayerActionSystemHandler:' .. fn, function(_, payload, code)
            local c = code:get()
            local m = payload:get().m_ActionMessage
            local s = string.format('SERVER ANSWER (%s) result %s = %s, message %s', fn, tostring(c),
                tostring(RESULTS[c] or '?'), valid(m) and full(m) or 'none')
            if hasN and valid(m) then
                local raw = N.read(m:GetAddress(), 0x40)
                s = s .. ' raw ' .. (raw and N.hex(raw) or '?')
            end
            out(s)
        end)
    end
    local act = StaticConstructObject(cls, handler)
    if not valid(act) then
        stop('could not make the action; nothing sent')
        return
    end
    act.m_Instigator = pc
    act.m_bIsRequestWithCallback = true -- as the game's own action; without it a refusal is silent
    act.m_GhostsHandler = gh
    act.m_BuildableBrush = brush
    act.m_BuildableType.Name = FName(ROW)
    act.m_bIsHologram = HOLOGRAM
    act.m_TargetBuilding = building
    act.m_LocationZeroOrigin.X = TARGET.X
    act.m_LocationZeroOrigin.Y = TARGET.Y
    act.m_LocationZeroOrigin.Z = TARGET.Z
    act.m_RotationYaw = YAW
    act.m_PieceSelectionOrigin = ORIGIN
    out(string.format('readback: type %s holo %s target %s at %s yaw %s origin %s brush %s',
        act.m_BuildableType.Name:ToString(), tostring(act.m_bIsHologram), full(act.m_TargetBuilding),
        vec(act.m_LocationZeroOrigin), num(act.m_RotationYaw), tostring(act.m_PieceSelectionOrigin), full(act.m_BuildableBrush)))
    out('brush at ' .. vec(at) .. string.format(', %.0f cm from the target; sending', dist2d(at, TARGET)))
    local ok, err = pcall(function() handler:ServerPerformAction({ m_ActionMessage = act }) end)
    out('ServerPerformAction returned ' .. tostring(ok) .. (ok and '' or (': ' .. tostring(err))))
    ExecuteInGameThreadWithDelay(500, function()
        if S.exp2 ~= exp then return end
        local placed = false
        for _, cell in ipairs(TARGETS) do
            local okA, after = pcall(occupants, cell)
            after = okA and after or {}
            out('0.5 s later the cell ' .. cell.name .. ' holds ' .. #after .. ' piece(s): ' .. table.concat(after, ' | '))
            if cell == TARGET and #after > 0 then placed = true end
        end
        tell(placed and ('DragBuild test: a placeholder foundation was placed ' .. TARGET.name .. '.')
            or 'DragBuild test: the game did not place the piece (see the log).')
        stop(placed and 'PLACED' or 'NOT PLACED')
    end)
end

local function waiting(reason)
    if reason ~= exp.reason then
        exp.reason = reason
        out('waiting: ' .. reason)
    end
end

exp.loop = LoopInGameThreadWithDelay(100, function()
    if S.exp2 ~= exp or not exp.on or exp.fired then return end
    if os.clock() - exp.started > LIMIT_S then
        tell('DragBuild test: disarmed after 5 minutes, nothing was sent.')
        stop('5 minutes passed; nothing sent')
        return
    end
    local pc, bc, bh = parts()
    local b = bh and bh.m_BuildableBrush
    if not valid(b) then
        exp.still = nil
        return waiting('no build preview out')
    end
    local okT, row = pcall(function() return b.m_BuildableType.Name:ToString() end)
    if not okT or row ~= ROW then
        exp.still = nil
        return waiting('the preview is ' .. tostring(row) .. ', not ' .. ROW)
    end
    if not valid(bh.m_SnappedToBuildable) then
        exp.still = nil
        return waiting('the preview is not snapped to a building')
    end
    local l = b:K2_GetActorLocation()
    local at = { X = l.X, Y = l.Y, Z = l.Z }
    if not exp.moved then -- never fire on an aim left over from before arming
        if not exp.armAt then
            exp.armAt = at
        elseif dist2d(at, exp.armAt) > 5 or math.abs(at.Z - exp.armAt.Z) > 5 then
            exp.moved = true
        end
        if not exp.moved then
            exp.still = nil
            return waiting('the aim has not moved since arming')
        end
    end
    local away = false
    for _, cell in ipairs(TARGETS) do
        if dist2d(at, cell) >= 200 then away = true end
    end
    if not away then -- run 4 (20:21): the preview settled on the only target, and the test stopped instead of waiting
        exp.still = nil
        return waiting('the preview is on the target cell; aim somewhere else')
    end
    if exp.still and dist2d(at, exp.still.at) < 5 and math.abs(at.Z - exp.still.at.Z) < 5 then
        if os.clock() - exp.still.since >= 1.5 then
            local okF, errF = pcall(fire, pc, bc, bh, b, at)
            if not okF then
                out('ERROR while firing: ' .. tostring(errF))
                stop('error while firing')
            end
        end
    else
        exp.still = { at = at, since = os.clock() }
        waiting('the preview moved to ' .. vec(at) .. '; firing after 1.5 s still')
    end
end)

stop = function(why)
    if not exp.on then return 'already stopped' end
    exp.on = false
    for _, h in ipairs(exp.hooks) do pcall(UnregisterHook, h[1], h[2], h[3]) end
    exp.hooks = {}
    if exp.loop then
        pcall(CancelDelayedAction, exp.loop)
        exp.loop = nil
    end
    out('STOP: ' .. tostring(why))
    return 'stopped: ' .. tostring(why)
end
exp.stop = stop
function exp.report() return (exp.on and 'armed' or 'stopped') .. '\n' .. table.concat(exp.lines, '\n') end

local listed = {}
for _, cell in ipairs(TARGETS) do listed[#listed + 1] = cell.name .. ' ' .. vec(cell) end
out(string.format('ARMED %s UTC: target(s) %s, %s, hologram %s', os.date('!%H:%M:%S'), table.concat(listed, ' or '),
    ROW, tostring(HOLOGRAM)))
tell('DragBuild test armed: aim the Atreides Foundation at a green spot that is NOT right behind the wall you filled, and hold still 2 s.')
return 'armed'
