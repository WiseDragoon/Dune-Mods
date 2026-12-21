-- Read-only: 45 degrees to the railing, from start points 400 cm back from the middle of the trial section.
local worldAt = dofile(S.repo .. '/ImprovedMovement/Scripts/world.lua')
local pawn = FindFirstOf('DunePlayerController').Pawn
for _, case in ipairs({ { 215, 127874.7, 51768.9 }, { 305, 127317.6, 51867.2 } }) do
    local w = worldAt(pawn, { x = case[2], y = case[3], z = 7064.0 }, 92, case[1])
    local d = w.front(46, 115, 600)
    local row = {}
    if d then for k = 5, 125, 10 do local h = w.top(d + k, 155, 46) row[#row + 1] = h and string.format('%.0f', h) or '-' end end
    print(case[1], 'face', d, table.concat(row, ' '))
end
