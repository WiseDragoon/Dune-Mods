-- WiseCore research step 2 (CORE-PLAN.md): do game placeable rows share a Blueprint class? Read-only.
local dt = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData')
local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
local byClass, rows, nbs = {}, 0, 0
dt:ForEachRow(function(name, row)
    rows = rows + 1
    local ok, cls = pcall(function() return ksl:Conv_SoftClassReferenceToString(row.m_Placeable):ToString() end)
    cls = ok and cls or ('?' .. tostring(cls))
    if cls:find('^/NBS/') then nbs = nbs + 1 return end
    local shown = pcall(function() return row.m_bShowInList end) and row.m_bShowInList
    local list = byClass[cls] or {}
    byClass[cls] = list
    list[#list + 1] = tostring(name) .. (shown and '' or '(hidden)') .. ' "' .. row.m_DisplayName:ToString() .. '"'
end)
local shared, classes = {}, 0
for cls, list in pairs(byClass) do
    classes = classes + 1
    if #list > 1 then shared[#shared + 1] = string.format('%d x %s: %s', #list, cls:match('[^/]+$'), table.concat(list, ', ')) end
end
table.sort(shared)
print(string.format('%d rows (%d from NBS classes, skipped), %d game classes, %d classes used by more than one row', rows, nbs, classes, #shared))
for _, s in ipairs(shared) do print(s) end
