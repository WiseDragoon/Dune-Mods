-- Helpers for driving the character in a live test. game.py puts this file in front of every chunk it sends to DevBridge
-- (which supplies valid, fname, funcs, props), so write a chunk as if these were already defined:
--   scripts/game.py "local a = piece('WC_ATM', 127522, 50040, 7738) print(stand(a, 170, 90, 90))"
local function try(f) local ok, v = pcall(f) if ok then return v end return nil end
local function me()
    for _, c in ipairs(FindAllOf('DunePlayerController') or {}) do
        if valid(c) and not fname(c):find('Default__') and valid(c.Pawn) then return c, c.Pawn end
    end
end
local function onFoot() local _, p = me() return p ~= nil and fname(p:GetClass()) == 'BP_DunePlayerCharacter_C' end
-- prints where the character is and looks
local function position()
    local pc, p = me()
    if not p then print('no character') return end
    local l, r = p:K2_GetActorLocation(), pc.ControlRotation
    print(string.format('AT %.0f %.0f %.0f %.0f %.0f %s', l.X, l.Y, l.Z, r.Yaw, r.Pitch, fname(p:GetClass())))
end
-- puts the character (on foot) at a spot, standing still
local function move(x, y, z, yaw, pitch)
    local pc, p = me()
    if not onFoot() then print('NOT ON FOOT') return end
    p:K2_SetActorLocation({ X = x, Y = y, Z = z }, false, {}, true)
    local m = p.CharacterMovement
    if valid(m) then m:StopMovementImmediately() end
    if yaw then pc:SetControlRotation({ Pitch = pitch or 0, Yaw = yaw, Roll = 0 }) end
end
-- the built piece of `row` (its building type, e.g. 'WC_ATM') closest to the given spot
local function piece(row, x, y, z)
    local best, d2
    for _, a in ipairs(FindAllOf('DunePlaceableBase') or {}) do
        if valid(a) and not fname(a):find('Default__') and try(function() return a.m_BuildingType.Name:ToString() end) == row then
            local l = a:K2_GetActorLocation()
            local d = (l.X - x) ^ 2 + (l.Y - y) ^ 2 + (l.Z - z) ^ 2
            if not d2 or d < d2 then best, d2 = a, d end
        end
    end
    return best
end
-- stands the character `dist` cm from an actor on the side `side` degrees off its forward, looking at a point `h` above it
local function stand(a, dist, side, h)
    local pc, p = me()
    if not (pc and valid(a)) then return 'no pawn or piece' end
    if not onFoot() then return 'NOT ON FOOT' end
    local l, f = a:K2_GetActorLocation(), a:GetActorForwardVector()
    local base = math.atan(f.Y, f.X) + math.rad(side)
    local to = { X = l.X + math.cos(base) * dist, Y = l.Y + math.sin(base) * dist, Z = l.Z + 110 }
    local yaw = math.deg(math.atan(l.Y - to.Y, l.X - to.X))
    local moved = p:K2_TeleportTo(to, { Pitch = 0, Yaw = yaw, Roll = 0 })
    pc:SetControlRotation({ Pitch = math.deg(math.atan((l.Z + h) - (to.Z + 70), dist)), Yaw = yaw, Roll = 0 })
    return 'moved=' .. tostring(moved) .. string.format(' to %.0f %.0f %.0f yaw %.0f', to.X, to.Y, to.Z, yaw)
end
-- the prompt objects aimed at an actor, printed and returned by class: press one with :OnCompleteInteraction()
local function lines(a)
    local out = {}
    for _, i in ipairs(FindAllOf('Interaction') or {}) do
        if valid(i) and not fname(i):find('Default__') then
            local t = try(function() return i:GetTargetActor() end)
            if valid(t) and t:GetAddress() == a:GetAddress() then
                local cls = fname(i:GetClass())
                out[cls] = i
                print('  line', cls, try(function() return i.m_DisplayName:ToString() end))
            end
        end
    end
    return out
end
-- points the camera (the crosshair) at height h above an actor; call a few times, the camera follows the rotation
local function aim(a, h)
    local pc = me()
    local cam = pc.PlayerCameraManager:GetCameraLocation()
    local l = a:K2_GetActorLocation()
    local dx, dy, dz = l.X - cam.X, l.Y - cam.Y, l.Z + h - cam.Z
    pc:SetControlRotation({ Pitch = math.deg(math.atan(dz, math.sqrt(dx * dx + dy * dy))), Yaw = math.deg(math.atan(dy, dx)), Roll = 0 })
end
-- one press of a game input action (IA_WeaponAttack, ...)
local function press(name)
    local sub, act
    for _, s in ipairs(FindAllOf('DunePlayerInputSubsystem') or {}) do if valid(s) and not fname(s):find('Default__') then sub = s end end
    for _, a in ipairs(FindAllOf('InputAction') or {}) do if valid(a) and fname(a) == name then act = a end end
    if not (sub and act) then print('no input action ' .. name) return end
    sub:InjectInputVectorForAction(act, { X = 1, Y = 0, Z = 0 }, {}, {})
    print('pressed ' .. name)
end
local function window()
    local pc = me()
    local w = pc and pc.MyHUD:GetActiveWindow()
    return valid(w) and w or nil
end
local function closeWindow()
    local w = window()
    if w then w:CloseWindow() print('window closed') else print('no window open') end
end
-- the Confirm button of the game's "Travel Confirmation" dialog
local function confirmTravel()
    local w = window()
    if not (w and fname(w:GetClass()) == 'W_MetaDialog_C') then print('NO DIALOG') return end
    w:HandleConfirmButtonClickedEvent()
    print('CONFIRMED')
end
