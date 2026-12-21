-- Read-only: the railing's cross section along the trial ray (yaw 260 from the origin), through the mod's own
-- world.lua: the top's height every 5 cm, and what the forward sweep sees. S.repo = the repository's Windows path.
local worldAt = dofile(S.repo .. '/ImprovedMovement/Scripts/world.lua')
local pawn = FindFirstOf('DunePlayerController').Pawn
local w = worldAt(pawn, S.origin, 92, 260)
print('front', w.front(46, 115, 600))
local row = {}
for d = 385, 490, 5 do
    local h = w.top(d, 155, 46)
    row[#row + 1] = string.format('%d:%s', d, h and string.format('%.0f', h) or '-')
end
print(table.concat(row, ' '))
