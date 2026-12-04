-- DragBuild experiment 5 (DevBridge, 2026-12-02): does the engine's flying mode work on the Dune character?
-- Changes only the player's movement while the user asks for it; nothing in the world.
--   arm:    tools/bridge.sh DragBuild/research/exp5_fly.lua
--   status: tools/bridge.sh -e 'return S.exp5.report()'
--   stop:   tools/bridge.sh -e 'return S.exp5.stop("by hand")'   (lands the player if flying: only after they descend)
-- Keys, polled every frame with PlayerController:IsInputKeyDown (works in game, experiment 1):
--   F7 toggles flying; hold SpaceBar to rise, hold LeftControl to sink; the game's own keys move horizontally.
-- Flying = UCharacterMovementComponent.bCheatFlying true + SetMovementMode(5 MOVE_Flying), the engine's own cheat
-- (CheatManager:Fly does the same). BrakingDecelerationFlying (live: 0, so the player would drift) is raised while
-- flying and put back after. If the game takes the mode away, that is logged and flying is set again.
-- Turning it off sets MOVE_Falling: the player drops like after a jump, so descend first. While the player flies, the
-- test never ends by itself; otherwise it disarms after 20 minutes.
-- House rules: valid() before any use of an object; the controller found again by path every frame.
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/exp5.txt'
local LIMIT_S = 20 * 60
local FLY_BRAKING = 2048 -- cm/s^2 while flying: stops within a third of a second at the default 600 cm/s
local MODES = { [0] = 'None', 'Walking', 'NavWalking', 'Falling', 'Swimming', 'Flying', 'Custom' }

if S.exp5 and S.exp5.on then return 'already armed' end
local exp = { on = true, lines = {}, started = os.clock(), flying = false, resets = 0, keys = {} }
S.exp5 = exp

