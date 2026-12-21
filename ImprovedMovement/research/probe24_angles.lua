-- Read-only: what the mod's decision sees from the trial origin at slanted headings to the railing (its normal: yaw 260).
local worldAt = dofile(S.repo .. '/ImprovedMovement/Scripts/world.lua')
local vault = dofile(S.repo .. '/ImprovedMovement/Scripts/vault.lua')
local pawn = FindFirstOf('DunePlayerController').Pawn
local me = { speed = 485, radius = 36, jump = 642, gravity = 1715, halfHeight = 92 }
for _, yaw in ipairs({ 215, 230, 245, 260, 275, 290, 305 }) do
    local w = worldAt(pawn, { x = 127614.9, y = 51924.6, z = 7064.0 }, 92, yaw)
    local d = w.front(46, 115, 600)
    local row = {}
    if d then
        for k = 5, 125, 10 do row[#row + 1] = w.top(d + k, 155, 46) and 1 or 0 end
        -- the answer a runner gets on reaching the take-off point
        local back = d - 230
        local from = { x = 127614.9 + math.cos(math.rad(yaw)) * back, y = 51924.6 + math.sin(math.rad(yaw)) * back, z = 7064.0 }
        local found, why = vault.decide(worldAt(pawn, from, 92, yaw), me)
        print(yaw, string.format('face %.0f', d), 'solid every 10 cm past it:', table.concat(row), found and 'VAULT' or why)
    else
        print(yaw, 'nothing')
    end
end
