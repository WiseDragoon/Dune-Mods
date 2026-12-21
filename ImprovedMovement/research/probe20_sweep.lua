-- Read-only: a box swept forward in the band a vault cares about, from the trial origin, along each obstacle's ray.
-- Does the ...ByProfile trace (what would stop a Pawn) see the same things as the Visibility channel?
local K = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
local pawn = FindFirstOf('DunePlayerController').Pawn
local O = { x = 127614.9, y = 51924.6, z = 7064.0 }
local feet = O.z - 92
local NONE = { R = 0, G = 0, B = 0, A = 0 }
local cap = pawn.CapsuleComponent
print('capsule profile', cap:GetCollisionProfileName():ToString())
for _, case in ipairs({ { 260, 'railing' }, { 300, 'small chest' }, { 210, 'container' } }) do
    local yaw, label = case[1], case[2]
    local dx, dy = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
    for _, band in ipairs({ { 50, 115 }, { 125, 200 } }) do
        local z = feet + (band[1] + band[2]) / 2
        local a, b = { X = O.x, Y = O.y, Z = z }, { X = O.x + dx * 600, Y = O.y + dy * 600, Z = z }
        local half = { X = 1, Y = 18, Z = (band[2] - band[1]) / 2 }
        local rot = { Pitch = 0, Yaw = yaw, Roll = 0 }
        local hp, hv = {}, {}
        local p = K:BoxTraceSingleByProfile(pawn, a, b, half, rot, FName('Pawn'), false, {}, 0, hp, true, NONE, NONE, 0)
        local v = K:BoxTraceSingle(pawn, a, b, half, rot, 0, false, {}, 0, hv, true, NONE, NONE, 0)
        print(label, 'band', band[1], band[2], 'pawn', p, p and string.format('%.1f', hp.Distance) or '-', 'visibility', v, v and string.format('%.1f', hv.Distance) or '-')
    end
end
local t0 = os.clock()
for i = 1, 100 do
    local h = {}
    K:BoxTraceSingleByProfile(pawn, { X = O.x, Y = O.y, Z = O.z }, { X = O.x, Y = O.y - 200, Z = O.z }, { X = 1, Y = 18, Z = 30 }, { Pitch = 0, Yaw = 270, Roll = 0 }, FName('Pawn'), false, {}, 0, h, true, NONE, NONE, 0)
end
print(string.format('100 sweeps %.1f ms', (os.clock() - t0) * 1000))
local l = pawn:K2_GetActorLocation()
print(string.format('player now %.1f %.1f %.1f', l.X, l.Y, l.Z))
