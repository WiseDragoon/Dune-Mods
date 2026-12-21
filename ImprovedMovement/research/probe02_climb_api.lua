-- Read-only, metadata only: names and types of the climbing/mantle members (no values read).
local pawn = FindFirstOf('PlayerController').Pawn
local move, anim = pawn.CharacterMovement, pawn.Mesh:GetAnimInstance()
if not (valid(move) and valid(anim)) then return 'missing' end
print('== movement class: every own property and function of ClimbingCharacterMovementComponent / Dune one')
local cl = StaticFindObject('/Script/DuneSandbox.ClimbingCharacterMovementComponent')
local function own(cls, label)
    if not valid(cls) then print('no class', label) return end
    print('-- ' .. label .. ' properties')
    cls:ForEachProperty(function(p) print('  ', p:GetFName():ToString(), p:GetClass():GetFName():ToString()) end)
    print('-- ' .. label .. ' functions')
    cls:ForEachFunction(function(f)
        local params = {}
        f:ForEachProperty(function(p) params[#params + 1] = p:GetClass():GetFName():ToString() .. ' ' .. p:GetFName():ToString() end)
        print('  ', f:GetFName():ToString(), '(' .. table.concat(params, ', ') .. ')')
    end)
end
own(cl, 'ClimbingCharacterMovementComponent')
print('== pawn functions')
for _, pat in ipairs({ 'climb', 'mantle', 'ledge', 'vault', 'montage', 'jump', 'rootmotion' }) do
    print('-- ' .. pat); funcs(pawn, pat)
end
print('== anim instance members')
for _, pat in ipairs({ 'mantle', 'montage', 'slot', 'rootmotion' }) do
    print('-- ' .. pat); funcs(anim, pat); props(anim, pat)
end
