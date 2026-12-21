-- Read-only: every AnimSequence and AnimMontage in the asset registry whose path mentions a traversal word.
local helpers = StaticFindObject('/Script/AssetRegistry.Default__AssetRegistryHelpers')
if not valid(helpers) then return 'no registry helpers' end
local registry = helpers:GetAssetRegistry()
if not valid(registry) then return 'no registry' end
local words = { 'vault', 'mantl', 'climb', 'hurdle', 'jumpover', 'jump_over', 'stepup', 'step_up', 'ledge', 'slide', 'roll', 'leap', 'hop' }
for _, class in ipairs({ 'AnimSequence', 'AnimMontage' }) do
    local found, total, hits = {}, 0, {}
    registry:GetAssetsByClass({ PackageName = FName('/Script/Engine'), AssetName = FName(class) }, found, false)
    for _, e in ipairs(found) do
        local a = e:get()
        local path = a.PackageName:ToString()
        total = total + 1
        local low = path:lower()
        for _, w in ipairs(words) do
            if low:find(w, 1, true) then hits[#hits + 1] = path break end
        end
    end
    table.sort(hits)
    print('== ' .. class .. ': ' .. #hits .. ' of ' .. total)
    for _, p in ipairs(hits) do print(p) end
end
