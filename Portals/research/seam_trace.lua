-- Portals research (DevBridge, READ ONLY): what a camera-like ray hits at the exact corner where four floor tiles meet (the user's
-- "aim at the exact junction" refusal), and a straight-down trace at small offsets around it.
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function num(x) return tonumber(tostring(x)) end
local kismet = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
local ctx = FindFirstOf('DunePlayerController')
if not (valid(kismet) and valid(ctx)) then return 'no kismet or controller' end
local NO = { R = 0, G = 0, B = 0, A = 0 }
local CX, CY, FZ = 128100.1, 57348.7, 5162.8 -- a tile corner that was a pillar spot in the 2026-12-11 test
local function shoot(label, from, to)
    local hit = {}
    local struck = try(function() return kismet:LineTraceSingle(ctx, from, to, 0, false, {}, 0, hit, true, NO, NO, 0) end)
    if not struck then print(label .. ': no hit') return end
    local a = try(function() return hit.HitObjectHandle.Actor:Get() end)
    local cls = valid(a) and try(function() return a:GetClass():GetFName():ToString() end)
    local comp = try(function() return hit.Component:Get() end)
    print(string.format('%-34s %-26s at z %.2f (x %.1f y %.1f)  normal z %.3f  item %s', label, tostring(cls),
        num(try(function() return hit.ImpactPoint.Z end)) or 0, num(try(function() return hit.ImpactPoint.X end)) or 0,
        num(try(function() return hit.ImpactPoint.Y end)) or 0, num(try(function() return hit.ImpactNormal.Z end)) or 0,
        tostring(num(try(function() return hit.Item end)))))
end
-- straight down at offsets around the corner
for _, o in ipairs({ { 0, 0 }, { 3, 0 }, { -3, 0 }, { 0, 3 }, { 0, -3 }, { 8, 8 }, { -8, -8 }, { 20, 20 } }) do
    shoot(string.format('down at %+d,%+d', o[1], o[2]), { X = CX + o[1], Y = CY + o[2], Z = FZ + 40 }, { X = CX + o[1], Y = CY + o[2], Z = FZ - 40 })
end
-- a camera-like ray, 30 degrees down, from 4 sides, through the corner and a few cm either side
for _, yaw in ipairs({ 0, 90, 180, 270, 45, 225 }) do
    local r = math.rad(yaw)
    for _, off in ipairs({ 0, 4 }) do
        local from = { X = CX - math.cos(r) * 520 + math.sin(r) * off, Y = CY - math.sin(r) * 520 - math.cos(r) * off, Z = FZ + 300 }
        local to = { X = CX + math.cos(r) * 260 + math.sin(r) * off, Y = CY + math.sin(r) * 260 - math.cos(r) * off, Z = FZ - 150 }
        shoot(string.format('ray from yaw %d side, off %d', yaw, off), from, to)
    end
end
return 'done'
