-- Portals research probe 57 (DevBridge, READS ONLY): are the pillars and arcs the player built at a very low height there in the world, and
-- would the old filter of Portals/Scripts/placed.lua (z > -1000) have dropped them? (2026-12-15: arcs would not snap on the low ground.)
--   tools/bridge.sh Portals/research/probe57_low_ground.lua
-- One chunk, no state, no calls on anything not checked with IsValid() first, no pc.Character (null while seated).
local function valid(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local out = {}
local function say(s) out[#out + 1] = s end

local pc = FindFirstOf('DunePlayerController')
local pawn = valid(pc) and try(function() return pc.Pawn end)
if valid(pawn) then
    local l = try(function() return pawn:K2_GetActorLocation() end)
    if l then say(string.format('player at %.1f, %.1f, %.1f', l.X, l.Y, l.Z)) end
else
    say('no pawn')
end

local rows = { WC_PortalPillar = 'pillar', WC_PortalArc = 'arc' }
local total = { pillar = 0, arc = 0 }
local low = { pillar = 0, arc = 0 }      -- at or under -1000: the old filter dropped these
local lowest, highest = {}, {}
local skipped = 0
for _, a in ipairs(try(function() return FindAllOf('BP_BasicTable_Placeable_C') end) or {}) do
    if valid(a) then
        local row = try(function() return a.m_BuildingType.Name:ToString() end)
        local kind = rows[row or '']
        if kind then
            local name = try(function() return a:GetFName():ToString() end) or '?'
            local holo = try(function() return a.m_bIsHologram end)
            local hidden = try(function() return a.bHidden end)
            local dying = try(function() return a.bActorIsBeingDestroyed end)
            local l = try(function() return a:K2_GetActorLocation() end)
            local z = l and try(function() return l.Z end)
            if name:sub(1, 9) == 'Default__' or holo == true or hidden == true or dying == true or type(z) ~= 'number' then
                skipped = skipped + 1
            else
                total[kind] = total[kind] + 1
                if z <= -1000 then low[kind] = low[kind] + 1 end
                if not lowest[kind] or z < lowest[kind] then lowest[kind] = z end
                if not highest[kind] or z > highest[kind] then highest[kind] = z end
            end
        end
    end
end
for _, kind in ipairs({ 'pillar', 'arc' }) do
    say(string.format('%s: %d standing, %d at or under z -1000 (dropped by the old filter); z from %s to %s', kind, total[kind], low[kind],
        lowest[kind] and string.format('%.1f', lowest[kind]) or '-', highest[kind] and string.format('%.1f', highest[kind]) or '-'))
end
say('skipped (default object, hologram, hidden, being destroyed): ' .. skipped)
return table.concat(out, '\n')