local function out(line)
    line = string.format('%8.3f %s', os.clock() - exp.started, line)
    exp.lines[#exp.lines + 1] = line
    local f = io.open(FILE, 'a')
    if f then
        f:write(line, '\n')
        f:close()
    end
end
local function tell(text)
    local comm = FindFirstOf('CommuninetComponent')
    if not valid(comm) then return end
    pcall(function()
        comm:ClientCommuninetMessage({ Name = FName('DACNotification') }, { Name = FName('WeatherChannel') }, {},
            os.time(), {}, { text })
    end)
end

local pcPath
local function playerController()
    if pcPath then
        local pc = StaticFindObject(pcPath)
        if valid(pc) then return pc end
        pcPath = nil
        return nil
    end
    local pc = FindFirstOf('DunePlayerController')
    if valid(pc) then
        pcPath = full(pc):match('^%S+ (.+)$')
        return pc
    end
    return nil
end

local KEYS = { toggle = 'F7', up = 'SpaceBar', down = 'LeftControl' }
local keyStructs = {}
for k, name in pairs(KEYS) do keyStructs[k] = { KeyName = FName(name) } end
local function down(pc, k)
    local ok, v = pcall(function() return pc:IsInputKeyDown(keyStructs[k]) end)
    return ok and v == true
end

local function setFlying(pawn, on)
    local cm = pawn.CharacterMovement
    if not valid(cm) then return false end
    if on then
        exp.braking = cm.BrakingDecelerationFlying
        cm.bCheatFlying = true
        cm.BrakingDecelerationFlying = FLY_BRAKING
        cm:SetMovementMode(5, 0)
    else
        cm.bCheatFlying = false
        if exp.braking then cm.BrakingDecelerationFlying = exp.braking end
        cm:SetMovementMode(3, 0)
    end
    exp.flying = on
    local l = pawn:K2_GetActorLocation()
    out(string.format('FLY %s at (%.0f, %.0f, %.0f): mode now %s, cheatFlying %s, MaxFlySpeed %s', on and 'ON' or 'OFF',
        l.X, l.Y, l.Z, tostring(MODES[cm.MovementMode] or cm.MovementMode), tostring(cm.bCheatFlying), tostring(cm.MaxFlySpeed)))
    return true
end

local stop -- forward
exp.loop = LoopInGameThreadWithDelay(1, function()
    if S.exp5 ~= exp or not exp.on then return end
    local pc = playerController()
    local pawn = pc and pc.Pawn
    if not valid(pawn) then return end
    if not exp.flying and os.clock() - exp.started > LIMIT_S then
        stop('20 minutes passed')
        return
    end
    -- F7: toggle on its press
    local t = down(pc, 'toggle')
    if t and not exp.keys.toggle then
        local ok, err = pcall(setFlying, pawn, not exp.flying)
        if not ok then out('ERROR toggling: ' .. tostring(err)) end
        tell(exp.flying and 'DragBuild fly: ON. Hold Space to rise, Left Ctrl to sink, F7 to stop (descend first!).'
            or 'DragBuild fly: OFF.')
    end
    exp.keys.toggle = t
    if not exp.flying then return end
    local cm = pawn.CharacterMovement
    if not valid(cm) then return end
    local mode = cm.MovementMode
    if mode ~= 5 then
        exp.resets = exp.resets + 1
        if exp.resets <= 5 or exp.resets % 100 == 0 then
            out(string.format('the game changed the mode to %s (%d times so far); flying again', tostring(MODES[mode] or mode), exp.resets))
        end
        cm.bCheatFlying = true
        cm:SetMovementMode(5, 0)
    end
    local u, d = down(pc, 'up'), down(pc, 'down')
    if u then pawn:AddMovementInput({ X = 0, Y = 0, Z = 1 }, 1.0, false) end
    if d then pawn:AddMovementInput({ X = 0, Y = 0, Z = -1 }, 1.0, false) end
    if u ~= exp.keys.up or d ~= exp.keys.down then
        local l = pawn:K2_GetActorLocation()
        local v = cm.Velocity
        out(string.format('keys: up %s down %s at Z %.0f, velocity (%.0f, %.0f, %.0f)', tostring(u), tostring(d), l.Z, v.X, v.Y, v.Z))
    end
    exp.keys.up, exp.keys.down = u, d
    local z = pawn:K2_GetActorLocation().Z
    if not exp.maxZ or z > exp.maxZ then exp.maxZ = z end
end)

stop = function(why)
    if not exp.on then return 'already stopped' end
    exp.on = false
    if exp.flying then
        local pc = playerController()
        local pawn = pc and pc.Pawn
        if valid(pawn) then pcall(setFlying, pawn, false) end
    end
    if exp.loop then
        pcall(CancelDelayedAction, exp.loop)
        exp.loop = nil
    end
    out(string.format('STOP: %s (mode resets by the game: %d; highest Z %s)', tostring(why), exp.resets, tostring(exp.maxZ)))
    return 'stopped: ' .. tostring(why)
end
exp.stop = stop
function exp.report() return (exp.on and 'armed' or 'stopped') .. (exp.flying and ' (FLYING)' or '') .. '\n' .. table.concat(exp.lines, '\n') end

do
    local pc = playerController()
    local pawn = pc and pc.Pawn
    local cm = valid(pawn) and pawn.CharacterMovement
    out(string.format('ARMED %s UTC: F7 toggles flying; mode now %s, MaxFlySpeed %s, BrakingDecelerationFlying %s',
        os.date('!%H:%M:%S'), valid(cm) and tostring(MODES[cm.MovementMode] or cm.MovementMode) or '?',
        valid(cm) and tostring(cm.MaxFlySpeed) or '?', valid(cm) and tostring(cm.BrakingDecelerationFlying) or '?'))
end
tell('DragBuild fly test armed: press F7 to fly (Space up, Left Ctrl down). Press F7 again to land, after descending.')
return 'armed'
