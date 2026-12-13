-- Door write tests (research, DevBridge): press a door's Open/Close interaction the way a hand does (the recipe of Portals'
-- Scripts/seat.lua with the door's InteractableBaseComponent as the target), set its "close automatically" setting with the
-- game's own PlaceableAction, and record what the door does (SetIsChangingState) to a log. Every step is checked first.
local N = dofile('Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/Portals/Scripts/native.lua')
local M = {}
local S = nil -- the bridge's shared table, bound by the chunk: M.bind(S)
function M.bind(t) S = t end
local SCRIPT = '/Script/DuneSandbox.'
local TARGET_OFFSET, IFACE_OFFSET, WINDOW = 0x128, 880, 0x40000000
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/door_tests.txt'

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function ok(o) return type(o) == 'userdata' and call(function() return o:IsValid() end) == true end
local function nm(o) return ok(o) and (call(function() return o:GetFName():ToString() end) or '?') or '?' end

local function log(text)
    S.dw = S.dw or { lines = {} }
    local line = string.format('%s %8.2f %s', os.date('!%H:%M:%S'), os.clock(), text)
    S.dw.lines[#S.dw.lines + 1] = line
    local f = io.open(FILE, 'a')
    if f then f:write(line .. '\n') f:close() end
    return line
end
M.log = log

function M.door(name)
    for _, d in ipairs(FindAllOf('PlaceableDoorBase') or {}) do
        if ok(d) and nm(d) == name then return d end
    end
    return nil
end

function M.character()
    for _, i in ipairs(FindAllOf('OpenDoorInteraction') or {}) do
        if ok(i) then
            local o = call(function() return i:GetOuter() end)
            if ok(o) then return o end
        end
    end
    local c = FindFirstOf('DunePlayerCharacter')
    if ok(c) then return c end
    return nil
end

local function targetOffsetOk(cls)
    local found
    local super = call(function() return cls:GetSuperStruct() end)
    if ok(super) then
        pcall(function() super:ForEachProperty(function(p) if p:GetFName():ToString() == 'm_Target' then found = p:GetOffset_Internal() end end) end)
    end
    return found == TARGET_OFFSET
end

-- Presses the door's Open or Close interaction. Returns true, or false and a sentence.
function M.press(door, kind)
    if not N.available() then return false, 'the native helper of WiseCore is missing' end
    local character = M.character()
    if not (ok(character) and ok(door)) then return false, 'the character or the door is not there' end
    local comp = call(function() return door.m_InteractionsComponent end)
    if not ok(comp) then return false, 'the door has no interaction component' end
    if nm(call(function() return comp:GetClass() end)) ~= 'InteractableBaseComponent' then return false, 'its component is not the one measured' end
    local at = comp:GetAddress()
    local own, face = N.read(at, 8), N.read(at + IFACE_OFFSET, 8)
    if not (own and face) then return false, 'the component cannot be read' end
    local a, b = N.u64(own, 0), N.u64(face, 0)
    if a < 0x10000 or b < 0x10000 or math.abs(a - b) > WINDOW then return false, 'the component has another layout than measured' end
    local cls = call(function() return StaticFindObject(SCRIPT .. kind .. 'DoorInteraction') end)
    if not ok(cls) then return false, 'no ' .. kind .. 'DoorInteraction class' end
    if not targetOffsetOk(cls) then return false, 'the interaction has another layout than measured' end
    local inst = call(function() return StaticConstructObject(cls, character) end)
    if not ok(inst) then return false, 'the interaction could not be built' end
    if not pcall(function() inst.m_Instigator = character end) then return false, 'the instigator could not be set' end
    if not N.write(inst:GetAddress() + TARGET_OFFSET, N.pack(at, 8) .. N.pack(at + IFACE_OFFSET, 8)) then return false, 'the target could not be written' end
    local who = call(function() return inst:GetInstigator() end)
    local target = call(function() return inst:GetTargetActor() end)
    if not (ok(who) and who:GetAddress() == character:GetAddress()) then return false, 'the instigator did not stick' end
    if not (ok(target) and target:GetAddress() == door:GetAddress()) then return false, 'the interaction does not resolve to the door' end
    log('PRESS ' .. kind .. ' on ' .. nm(door))
    if not pcall(function() inst:OnStartInteraction() end) then return false, 'the game refused to start the interaction' end
    local done = call(function() return inst:OnCompleteInteraction() end)
    log('PRESS ' .. kind .. ' on ' .. nm(door) .. ': OnCompleteInteraction returned ' .. tostring(done))
    return done == true or done == nil, 'OnCompleteInteraction returned ' .. tostring(done)
end

-- The game's own "close automatically" setting of a door.
function M.autoClose(door, value)
    local handler = FindFirstOf('PlayerActionSystemHandler')
    local pc = FindFirstOf('PlayerController')
    if not (ok(handler) and ok(pc) and ok(door)) then return false, 'the handler, the controller or the door is not there' end
    local cls = call(function() return StaticFindObject(SCRIPT .. 'PlaceableActionUpdateShouldDoorClose') end)
    if not ok(cls) then return false, 'no such action class' end
    local act = call(function() return StaticConstructObject(cls, handler) end)
    if not ok(act) then return false, 'the action could not be built' end
    if not pcall(function()
        act.m_Instigator = pc
        act.m_Placeable = door
        act.m_bShouldDoorCloseAutomatically = value
    end) then return false, 'the action fields could not be set' end
    log('SETTING close automatically = ' .. tostring(value) .. ' on ' .. nm(door))
    local sent = pcall(function() handler:ServerPerformAction({ m_ActionMessage = act }) end)
    return sent, sent and 'sent' or 'ServerPerformAction failed'
end

-- Records the door animation flag of every door (SetIsChangingState) and the interactions that complete; once.
function M.watch()
    S.dw = S.dw or { lines = {} }
    if S.dw.hooks then return 'already watching' end
    S.dw.hooks = {}
    local function hook(path, fn)
        local pre, post
        local okh, e = pcall(function() pre, post = RegisterHook(path, fn, function() end) end)
        if okh then S.dw.hooks[path] = { pre, post } else log('hook failed ' .. path .. ': ' .. tostring(e)) end
    end
    hook(SCRIPT .. 'PlaceableAnimatedDoorBase:SetIsChangingState', function(self, flag)
        local o = call(function() return self:get() end)
        log('FLAG ' .. nm(o) .. ' changing=' .. tostring(call(function() return flag:get() end)))
    end)
    hook(SCRIPT .. 'Interaction:OnCompleteInteraction', function(self)
        local o = call(function() return self:get() end)
        if ok(o) and nm(o):find('DoorInteraction', 1, true) then
            local t = call(function() return o:GetTargetActor() end)
            log('COMPLETE ' .. nm(o) .. ' -> ' .. nm(t))
        end
    end)
    return 'watching'
end
function M.unwatch()
    if not (S.dw and S.dw.hooks) then return 'not watching' end
    for path, ids in pairs(S.dw.hooks) do pcall(UnregisterHook, path, ids[1], ids[2]) end
    S.dw.hooks = nil
    return 'hooks removed'
end
-- Runs f() with the player's character 2 m from `actor` (Storage Sorter's G.withPlayerNear), then puts it back in the same call.
-- On foot only. Returns true and f's results, or false and why.
function M.near(actor, f)
    local pc = FindFirstOf('PlayerController')
    if not ok(pc) then return false, 'no controller' end
    local char = call(function() return pc.Character end)
    local pawn = call(function() return pc:K2_GetPawn() end)
    if not (ok(char) and ok(pawn) and char:GetAddress() == pawn:GetAddress()) then return false, 'in a vehicle' end
    local home = call(function() return char:K2_GetActorLocation() end)
    local rot = call(function() return char:K2_GetActorRotation() end)
    local at = call(function() return actor:K2_GetActorLocation() end)
    if not (home and rot and at) then return false, 'no position' end
    local dx, dy = home.X - at.X, home.Y - at.Y
    local len = math.max(1, math.sqrt(dx * dx + dy * dy))
    local spot = { X = at.X + dx / len * 200, Y = at.Y + dy / len * 200, Z = at.Z + 100 }
    if not call(function() return char:K2_SetActorLocation(spot, false, {}, true) end) then return false, 'could not move' end
    local okf, a, b = pcall(f)
    call(function() char:K2_SetActorLocation({ X = home.X, Y = home.Y, Z = home.Z }, false, {}, true) end)
    call(function() char:K2_SetActorRotation({ Pitch = rot.Pitch, Yaw = rot.Yaw, Roll = rot.Roll }, true) end)
    if not okf then return false, tostring(a) end
    return true, a, b
