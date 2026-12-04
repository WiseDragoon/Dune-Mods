-- WiseCore research: the build preview's parts, for comparing a broken WC_ATM preview with a working game one.
-- Read-only; every value that may be null goes through valid()/fname() (a GetFName on null crashes the game).
-- Run with the preview out: tools/bridge.sh WiseCore/research/probe6_preview_dump.lua
local pc = FindFirstOf('DunePlayerController')
local brush = valid(pc) and valid(pc.Pawn) and pc.Pawn.m_DuneBuildSystemComponent.m_BrushHandler.m_BuildableBrush
if not valid(brush) then print('no build preview out') return end
local h = brush.m_PlaceableBlueprint
if not valid(h) then print('the brush has no hologram actor') return end
local function try(f) local ok, v = pcall(f) if ok then return v end return '?' end
print(string.format('hologram %s, row %s, hidden %s', fname(h), try(function() return h.m_BuildingType.Name:ToString() end),
    tostring(try(function() return h.bHidden end))))
local prim = StaticFindObject('/Script/Engine.PrimitiveComponent')
for _, c in ipairs(h:K2_GetComponentsByClass(prim) or {}) do
    local comp = c:get()
    if valid(comp) then
        local mesh = '-'
        local sm = try(function() return comp.StaticMesh end)
        if type(sm) == 'userdata' and valid(sm) then mesh = fname(sm) end
        local sk = try(function() return comp.SkeletalMesh end)
        if type(sk) == 'userdata' and valid(sk) then mesh = 'skel ' .. fname(sk) end
        local mats = {}
        local n = try(function() return comp:GetNumMaterials() end)
        for i = 0, (type(n) == 'number' and n or 0) - 1 do
            local m = try(function() return comp:GetMaterial(i) end)
            local parent = type(m) == 'userdata' and valid(m) and try(function() return m.Parent end)
            mats[#mats + 1] = (type(m) == 'userdata' and valid(m) and fname(m) or 'nil')
                .. ((type(parent) == 'userdata' and valid(parent)) and ('<' .. fname(parent)) or '')
        end
        local cpd = {}
        pcall(function() comp.CustomPrimitiveData.Data:ForEach(function(i, e) cpd[#cpd + 1] = string.format('%.2f', e:get()) end) end)
        print(string.format('  %s [%s] mesh %s | visible %s hiddenInGame %s mainPass %s ownerNoSee %s | cpd {%s} | %s',
            fname(comp), fname(comp:GetClass()), mesh, tostring(try(function() return comp:IsVisible() end)),
            tostring(try(function() return comp.bHiddenInGame end)), tostring(try(function() return comp.bRenderInMainPass end)),
            tostring(try(function() return comp.bOwnerNoSee end)), table.concat(cpd, ','), table.concat(mats, ', ')))
    end
end
