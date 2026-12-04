-- DragBuild research (read-only): pillar models' bounds, and how built pillars stand (stacks: same x, y).
local D = 'Z:/home/wisedragoon/Git/dune-mods/DragBuild/Scripts/'
local G = dofile(D .. 'game.lua')
local out = {}
local function add(s) out[#out + 1] = s end
for _, row in ipairs({ 'Atreides_Outpost_Column', 'Atreides_Outpost_Pillar_Bottom', 'Atreides_Outpost_Pillar_Middle',
    'Atreides_Outpost_Pillar_Top', 'Atreides_Outpost_Column_Corner' }) do
    local info = G.row(row)
    local mesh = info and info.meshPath and (StaticFindObject(info.meshPath) or nil)
    if not (mesh and mesh:IsValid()) and info and info.meshPath then
        local ok, m = pcall(LoadAsset, info.meshPath)
        if ok then mesh = m end
    end
    local b = '?'
    if mesh and mesh:IsValid() then
        local box = mesh:GetBoundingBox()
        b = string.format('X %.0f..%.0f, Y %.0f..%.0f, Z %.0f..%.0f', box.Min.X, box.Max.X, box.Min.Y, box.Max.Y, box.Min.Z, box.Max.Z)
    end
    add(string.format('%s: group %s, cost %s, mesh %s: %s', row, tostring(info and info.group),
        info and (function() local t = {} for k, v in pairs(info.cost or {}) do t[#t + 1] = v .. ' ' .. k end return table.concat(t, ', ') end)() or '?',
        tostring(info and info.meshPath and info.meshPath:match('[^.]+$')), b))
end
-- built pillars: instanced components drawing a column or pillar mesh
local stacks = {}
for _, c in ipairs(FindAllOf('DuneInstancedBuildingComponent') or {}) do
    local okM, mn = pcall(function() return c.StaticMesh:GetFName():ToString() end)
    if okM and (mn:find('Column') or mn:find('Pillar')) then
        local n = c:GetInstanceCount()
        for i = 0, n - 1 do
            local t = {}
            if c:GetInstanceTransform(i, t, true) and t.Translation then
                local p = t.Translation
                local k = string.format('%.0f,%.0f', p.X, p.Y)
                stacks[k] = stacks[k] or {}
                table.insert(stacks[k], string.format('%.0f %s', p.Z, mn:gsub('SM_Env_PB_Atre_Outpost_', '')))
            end
        end
    end
end
local shown = 0
for k, list in pairs(stacks) do
    table.sort(list)
    if #list > 1 or shown < 6 then add('at (' .. k .. '): ' .. table.concat(list, ' | ')) shown = shown + 1 end
    if shown > 20 then break end
end
add('pillar positions: ' .. (function() local n = 0 for _ in pairs(stacks) do n = n + 1 end return n end)())
return table.concat(out, '\n')
