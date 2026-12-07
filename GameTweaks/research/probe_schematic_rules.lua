-- DevBridge chunk (tools/bridge.sh GameTweaks/research/probe_schematic_rules.lua): what "learn schematics anywhere" reads
-- and writes, live. Read-only. Written 2026-12-07 for the exe of 2026-12-05; run when the user says the game is theirs to
-- probe (never during their test: see the memory "Hands off during live tests").
-- Shows: the game's variable (0 when off; 0 also when it does not exist), the world's two death rules as numbers and as
-- the names the game's list gives them (expected: None = 3, "EServerCustomEquipmentLossRule::None"), and the list itself.
-- Every object is checked with IsValid before a method is called on it (a call on a null object crashes the game).
local function valid(o)
    if o == nil then return false end
    local a, b = pcall(function() return o:IsValid() end)
    return a and b == true
end
local function find(path)
    local ok, o = pcall(StaticFindObject, path)
    if ok and valid(o) then return o end
end

local K = find('/Script/Engine.Default__KismetSystemLibrary')
if not K then return 'no KismetSystemLibrary yet' end
print(string.format('AllowConsumeUniqueSchematicsInInvalidLocation = %s  (the game starts it at 0; 0 also means "no such variable")',
    tostring(K:GetConsoleVariableIntValue('AllowConsumeUniqueSchematicsInInvalidLocation'))))

local list = find('/Script/DuneSandbox.EServerCustomEquipmentLossRule')
print('the list of rule names: ' .. (list and 'found' or 'NOT FOUND'))
if list then
    pcall(function()
        list:ForEachName(function(name, value) print(string.format('  %d = %s', value, name:ToString())) end)
    end)
end

local world = find('/Script/DuneSandbox.Default__UserServerCustomSettings')
print('the world\'s settings (class default): ' .. (world and 'found' or 'NOT FOUND'))
if world then
    for _, property in ipairs({ 'DropEquipmentOnDeath', 'SandwormConsequences' }) do
        local ok, v = pcall(function() return world[property] end)
        local name = 'n/a'
        if ok and type(v) == 'number' and list then
            local a, n = pcall(function() return list:GetNameByValue(math.tointeger(v)):ToString() end)
            name = a and n or ('error: ' .. tostring(n))
        end
        print(string.format('  %-22s = %s  (%s)', property, ok and tostring(v) or ('error: ' .. tostring(v)), name))
    end
end
return 'done'
