-- Read-only: what the vault meets where a pentashield stands on a railing. The player stands on foot in front of it and
-- faces it. Which shields are near, whether their list of who may pass has anyone in it, what the character is told to
-- ignore when it moves, and the vault's own traces with and without the shield. No element of an array is read.
local pc = FindFirstOf('DunePlayerController')
if not valid(pc) then return 'no player' end
local pawn = pc.Pawn
if not valid(pawn) then return 'no pawn' end
local capsule, base = pawn.CapsuleComponent, StaticFindObject('/Script/DuneSandbox.PentashieldBase')
local kismet = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
if not (valid(capsule) and valid(base) and valid(kismet)) then return 'not on foot, or a class is missing' end

local out = {}
local function say(...) out[#out + 1] = string.format(...) end
local at, yaw = pawn:K2_GetActorLocation(), pawn:K2_GetActorRotation().Yaw
local feet = at.Z - capsule:GetScaledCapsuleHalfHeight()
say('at %.0f %.0f feet %.0f yaw %.0f', at.X, at.Y, feet, yaw)

local tally = {}
for _, s in ipairs(FindAllOf('PentashieldBase') or {}) do
    local box = valid(s) and s.m_DoorCollisionBoxComponent
    if valid(box) then
        local l = box:K2_GetComponentLocation()
        local away = math.sqrt((l.X - at.X) ^ 2 + (l.Y - at.Y) ^ 2 + (l.Z - at.Z) ^ 2)
        local class = s:GetClass()
        local kind = string.format('%s, may pass: %s, collision %s, z %s', valid(class) and class:GetFName():ToString() or '?',
            tostring(s.m_PlayersWithAccess:GetArrayNum()), tostring(box:GetCollisionEnabled()), l.Z < -3000 and 'under the map' or 'in the world')
        tally[kind] = (tally[kind] or 0) + 1
        if away < 1500 then
            say('%s: %.0f cm away, may pass: %s, collision %s, profile %s', s:GetFName():ToString(), away,
                tostring(s.m_PlayersWithAccess:GetArrayNum()), tostring(box:GetCollisionEnabled()),
                box:GetCollisionProfileName():ToString())
        end
    end
end
for kind, n in pairs(tally) do say('%d x %s', n, kind) end
local ignored = capsule:CopyArrayOfMoveIgnoreActors()
say('the capsule ignores: %s', type(ignored) == 'table' and #ignored or tostring(ignored))

local dx, dy, none = math.cos(math.rad(yaw)), math.sin(math.rad(yaw)), { R = 0, G = 0, B = 0, A = 0 }
local function point(ahead, height) return { X = at.X + dx * ahead, Y = at.Y + dy * ahead, Z = feet + height } end
-- one forward sweep of the band low..high; a shield it meets is left out of the next try
local function sweep(name, low, high)
    local leave = {}
    for try = 1, 3 do
        local hit = {}
        local struck = kismet:BoxTraceSingleByProfile(pawn, point(0, (low + high) / 2), point(800, (low + high) / 2),
            { X = 1, Y = 18, Z = (high - low) / 2 }, { Pitch = 0, Yaw = yaw, Roll = 0 }, FName('Pawn'), false, leave, 0, hit, true, none, none, 0)
        if struck ~= true then say('%s, try %d: free', name, try) return end
        local actor = hit.HitObjectHandle.Actor:Get()
        if not valid(actor) then say('%s, try %d: %.0f cm, no actor', name, try, hit.Distance) return end
        local shield = actor:IsA(base) == true
        say('%s, try %d: %.0f cm, %s%s', name, try, hit.Distance, actor:GetFName():ToString(), shield and ' (a shield)' or '')
        if not shield then return end
        leave[#leave + 1] = actor
    end
end
sweep('46 to 130 cm', 46, 130)
sweep('135 to 300 cm', 135, 300)
return table.concat(out, '\n')
