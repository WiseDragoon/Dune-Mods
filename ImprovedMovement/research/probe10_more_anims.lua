-- Read-only: a second pass for other names a vault could hide under.
local registry = StaticFindObject('/Script/AssetRegistry.Default__AssetRegistryHelpers'):GetAssetRegistry()
if not valid(registry) then return 'no registry' end
local found, hits = {}, {}
registry:GetAssetsByClass({ PackageName = FName('/Script/Engine'), AssetName = FName('AnimSequence') }, found, false)
for _, e in ipairs(found) do
    local path = e:get().PackageName:ToString()
    local name = path:match('[^/]+$'):lower()
    if path:find('/Humans/', 1, true) then
        for _, w in ipairs({ '_over', 'over_', 'obstacle', 'fence', 'railing', 'parkour', 'jump_', 'fall_', 'land' }) do
            if name:find(w, 1, true) then hits[#hits + 1] = path break end
        end
    end
end
table.sort(hits)
print(#hits)
for _, p in ipairs(hits) do print((p:gsub('/Game/Dune/Animations/Humans/', ''))) end
