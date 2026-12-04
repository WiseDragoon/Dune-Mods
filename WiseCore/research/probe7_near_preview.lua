-- WiseCore research: every mesh component within 4 m of the build preview, with its owner, mesh and visibility.
-- SAFE version of the probe that crashed the game on 2026-12-01 (it did (comp.StaticMesh or ...):GetFName() on a
-- component with no mesh). Every object goes through valid() / fname() here. Read-only.
local pc = FindFirstOf('DunePlayerController')
local b = valid(pc) and valid(pc.Pawn) and pc.Pawn.m_DuneBuildSystemComponent.m_BrushHandler.m_BuildableBrush
local h = valid(b) and b.m_PlaceableBlueprint
if not valid(h) then print('no build preview out') return end
local p = h:K2_GetActorLocation()
print(string.format('preview %s at %.0f %.0f %.0f', fname(h), p.X, p.Y, p.Z))
local function meshName(comp)
    local ok, m = pcall(function() return comp.StaticMesh end)
    if ok and type(m) == 'userdata' and valid(m) then return fname(m) end
    return '-'
end
local n = 0
for _, comp in ipairs(FindAllOf('StaticMeshComponent') or {}) do
    if valid(comp) then
        local ok, l = pcall(function() return comp:K2_GetComponentLocation() end)
        if ok and l and math.abs(l.X - p.X) < 400 and math.abs(l.Y - p.Y) < 400 and math.abs(l.Z - p.Z) < 400 then
            local owner = comp:GetOwner()
            local okv, vis = pcall(function() return comp:IsVisible() end)
            n = n + 1
            print(string.format('  %s [%s] owner %s [%s] mesh %s visible %s offset %.0f %.0f %.0f', fname(comp), fname(comp:GetClass()),
                valid(owner) and fname(owner) or '-', valid(owner) and fname(owner:GetClass()) or '-', meshName(comp),
                tostring(okv and vis), l.X - p.X, l.Y - p.Y, l.Z - p.Z))
        end
    end
end
print(n .. ' static mesh components within 4 m')
