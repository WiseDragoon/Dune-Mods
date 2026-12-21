-- Read-only: mantle/climb tunables (scalars only), the anim slot names, the climbing anim instance, the cvars.
local pawn = FindFirstOf('PlayerController').Pawn
local move, anim = pawn.CharacterMovement, pawn.Mesh:GetAnimInstance()
if not (valid(move) and valid(anim)) then return 'missing' end

print('== climbing component tunables')
StaticFindObject('/Script/DuneSandbox.ClimbingCharacterMovementComponent'):ForEachProperty(function(p)
    local name, kind = p:GetFName():ToString(), p:GetClass():GetFName():ToString()
    if kind == 'FloatProperty' or kind == 'IntProperty' or kind == 'BoolProperty' then
        print('  ', name, move[name])
    end
end)
print('== engine movement')
for _, n in ipairs({ 'MaxStepHeight', 'JumpZVelocity', 'MaxWalkSpeed', 'GravityScale', 'WalkableFloorZ', 'MaxAcceleration' }) do print('  ', n, move[n]) end

print('== anim slot nodes')
for i = 0, 14 do
    local n = 'AnimGraphNode_Slot' .. (i == 0 and '' or '_' .. i)
    local ok, slot = pcall(function() return anim[n].SlotName:ToString() end)
    print('  ', n, ok and slot or '?')
end

print('== cvars (a cvar the game does not have also reads 0)')
local sys = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
for _, n in ipairs({ 'DebugClimbing.UseAutoMantle', 'DebugClimbing.EnableWallMantling', 'DebugClimbing.UseMantleHeightCheck',
    'DebugClimbing.MantleRequireGroundToFinish', 'DebugClimbing.UseNewMantleLocation', 'DebugClimbing.PreventWalkOffLedgeDuration',
    'DuneAnimation.MantleExplicitTimeSpeed', 'DuneAnimation.OverrideMantleExplicitTime' }) do
    print('  ', n, sys:GetConsoleVariableIntValue(n), sys:GetConsoleVariableFloatValue(n))
end

print('== climbing anim instance')
local ci = pawn:GetClimbingAnimInstance()
if not valid(ci) then return 'none (not linked while on foot?)' end
print(full(ci:GetClass()))
local c = ci:GetClass()
local guard = 0
while valid(c) and c:GetFName():ToString() ~= 'AnimInstance' and guard < 6 do
    print('-- ' .. c:GetFName():ToString())
    c:ForEachProperty(function(p)
        local name, kind = p:GetFName():ToString(), p:GetClass():GetFName():ToString()
        if name:find('^AnimGraphNode') or name:find('^__') then return end
        local extra = ''
        if kind == 'ObjectProperty' then
            local pc = p:GetPropertyClass():GetFName():ToString()
            extra = '<' .. pc .. '>'
            if pc:find('Anim') or pc:find('BlendSpace') or pc:find('Curve') then
                local v = ci[name]
                if valid(v) then extra = extra .. ' ' .. full(v) end
            end
        elseif kind == 'FloatProperty' or kind == 'BoolProperty' or kind == 'DoubleProperty' then
            extra = '= ' .. tostring(ci[name])
        end
        print('  ', name, kind, extra)
    end)
    c, guard = c:GetSuperStruct(), guard + 1
end
