-- Read-only: the cross-section of what stands along a ray from the player. Traces straight down every 5 cm and
-- prints the height over the player's feet where each lands, run-length grouped. S.profile = { yaw, from, to }.
local pawn = FindFirstOf('PlayerController').Pawn
if not valid(pawn) then return 'no pawn' end
local kismet = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
local at = pawn:K2_GetActorLocation()
local feet = at.Z - 92
local none = { R = 0, G = 0, B = 0, A = 0 }
for _, ray in ipairs(S.profiles) do
    local w = math.rad(ray[1])
    local runs = {}
    for d = ray[2], ray[3], 5 do
        local x, y = at.X + math.cos(w) * d, at.Y + math.sin(w) * d
        local hit = {}
        local h = '-'
        if kismet:LineTraceSingle(pawn, { X = x, Y = y, Z = feet + 450 }, { X = x, Y = y, Z = feet - 300 }, 0, false, {}, 0,
            hit, true, none, none, 0) == true then
            h = string.format('%.0f', 450 - hit.Distance)
        end
        local r = runs[#runs]
        if r and r[3] == h then r[2] = d else runs[#runs + 1] = { d, d, h } end
    end
    local out = {}
    for _, r in ipairs(runs) do out[#out + 1] = r[1] .. '-' .. r[2] .. ':' .. r[3] end
    print(ray[4], 'yaw ' .. ray[1], table.concat(out, '  '))
end
