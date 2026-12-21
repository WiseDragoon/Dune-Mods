-- Read-only: line traces all round the player at several heights (cm above the feet), grouped by what was hit, so
-- the obstacles just built can be told apart. Prints nearest distance, the yaw range and the heights that hit.
local pawn = FindFirstOf('PlayerController').Pawn
if not valid(pawn) then return 'no pawn' end
local kismet = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
local at = pawn:K2_GetActorLocation()
local feet = at.Z - 92
local none = { R = 0, G = 0, B = 0, A = 0 }
local found = {}
for _, h in ipairs({ 20, 55, 90, 125, 160, 200, 250, 300 }) do
    for yaw = 0, 355, 5 do
        local w = math.rad(yaw)
        local from = { X = at.X, Y = at.Y, Z = feet + h }
        local to = { X = at.X + math.cos(w) * 1500, Y = at.Y + math.sin(w) * 1500, Z = feet + h }
        local hit = {}
        if kismet:LineTraceSingle(pawn, from, to, 0, false, {}, 0, hit, true, none, none, 0) == true then
            local actor = hit.HitObjectHandle.Actor:Get()
            if valid(actor) then
                local comp = hit.Component:Get()
                local mesh = ''
                if valid(comp) and comp:IsA('/Script/Engine.StaticMeshComponent') then
                    local m = comp.StaticMesh
                    if valid(m) then mesh = m:GetFName():ToString() end
                end
                local key = actor:GetClass():GetFName():ToString() .. ' ' .. mesh .. ' #' .. tostring(hit.Item)
                    .. ' @' .. (actor:GetFName():ToString():match('(%d+)$') or '')
                local e = found[key]
                if not e then e = { d = math.huge, hs = {}, yaws = {} } found[key] = e end
                if hit.Distance < e.d then e.d, e.yaw = hit.Distance, yaw end
                e.hs[h] = true
                e.yaws[yaw] = true
            end
        end
    end
end
local list = {}
for k, e in pairs(found) do list[#list + 1] = { k, e } end
table.sort(list, function(a, b) return a[2].d < b[2].d end)
print(string.format('player %.1f %.1f %.1f (feet %.1f)', at.X, at.Y, at.Z, feet))
for _, it in ipairs(list) do
    local k, e = it[1], it[2]
    local hs, n = {}, 0
    for h in pairs(e.hs) do hs[#hs + 1] = h end
    table.sort(hs)
    for _ in pairs(e.yaws) do n = n + 1 end
    print(string.format('d %4.0f  yaw %3d  n %2d  heights %s  %s', e.d, e.yaw, n, table.concat(hs, ','), k))
end
