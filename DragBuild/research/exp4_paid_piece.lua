-- DragBuild experiment 4 (DevBridge, 2026-12-02): is a SOLID piece placed by a Lua-built AddModule charged like a
-- click? Builds ONE Atreides foundation (m_bIsHologram false: costs 18 Plastone) where the player's preview rests, with
-- the game's own fields (experiment 1) and the preview's own location and yaw, and watches the base's Plastone.
--   arm:    tools/bridge.sh DragBuild/research/exp4_paid_piece.lua
--   status: tools/bridge.sh -e 'return S.exp4.report()'
--   disarm: tools/bridge.sh -e 'return S.exp4.stop("by hand")'
-- Fires once, when the preview is the Atreides foundation, snapped to a building and resting 1.5 s on a cell that is
-- empty (no building instance within 100 cm at that height) and fully inside a land claim (centre and four corners,
-- TotemUtils:GetLocationLandclaimTotemImmediate). Disarms after firing or after 5 minutes. Reports in game (Communinet)
-- and in DevBridge/bridge/exp4.txt.
-- House rules: valid() before any use of an object; objects found again by path; nothing kept across frames.
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/exp4.txt'
local ROW = 'Atreides_Outpost_Foundation'
local ORIGIN = 2 -- EPieceSelectionOrigin::Extended, as the game sent for a foundation next to an existing one
local LIMIT_S = 300
local RESULTS = { [0] = 'Empty', 'Success', 'Success_Update', 'Success_NeedsClaimConfirmation', [100] = 'Fail',
    [101] = 'Fail_Stability', [103] = 'Fail_Overlaps', [104] = 'Fail_LandClaim', [106] = 'Fail_InsideCollision',
    [110] = 'Fail_OverlapPlayer', [113] = 'Fail_NoTotem', [114] = 'Fail_NoPermissions', [116] = 'Fail_MissingMaterials',
    [130] = 'Fail_OverMaxAllowedDistance', [142] = 'Fail_HashMatch', [143] = 'Fail_NoValidPotentialGhosts',
    [150] = 'Fail_AssetNotPreloaded' } -- the rest: exp2_replay_addmodule.lua

if S.exp4 and S.exp4.on then return 'already armed' end
local exp = { on = true, lines = {}, started = os.clock(), hooks = {} }
S.exp4 = exp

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
    local comm = FindFirstOf('CommuninetComponent')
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

