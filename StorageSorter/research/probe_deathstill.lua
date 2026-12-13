-- Research probe (DevBridge, reads only): each deathstill's state and distance, the base's corpse stacks, and the
-- backpack's free slots and volume. Leaves S.ds (deathstill paths) and S.corpses ({ id, inv path }).
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
assert(game.init(N))
local pc, pawn = game.player()
local px, py, pz = game.position(pawn)
S.ds, S.corpses = {}, {}
local totem
for _, a in ipairs(FindAllOf('DeathstillPlaceable') or {}) do
    local ent = 0 pcall(function() ent = a.EntityId.m_Id end)
    if ent ~= 0 then
        local x, y, z = game.position(a)
        totem = a.m_TotemOwnerEntityId.m_Id
        S.ds[#S.ds + 1] = a:GetFullName():match('^%S+ (.+)$')
        print(string.format('%s  %-28s %5.1f m deposited %s state %s yield %s total %.0f active %.0f', a.m_BuildingType.Name:ToString(),
            a:GetFName():ToString(), math.sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2) / 100, tostring(a.m_bIsCorpseDeposited),
            tostring(a.m_DeathstillState), tostring(a.m_ConversionYield), a.m_TotalConversionTimeInSeconds, a.m_ActiveConversionTimeInSeconds))
    end
end
for _, s in ipairs(game.storages(totem)) do
    for _, it in ipairs(game.items(pawn, s.inv) or {}) do
        if it.template == 'Corpse' then
            S.corpses[#S.corpses + 1] = { id = it.id, inv = s.id }
            print('corpse stack ' .. it.count .. ' in ' .. s.label)
        end
    end
end
local bp = game.backpack(pawn)
local fv, mv = game.freeVolume(bp)
print('backpack free slots ' .. tostring(game.freeSlots(bp)) .. ' free volume ' .. tostring(fv) .. ' / ' .. tostring(mv))
return #S.ds .. ' deathstills, ' .. #S.corpses .. ' corpse stacks'
