-- Read-only probe: the cold protection the vehicle you sit in gives, and the one your character has now (clothes, vehicle and anything else
-- together). The game shows neither the second number nor whether the first reaches it. Run it once in the vehicle and once outside:
--   tools/bridge.sh RegisTank/research/read_cold.lua
local pc = FindFirstOf('PlayerController')
local pawn = valid(pc) and pc:K2_GetPawn()
if not valid(pawn) then return 'no character: not in a world yet' end
-- (a vehicle's field; a character has none, and the bridge then reads no number. In the turret the player does not control the tank)
local given = pawn.m_CachedColdProtection
print(type(given) == 'number' and 'driving a vehicle, which gives ' .. given or 'not driving: on foot, or in another seat')
for _, set in ipairs(FindAllOf('DuneColdnessAttributeSet') or {}) do
    if valid(set) and set:GetFullName():find('BP_DunePlayerCharacter_C_', 1, true) then
        print(string.format('character: cold protection %.2f, cold level %.2f of %.2f', set.ColdProtectionCurrent.CurrentValue,
            set.ColdLevelCurrent.CurrentValue, set.ColdLevelMax.CurrentValue))
    end
end