-- Building instances within 100 cm of a cell, at its height (+-100 cm).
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
                        for i = 0, comp:GetInstanceCount() - 1 do
                            local t = {}
                            if comp:GetInstanceTransform(i, t, true) and t.Translation then
                                local p = t.Translation
                                if dist2d(p, cell) < 100 and math.abs(p.Z - cell.Z) < 100 then
                                    found[#found + 1] = string.format('%s#%d at %s', fname(comp), i, vec(p))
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

-- Centre and four corners (+-250 cm along the piece's own axes) inside a land claim.
local function insideClaim(pc, cell, yaw)
    local tu = StaticFindObject('/Script/DuneSandbox.Default__TotemUtils')
    if not valid(tu) then return false, 'no TotemUtils' end
    local r = math.rad(yaw)
    local ax, ay, bx, by = math.cos(r), math.sin(r), -math.sin(r), math.cos(r)
    for _, k in ipairs({ { 0, 0 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
        local p = { X = cell.X + 250 * (k[1] * ax + k[2] * bx), Y = cell.Y + 250 * (k[1] * ay + k[2] * by), Z = cell.Z + 100 }
        if not valid(tu:GetLocationLandclaimTotemImmediate(pc, p)) then return false, 'corner ' .. vec(p) .. ' is outside' end
    end
    return true
end

local function hook(path, pre)
    local ok, a, b = pcall(RegisterHook, path, function(...)
        if S.exp4 ~= exp or not exp.on then return end
        local okp, errp = pcall(pre, ...)
        if not okp then out('ERROR in hook ' .. path .. ': ' .. tostring(errp)) end
    end)
    if ok then exp.hooks[#exp.hooks + 1] = { path, a, b } else out('hook failed ' .. path .. ': ' .. tostring(a)) end
end

-- The base's Plastone, from the resource answers the build menu gets (experiment 1: they come from the console).
hook('/Script/DuneSandbox.BuildingSystemAvailableResourcesHandler:ClientUpdateAvailableBuildingResources',
    function(_, _, _, types, amounts)
        local ts, as = {}, {}
        types:get():ForEach(function(_, e) ts[#ts + 1] = e:get().Name:ToString() end)
        amounts:get():ForEach(function(_, e) as[#as + 1] = e:get() end)
        for i = 1, #ts do
            if ts[i] == 'Plastone' and as[i] ~= exp.plastone then
                out(string.format('RESOURCES: Plastone %s -> %s', tostring(exp.plastone), tostring(as[i])))
                exp.plastone = as[i]
            end
        end
    end)

local function fire(pc, bc, bh, brush, at, yaw)
    exp.fired = true
    local cell = { X = at.X, Y = at.Y, Z = at.Z }
    local here = occupants(cell)
    if #here > 0 then
        out('the preview cell holds ' .. #here .. ' piece(s): ' .. table.concat(here, ' | '))
        exp.fired, exp.still, exp.rejected = false, nil, at -- wait for another spot
        return
    end
    local inside, why = insideClaim(pc, cell, yaw)
    if not inside then
        out('the preview cell is not fully inside a land claim (' .. tostring(why) .. ')')
        exp.fired, exp.still, exp.rejected = false, nil, at
        return
    end
    local handler = pcPath and StaticFindObject(pcPath .. '.BuildingSystemActionHandler')
    local building = bh.m_SnappedToBuildable
    local cls = StaticFindObject('/Script/DuneSandbox.BuildingSystemActionAddModule')
    local gh = bc.m_GhostsHandler
    if not (valid(handler) and valid(building) and valid(cls) and valid(gh)) then
        stop('missing handler, building, class or ghosts handler; nothing sent')
        return
    end
    hook('/Script/DuneSandbox.BuildingPlayerCharacterComponent:OnBuildingPieceAdded', function(_, comp, index)
        local c, i = comp:get(), index:get()
        local s = 'PIECE ADDED ' .. (valid(c) and full(c) or 'none') .. ' index ' .. tostring(i)
        if valid(c) then
            local t = {}
            if c:GetInstanceTransform(i, t, true) and t.Translation then s = s .. ' at ' .. vec(t.Translation) end
        end
        out(s)
    end)
    for _, fn in ipairs({ 'ClientListenActionResponse', 'ClientListenActionResponseUnreliable' }) do
        hook('/Script/DuneSandbox.PlayerActionSystemHandler:' .. fn, function(_, _, code)
            local c = code:get()
            exp.answer = c
            out(string.format('SERVER ANSWER result %s = %s', tostring(c), tostring(RESULTS[c] or '(see exp2 list)')))
        end)
    end
    -- Ask the menu's resource list for a fresh answer, so the "before" amount is known.
    local rh = bc.m_AvailableResourcesHandler
    if valid(rh) then pcall(function() rh:UpdateAvailableBuildingResources() end) end
    local buildingPath = full(building):match('^%S+ (.+)$')
    out('cell ' .. vec(cell) .. ' yaw ' .. num(yaw) .. ' is empty and inside the claim; asking for the resource count')
    ExecuteInGameThreadWithDelay(500, function()
        if S.exp4 ~= exp or not exp.on then return end
        local okS, errS = pcall(function()
            local pc2, bc2, bh2 = parts()
            local brush2 = bh2 and bh2.m_BuildableBrush
            local handler2 = pcPath and StaticFindObject(pcPath .. '.BuildingSystemActionHandler')
            local building2 = StaticFindObject(buildingPath)
            if not (valid(brush2) and valid(handler2) and valid(building2)) then
                stop('the preview, handler or building is gone; nothing sent')
                return
            end
            exp.send(pc2, bc2, brush2, handler2, building2, cls, cell, yaw)
        end)
        if not okS then
            out('ERROR while sending: ' .. tostring(errS))
            stop('error while sending')
        end
    end)
end

function exp.send(pc, bc, brush, handler, building, cls, cell, yaw)
    local gh = bc.m_GhostsHandler
    if not valid(gh) then
        stop('no ghosts handler; nothing sent')
        return
    end
    local act = StaticConstructObject(cls, handler)
    if not valid(act) then
        stop('could not make the action; nothing sent')
        return
    end
    act.m_Instigator = pc
    act.m_bIsRequestWithCallback = true -- so a refusal is answered
    act.m_GhostsHandler = gh
    act.m_BuildableBrush = brush
    act.m_BuildableType.Name = FName(ROW)
    act.m_bIsHologram = false
    act.m_TargetBuilding = building
    act.m_LocationZeroOrigin.X = cell.X
    act.m_LocationZeroOrigin.Y = cell.Y
    act.m_LocationZeroOrigin.Z = cell.Z
    act.m_RotationYaw = yaw
    act.m_PieceSelectionOrigin = ORIGIN
    out(string.format('sending: %s holo %s target %s at %s yaw %s origin %s | Plastone before: %s',
        act.m_BuildableType.Name:ToString(), tostring(act.m_bIsHologram), full(act.m_TargetBuilding),
        vec(act.m_LocationZeroOrigin), num(act.m_RotationYaw), tostring(act.m_PieceSelectionOrigin), tostring(exp.plastone)))
    exp.before = exp.plastone
    local ok, err = pcall(function() handler:ServerPerformAction({ m_ActionMessage = act }) end)
    out('ServerPerformAction returned ' .. tostring(ok) .. (ok and '' or (': ' .. tostring(err))))
    ExecuteInGameThreadWithDelay(1500, function()
        if S.exp4 ~= exp then return end
        local okA, after = pcall(occupants, cell)
        after = okA and after or {}
        out('1.5 s later the cell holds ' .. #after .. ' piece(s): ' .. table.concat(after, ' | '))
        local placed = #after > 0
        local spent = (exp.before and exp.plastone) and (exp.before - exp.plastone) or nil
        out('Plastone spent: ' .. tostring(spent))
        tell(placed and string.format('DragBuild test: a foundation was built where your preview was (Plastone spent: %s).',
            tostring(spent)) or 'DragBuild test: the game did not build it (see the log).')
        stop(placed and ('BUILT, Plastone spent ' .. tostring(spent)) or ('NOT BUILT, answer ' .. tostring(exp.answer)))
    end)
end

local function waiting(reason)
    if reason ~= exp.reason then
        exp.reason = reason
        out('waiting: ' .. reason)
    end
end

exp.loop = LoopInGameThreadWithDelay(100, function()
    if S.exp4 ~= exp or not exp.on or exp.fired then return end
    if os.clock() - exp.started > LIMIT_S then
        tell('DragBuild test: disarmed after 5 minutes, nothing was built.')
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
    if exp.rejected and dist2d(at, exp.rejected) < 5 and math.abs(at.Z - exp.rejected.Z) < 5 then
        exp.still = nil
        return waiting('this spot was refused above; move the preview to an empty cell inside the claim')
    end
    if exp.still and dist2d(at, exp.still.at) < 5 and math.abs(at.Z - exp.still.at.Z) < 5 then
        if os.clock() - exp.still.since >= 1.5 then
            local yaw = b:K2_GetActorRotation().Yaw
            local okF, errF = pcall(fire, pc, bc, bh, b, at, yaw)
            if not okF then
                out('ERROR while firing: ' .. tostring(errF))
                stop('error while firing')
            end
        end
    else
        exp.still = { at = at, since = os.clock() }
        waiting('the preview is at ' .. vec(at) .. '; building there after 1.5 s still')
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

out(string.format('ARMED %s UTC: one solid %s where the preview rests', os.date('!%H:%M:%S'), ROW))
tell('DragBuild test 4 armed: it builds ONE real foundation where your green preview rests (18 Plastone).')
return 'armed'
