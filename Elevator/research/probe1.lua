-- Research probe 1 (read-only). Run in a world with DevBridge: tools/bridge.sh Elevator/research/probe1.lua
-- Answers: can the player be reached and moved (authority)? Are NBS runtime classes found by their [class] name?
-- What does the interaction component of an NBS placeable look like (for using the console with E)?
local pc = FindFirstOf('PlayerController')
print('controller', pc)
local pawn = pc and pc:K2_GetPawn()
print('pawn', pawn)
if pawn then
    print('location', pawn:K2_GetActorLocation(), 'authority', pawn:HasAuthority())
    print('is Character', pawn:IsA(StaticFindObject('/Script/Engine.Character')))
end

-- NBS creates these classes at run time. SpiceVendor's consoles are NBS items too, so they show whether FindAllOf
-- finds an NBS class by its [class] name before our own console exists.
for _, name in ipairs({ 'BP_Elevator_Console_C', 'BP_SpiceVendor_Machine_C', 'BP_LootSchematicVendor_Machine_C',
    'BP_Choam_SideTable_Placeable_C', 'DuneExchangeTerminal' }) do
    local list = FindAllOf(name)
    print(string.format('%-36s %d', name, list and #list or 0))
end

local sample
for _, name in ipairs({ 'BP_Elevator_Console_C', 'BP_LootSchematicVendor_Machine_C', 'BP_SpiceVendor_Machine_C' }) do
    sample = sample or (FindAllOf(name) or {})[1]
end
if sample then
    print('sample', sample, 'hologram', sample.m_bIsHologram)
    print('-- components'); comps(sample)
    print('-- properties matching "interact"'); props(sample, 'interact')
    print('-- functions matching "interact"'); funcs(sample, 'interact')
end
