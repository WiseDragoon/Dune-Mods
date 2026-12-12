-- Portals research probe 15 (DevBridge, READS ONLY): how an Ornithopter's camera and steering are kept, because after a portal trip the
-- Scout turns back toward where the camera still looks (PlayerController:SetControlRotation turns a walker's and a bike's view, not a thopter's).
--   tools/bridge.sh Portals/research/probe15_thopter_camera.lua       (run while sitting in the Scout, parked or flying, is best)
--  A) the Ornithopter / vehicle / player controller / camera manager classes' own properties and functions with camera, control, rotat, aim,
--     look, view, yaw, steer, target, input, orient, heading, pilot, cursor or mouse in the name (names and types only);
--  B) the player's controller, camera manager and pawn: rotations now (control rotation, camera rotation, actor rotation), the view target;
--  C) the plain values of the matching properties on the pawn when it is an Ornithopter, and on its camera-like components.
-- RULE: IsValid() before any method call, also on lookups (a null UObject crashes UE4SS and pcall does not catch it).
local WORDS = { 'camera', 'control', 'rotat', 'aim', 'look', 'view', 'yaw', 'steer', 'target', 'input', 'orient', 'heading', 'pilot', 'cursor', 'mouse' }
local MAX = 90 -- lines per class
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function match(name)
    local low = name:lower()
    for _, w in ipairs(WORDS) do if low:find(w, 1, true) then return true end end
    return false
end
local function rot(r) if type(r) ~= 'table' and type(r) ~= 'userdata' then return tostring(r) end
    local p, y, ro = try(function() return r.Pitch end), try(function() return r.Yaw end), try(function() return r.Roll end)
    if type(y) == 'number' then return string.format('pitch %.1f yaw %.1f roll %.1f', p or 0, y, ro or 0) end
    return '?' end
local function plain(x)
    if type(x) == 'number' or type(x) == 'boolean' or type(x) == 'string' then return tostring(x) end
    if valid(x) then return '<object ' .. (try(function() return x:GetFullName() end) or '?') .. '>' end
    if type(x) == 'userdata' then
        local y = try(function() return x.Yaw end)
        if type(y) == 'number' then return rot(x) end
        local X = try(function() return x.X end)
        if type(X) == 'number' then return string.format('%.1f, %.1f, %.1f', X, try(function() return x.Y end) or 0, try(function() return x.Z end) or 0) end
    end
end

local function members(path)
    local c = try(function() return StaticFindObject(path) end)
    if not valid(c) then print(path .. ' not found') return end
    print(path)
    local lines = 0
    local k, depth = c, 0
    while valid(k) and depth < 40 and lines < MAX do
        local owner = fname(k)
        if owner == 'Object' or owner == 'Actor' then break end
        pcall(function()
            k:ForEachProperty(function(p)
                local name = fname(p)
                if match(name) and lines < MAX then
                    lines = lines + 1
                    print(string.format('  prop %-42s %-34s (%s)', name, tostring(try(function() return p:GetClass():GetFName():ToString() end) or '?'), owner))
                end
            end)
        end)
        pcall(function()
            k:ForEachFunction(function(f)
                local name = fname(f)
                if match(name) and lines < MAX then
                    lines = lines + 1
                    print(string.format('  func %-42s (%s)', name, owner))
                end
            end)
        end)
        k = try(function() return k:GetSuperStruct() end)
        depth = depth + 1
    end
end

print('== A) class members')
for _, path in ipairs({ '/Script/DuneSandbox.DuneOrnithopter', '/Script/DuneSandbox.DuneVehicle', '/Script/Engine.PlayerController',
    '/Script/Engine.PlayerCameraManager' }) do members(path) end

print('== B) the player now')
local pc = try(function() return FindFirstOf('PlayerController') end)
if not valid(pc) then return 'no player controller' end
print('control rotation: ' .. rot(try(function() return pc:GetControlRotation() end)))
local pcm = try(function() return pc.PlayerCameraManager end)
if valid(pcm) then
    print('camera manager ' .. fname(pcm) .. ' (' .. fname(try(function() return pcm:GetClass() end)) .. '): camera rotation ' .. rot(try(function() return pcm:GetCameraRotation() end))
        .. ', camera location ' .. tostring(plain(try(function() return pcm:GetCameraLocation() end)) or '?'))
    local vt = try(function() return pcm:GetViewTarget() end)
    print('view target: ' .. (valid(vt) and (try(function() return vt:GetFullName() end) or '?') or 'none'))
end
local pawn = try(function() return pc:K2_GetPawn() end)
if not valid(pawn) then return 'no pawn' end
local cname = fname(try(function() return pawn:GetClass() end))
print('pawn: ' .. fname(pawn) .. ' (' .. cname .. ') actor rotation ' .. rot(try(function() return pawn:K2_GetActorRotation() end)))
print('pawn controller: ' .. (valid(try(function() return pawn:GetController() end)) and 'valid' or 'none') .. ', pawn base aim rotation ' .. rot(try(function() return pawn:GetBaseAimRotation() end)))

print('== B2) a flying vehicle keeps its own control rotator (DuneFlyingVehicle:GetControlRotator / SetControlRotator, m_InputRotation)')
print('GetControlRotator: ' .. rot(try(function() return pawn:GetControlRotator() end)))
print('m_InputRotation: ' .. tostring(plain(try(function() return pawn.m_InputRotation end)) or '?'))
print('m_InputDirection: ' .. tostring(plain(try(function() return pawn.m_InputDirection end)) or '?'))
print('m_FreeLook: ' .. tostring(try(function() return pawn.m_FreeLook end)))
print('m_InputControlRotatorMaxDeltaYaw: ' .. tostring(try(function() return pawn.m_InputControlRotatorMaxDeltaYaw end)))
print('== C) the pawn\'s matching properties and camera-like components')
local k, depth = try(function() return pawn:GetClass() end), 0
local lines = 0
while valid(k) and depth < 40 and lines < 160 do
    local owner = fname(k)
    if owner == 'Object' then break end
    pcall(function()
        k:ForEachProperty(function(p)
            local name = fname(p)
            if match(name) and lines < 160 then
                local shown = plain(try(function() return pawn[name] end))
                lines = lines + 1
                print(string.format('  %-44s %s  (%s)', name, tostring(shown or '(not a plain value)'), owner))
            end
        end)
    end)
    k = try(function() return k:GetSuperStruct() end)
    depth = depth + 1
end
local comps = try(function() return pawn:K2_GetComponentsByClass(StaticFindObject('/Script/Engine.ActorComponent')) end)
for _, c in ipairs(type(comps) == 'table' and comps or {}) do
    if valid(c) then
        local cn, nn = fname(try(function() return c:GetClass() end)), fname(c)
        local low = (cn .. nn):lower()
        if low:find('camera', 1, true) or low:find('springarm', 1, true) or low:find('view', 1, true) or low:find('aim', 1, true) or low:find('control', 1, true) then
            print(string.format('  component %s (%s) rotation %s, relative %s', nn, cn, rot(try(function() return c:K2_GetComponentRotation() end)),
                rot(try(function() return c.RelativeRotation end))))
        end
    end
end
return 'done'
