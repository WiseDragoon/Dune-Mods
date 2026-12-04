-- DragBuild research (read-only): angled roofs' bounds and how built ones sit next to each other (in the piece's frame).
local D = 'Z:/home/wisedragoon/Git/dune-mods/DragBuild/Scripts/'
local G = dofile(D .. 'game.lua')
local out = {}
local function add(s) out[#out + 1] = s end
local meshes = {}
for _, row in ipairs({ 'Atreides_Outpost_Roof_Half', 'Atreides_Outpost_Roof_Corner_Half', 'Atreides_Outpost_Roof_Wedge_Bottom_Half' }) do
    local info = G.row(row)
    local mesh = info and info.meshPath and StaticFindObject(info.meshPath)
    if not (mesh and mesh:IsValid()) and info and info.meshPath then local ok, m = pcall(LoadAsset, info.meshPath) if ok then mesh = m end end
    local b = '?'
    if mesh and mesh:IsValid() then
        local box = mesh:GetBoundingBox()
        b = string.format('X %.0f..%.0f, Y %.0f..%.0f, Z %.0f..%.0f', box.Min.X, box.Max.X, box.Min.Y, box.Max.Y, box.Min.Z, box.Max.Z)
        meshes[mesh:GetFName():ToString()] = row
    end
    add(string.format('%s: group %s, mesh %s: %s', row, tostring(info and info.group), tostring(info and info.meshPath and info.meshPath:match('[^.]+$')), b))
end
-- built angled roofs: neighbours with the same yaw, offsets in the piece's own frame (x along its yaw, y across)
local pts = {}
for _, c in ipairs(FindAllOf('DuneInstancedBuildingComponent') or {}) do
    local okM, mn = pcall(function() return c.StaticMesh:GetFName():ToString() end)
    if okM and meshes[mn] == 'Atreides_Outpost_Roof_Half' then
        for i = 0, c:GetInstanceCount() - 1 do
            local t = {}
            if c:GetInstanceTransform(i, t, true) and t.Translation then
                local q = t.Rotation
                pts[#pts + 1] = { x = t.Translation.X, y = t.Translation.Y, z = t.Translation.Z, yaw = math.deg(2 * math.atan(q.Z, q.W)) }
            end
        end
    end
end
add('angled roofs built: ' .. #pts)
local shown = 0
for a = 1, #pts do
    for b = a + 1, #pts do
        local p, q = pts[a], pts[b]
        local dyaw = ((p.yaw - q.yaw + 180) % 360) - 180
        local dx, dy, dz = q.x - p.x, q.y - p.y, q.z - p.z
        local dist = math.sqrt(dx * dx + dy * dy)
        if math.abs(dyaw) < 1 and dist > 100 and dist < 700 and shown < 12 then
            local r = math.rad(p.yaw)
            local along = dx * math.cos(r) + dy * math.sin(r)
            local across = -dx * math.sin(r) + dy * math.cos(r)
            add(string.format('pair yaw %.0f: along its x %.0f, along its y %.0f, up %.0f', p.yaw, along, across, dz))
            shown = shown + 1
        end
    end
end
return table.concat(out, '\n')
