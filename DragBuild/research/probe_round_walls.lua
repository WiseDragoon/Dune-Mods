-- DragBuild research (read-only): rounded walls' bounds, groups, and how built ones stand (stacks: same x, y).
local D = 'Z:/home/wisedragoon/Git/dune-mods/DragBuild/Scripts/'
local G = dofile(D .. 'game.lua')
local out = {}
local function add(s) out[#out + 1] = s end
for _, row in ipairs({ 'Atreides_Outpost_Wall_Round_Corner_01', 'Atreides_Outpost_Wall_Round_Corner_02',
    'Atreides_Outpost_Wall_Round_Corner_03', 'Atreides_Outpost_Wall_Round_Corner_Half' }) do
    local info = G.row(row)
    local mesh = info and info.meshPath and StaticFindObject(info.meshPath)
    if not (mesh and mesh:IsValid()) and info and info.meshPath then local ok, m = pcall(LoadAsset, info.meshPath) if ok then mesh = m end end
    local b = '?'
    if mesh and mesh:IsValid() then
        local box = mesh:GetBoundingBox()
        b = string.format('X %.0f..%.0f, Y %.0f..%.0f, Z %.0f..%.0f', box.Min.X, box.Max.X, box.Min.Y, box.Max.Y, box.Min.Z, box.Max.Z)
    end
    add(string.format('%s: group %s, mesh %s: %s', row, tostring(info and info.group), tostring(info and info.meshPath and info.meshPath:match('[^.]+$')), b))
end
local stacks = {}
for _, c in ipairs(FindAllOf('DuneInstancedBuildingComponent') or {}) do
    local okM, mn = pcall(function() return c.StaticMesh:GetFName():ToString() end)
    if okM and mn:find('Round') and mn:find('Wall') then
        for i = 0, c:GetInstanceCount() - 1 do
            local t = {}
            if c:GetInstanceTransform(i, t, true) and t.Translation then
                local p = t.Translation
                local q = t.Rotation
                local yaw = math.deg(2 * math.atan(q.Z, q.W))
                local k = string.format('%.0f,%.0f', p.X, p.Y)
                stacks[k] = stacks[k] or {}
                table.insert(stacks[k], string.format('%.0f yaw %.0f %s', p.Z, yaw, mn:gsub('SM_Env_PB_Atre_Outpost_', '')))
            end
        end
    end
end
local n = 0
for k, list in pairs(stacks) do
    n = n + 1
    table.sort(list)
    if n <= 14 then add('at (' .. k .. '): ' .. table.concat(list, ' | ')) end
end
add('rounded wall positions: ' .. n)
return table.concat(out, '\n')