end
function M.pressNear(door, kind)
    local okn, a, b = M.near(door, function() return M.press(door, kind) end)
    if not okn then return false, a end
    return a, b
end
-- The door's real pose, read from its skeletal mesh bones (all up to 24, world positions).
local function skel(door)
    for _, c in ipairs(FindAllOf('SkeletalMeshComponent') or {}) do
        if ok(c) then
            local o = call(function() return c:GetOuter() end)
            if ok(o) and o:GetAddress() == door:GetAddress() then return c end
        end
    end
end
function M.snap(door)
    local c = skel(door)
    if not c then return nil end
    local n = math.min(call(function() return c:GetNumBones() end) or 0, 24)
    local t = {}
    for b = 0, n - 1 do
        local bn = call(function() return c:GetBoneName(b) end)
        local loc = bn and call(function() return c:GetSocketLocation(bn) end)
        t[#t + 1] = loc and { loc.X, loc.Y, loc.Z } or { 0, 0, 0 }
    end
    return t
end
local function spread(a, b)
    local m = 0
    for i = 1, math.min(#a, #b) do
        local d = math.sqrt((a[i][1] - b[i][1]) ^ 2 + (a[i][2] - b[i][2]) ^ 2 + (a[i][3] - b[i][3]) ^ 2)
        if d > m then m = d end
    end
    return m
end
-- Remembers the pose the door is in now as "closed" (call it only when the door is known closed).
function M.baseline(door)
    S.dw = S.dw or { lines = {} }
    S.dw.closed = S.dw.closed or {}
    S.dw.closed[nm(door)] = M.snap(door)
    return S.dw.closed[nm(door)] ~= nil
end
-- The largest bone distance from the closed pose, in cm (0 closed, ~300+ open).
function M.away(door)
    local base = S.dw and S.dw.closed and S.dw.closed[nm(door)]
    local now = M.snap(door)
    if not (base and now) then return nil end
    return spread(base, now)
end
-- Logs the door's distance from the closed pose every `ms` for `seconds`.
function M.sample(door, ms, seconds, tag)
    local name, t0, handle = nm(door), os.clock(), nil
    handle = LoopInGameThreadWithDelay(ms, function()
        local d = M.door(name)
        local away = ok(d) and M.away(d)
        log(string.format('POSE %s %s +%.2fs away=%s', tag or '', name, os.clock() - t0, away and string.format('%.0f', away) or '?'))
        if os.clock() - t0 >= seconds then pcall(CancelDelayedAction, handle) return true end
        return false
    end)
    return handle
end
-- Schedules presses on a door: steps = { { ms, 'Open'|'Close' }, ... } counted from now, in game time.
function M.script(door, steps)
    local name = nm(door)
    for _, st in ipairs(steps) do
        ExecuteInGameThreadWithDelay(st[1], function()
            local d = M.door(name)
            if ok(d) then
                local done, why = M.press(d, st[2])
                log(string.format('STEP %s at %dms -> %s %s', st[2], st[1], tostring(done), done and '' or tostring(why)))
            end
        end)
    end
end
-- Like M.near but puts the character `dist` cm from the door (horizontally, on the side it stands on) for the call.
function M.far(door, dist, f)
    local pc = FindFirstOf('PlayerController')
    if not ok(pc) then return false, 'no controller' end
    local char = call(function() return pc.Character end)
    local pawn = call(function() return pc:K2_GetPawn() end)
    if not (ok(char) and ok(pawn) and char:GetAddress() == pawn:GetAddress()) then return false, 'in a vehicle' end
    local home = call(function() return char:K2_GetActorLocation() end)
    local rot = call(function() return char:K2_GetActorRotation() end)
    local at = call(function() return door:K2_GetActorLocation() end)
    if not (home and rot and at) then return false, 'no position' end
    local dx, dy = home.X - at.X, home.Y - at.Y
    local len = math.max(1, math.sqrt(dx * dx + dy * dy))
    local spot = { X = at.X + dx / len * dist, Y = at.Y + dy / len * dist, Z = home.Z }
    if not call(function() return char:K2_SetActorLocation(spot, false, {}, true) end) then return false, 'could not move' end
    local okf, a, b = pcall(f)
    call(function() char:K2_SetActorLocation({ X = home.X, Y = home.Y, Z = home.Z }, false, {}, true) end)
    call(function() char:K2_SetActorRotation({ Pitch = rot.Pitch, Yaw = rot.Yaw, Roll = rot.Roll }, true) end)
    if not okf then return false, tostring(a) end
    return true, a, b
end
return M
