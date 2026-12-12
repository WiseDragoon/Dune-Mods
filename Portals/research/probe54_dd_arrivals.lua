-- Portals research probe 54 (DevBridge, READS ONLY): the arrival points of the map the player is in (TravelDestinationComponent): name, the owner actor (name, class, location)
-- and the component's own world location, plus the player's place. Written 2026-12-12 because the Deep Desert's arrival points were published at 0, 0, 0 (maps.txt).
--   tools/bridge.sh Portals/research/probe54_dd_arrivals.lua
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or 'none' end
local function vec(l) if not l then return '?' end local x = try(function() return l.X end) if type(x) ~= 'number' then return '?' end return string.format('%.0f, %.0f, %.0f', x, l.Y, l.Z) end
local pc = FindFirstOf('PlayerController')
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
local world = valid(pc) and try(function() return pc:GetWorld() end)
print('world: ' .. (valid(world) and try(function() return world:GetFullName() end) or '?'))
print('player: ' .. fname(pawn) .. ' at ' .. vec(valid(pawn) and try(function() return pawn:K2_GetActorLocation() end)))
local n = 0
for _, comp in ipairs(FindAllOf('TravelDestinationComponent') or {}) do
    if valid(comp) and fname(comp):sub(1, 9) ~= 'Default__' then
        n = n + 1
        local owner = try(function() return comp:GetOwner() end)
        print(string.format('%-34s comp %-40s owner %-40s (%s) at %s; component world %s; relative %s', try(function() return comp.m_TravelDestinationName:ToString() end) or '?', fname(comp),
            fname(owner), valid(owner) and fname(try(function() return owner:GetClass() end)) or '?', vec(valid(owner) and try(function() return owner:K2_GetActorLocation() end)),
            vec(try(function() return comp:K2_GetComponentLocation() end)), vec(try(function() return comp.RelativeLocation end))))
    end
end
return n .. ' arrival components'
