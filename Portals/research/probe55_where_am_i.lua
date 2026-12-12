-- Portals research probe 55 (DevBridge, READS ONLY): the world the player is in, the player's place, and every claim totem (BP_Totem_C: name, place, owner entity) so a
-- player lost far from base can be put back. 2026-12-12.
--   tools/bridge.sh Portals/research/probe55_where_am_i.lua
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function vec(l) if not l then return '?' end local x = try(function() return l.X end) if type(x) ~= 'number' then return '?' end return string.format('%.0f, %.0f, %.0f', x, l.Y, l.Z) end
local pc = FindFirstOf('PlayerController')
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
local world = valid(pc) and try(function() return pc:GetWorld() end)
print('world: ' .. (valid(world) and try(function() return world:GetFullName() end) or '?'))
print('player: ' .. (valid(pawn) and try(function() return pawn:GetFName():ToString() end) or '?') .. ' at ' .. vec(valid(pawn) and try(function() return pawn:K2_GetActorLocation() end)))
local n = 0
for _, t in ipairs(FindAllOf('BP_Totem_C') or {}) do
    if valid(t) then
        n = n + 1
        local name = try(function() return t:GetFName():ToString() end) or '?'
        if name:sub(1, 9) ~= 'Default__' then
            print(string.format('totem %-28s at %s  owner %s', name, vec(try(function() return t:K2_GetActorLocation() end)), tostring(try(function() return t.m_TotemOwnerEntityId.m_Id end) or try(function() return t.EntityId.m_Id end) or '?')))
        end
    end
end
return n .. ' totems listed'
