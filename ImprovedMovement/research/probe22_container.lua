-- Read-only: the large chest's cross section along its trial ray (yaw 210 from the origin), and two rays beside it.
local worldAt = dofile(S.repo .. '/ImprovedMovement/Scripts/world.lua')
local pawn = FindFirstOf('DunePlayerController').Pawn
for _, side in ipairs(S.sides or { -30, 0, 30 }) do
    local a = math.rad(300)
    local from = { x = S.origin.x + math.cos(a) * side, y = S.origin.y + math.sin(a) * side, z = S.origin.z }
    local w = worldAt(pawn, from, 92, 210)
    local row = {}
    for d = 300, 600, 10 do
        local h = w.top(d, 155, 46)
        row[#row + 1] = string.format('%d:%s', d, h and string.format('%.0f', h) or '-')
    end
    print('side', side, 'front', w.front(46, 115, 600), table.concat(row, ' '))
end
