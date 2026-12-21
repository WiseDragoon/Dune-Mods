-- Read-only, metadata only: the classes probe02 did not list, filtered on mantle/climb/jump/ledge/hop/vault.
local pawn = FindFirstOf('PlayerController').Pawn
if not valid(pawn) then return 'no pawn' end
local words = { 'mantle', 'climb', 'jump', 'ledge', 'hop', 'vault' }
local function hit(name)
    name = name:lower()
    for _, w in ipairs(words) do if name:find(w, 1, true) then return true end end
end
local function own(cls, all)
    local label = cls:GetFName():ToString()
    cls:ForEachProperty(function(p)
        local n = p:GetFName():ToString()
        if all or hit(n) then print(label, 'property', n, p:GetClass():GetFName():ToString()) end
    end)
    cls:ForEachFunction(function(f)
        local n = f:GetFName():ToString()
        if all or hit(n) then print(label, 'function', n) end
    end)
end
local function chain(obj, stopAt)
    local c, i = obj:GetClass(), 0
    while valid(c) and i < 8 and not stopAt[c:GetFName():ToString()] do
        own(c, false)
        c, i = c:GetSuperStruct(), i + 1
    end
end
chain(pawn, { Character = true })
chain(pawn.CharacterMovement, { ClimbingCharacterMovementComponent = true })
local mesh = pawn.Mesh
local anim = valid(mesh) and mesh:GetAnimInstance()
if valid(anim) then chain(anim, { AnimInstance = true }) end
local loco = StaticFindObject('/Script/DuneSandbox.DuneLocomotionAnimInstance')
if valid(loco) then own(loco, false) end
