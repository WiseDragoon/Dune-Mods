-- WiseCore research: which loaded static meshes have bLoadNaniteFallbackMeshGeometry (Funcom's flag: the mesh's
-- non-Nanite geometry is loaded; build previews draw without Nanite and need it), and is that the placeable rows'
-- models (CDT_PlaceableData m_StaticMesh)? Read-only; valid() before every access.
local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
local rows = {}
local p = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData')
if valid(p) then
    p:ForEachRow(function(name, row)
        local ok, path = pcall(function() return ksl:Conv_SoftObjectReferenceToString(row.m_StaticMesh):ToString() end)
        if ok and path ~= '' then rows[path] = tostring(name) end
    end)
end
local counts = { rowTrue = 0, rowFalse = 0, otherTrue = 0, otherFalse = 0 }
local samples = { rowFalse = {}, otherTrue = {} }
for _, m in ipairs(FindAllOf('StaticMesh') or {}) do
    if valid(m) then
        local full = m:GetFullName()
        local path = full and full:match('^%S+ (.+)$')
        local okf, flag = pcall(function() return m.bLoadNaniteFallbackMeshGeometry end)
        if path and okf then
            local isRow = rows[path] ~= nil
            local key = (isRow and 'row' or 'other') .. (flag and 'True' or 'False')
            counts[key] = counts[key] + 1
            if (key == 'rowFalse' or key == 'otherTrue') and #samples[key] < 12 then
                samples[key][#samples[key] + 1] = path:match('[^/]+$') .. (isRow and (' (row ' .. rows[path] .. ')') or '')
            end
        end
    end
end
print(string.format('loaded meshes: row models with the flag %d, row models without %d, other meshes with %d, other without %d',
    counts.rowTrue, counts.rowFalse, counts.otherTrue, counts.otherFalse))
print('row models without the flag: ' .. table.concat(samples.rowFalse, ', '))
print('other meshes with the flag: ' .. table.concat(samples.otherTrue, ', '))
