-- Read-only: is the head-on approach to the large chest (along its own face normal, yaw 170) clear, and what is there?
local worldAt = dofile(S.repo .. '/ImprovedMovement/Scripts/world.lua')
local pawn = FindFirstOf('DunePlayerController').Pawn
local w = worldAt(pawn, { x = 127560.9, y = 51619.8, z = 7064.0 }, 92, 170)
print('front low', w.front(46, 115, 600), 'front high', w.front(120, 250, 600))
local row = {}
for d = 150, 600, 25 do
    local h = w.top(d, 155, 46)
    row[#row + 1] = string.format('%d:%s', d, h and string.format('%.0f', h) or '-')
end
print(table.concat(row, ' '))
