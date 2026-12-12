-- Portals research probe 28 (DevBridge, READ-ONLY property reads): every TravelDestinationComponent (arrival point) and the distinct DestinationName of every TravelRequestVolume
-- in the current world, with counts. Probe 22 listed only 12 of 21 arrival points. Reads name properties only; walks no map or array property.
--   tools/bridge.sh Portals/research/probe28_travel_names.lua
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function text(v) if type(v) == 'userdata' then local s = try(function() return v:ToString() end) if type(s) == 'string' then return s end return '<?>' end return tostring(v) end
print('world: ' .. tostring(try(function() return FindFirstOf('PlayerController'):GetWorld():GetFullName() end)))
local comps = FindAllOf('TravelDestinationComponent') or {}
print(string.format('\n== TravelDestinationComponent (arrival points): %d', #comps))
local rows = {}
for _, c in ipairs(comps) do
    if valid(c) then
        local owner = try(function() return c:GetOwner() end)
        local loc = valid(owner) and try(function() return owner:K2_GetActorLocation() end)
        rows[#rows + 1] = string.format('   %-34s owner %-48s at %s', text(try(function() return c.m_TravelDestinationName end) or '?'), fname(owner),
            loc and string.format('%.0f %.0f %.0f', loc.X, loc.Y, loc.Z) or '?')
    end
end
table.sort(rows)
for _, r in ipairs(rows) do print(r) end
local vols, count, order = FindAllOf('TravelRequestVolume') or {}, {}, {}
for _, v in ipairs(vols) do
    if valid(v) then
        local n = text(try(function() return v.DestinationName end) or '?') .. '  [' .. fname(try(function() return v:GetClass() end)) .. ']'
        if not count[n] then count[n] = 0 order[#order + 1] = n end
        count[n] = count[n] + 1
    end
end
table.sort(order)
print(string.format('\n== TravelRequestVolume destination names (%d volumes)', #vols))
for _, n in ipairs(order) do print(string.format('   %3d x %s', count[n], n)) end
return string.format('%d arrival points, %d volumes', #comps, #vols)
