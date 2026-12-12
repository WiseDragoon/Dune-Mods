-- Portals research probe 27 (DevBridge, READ-ONLY property reads, nothing called or hooked): which travel volumes, request components and interactables exist in the
-- current world, where they are, and what destination name / reason / dialog type each holds. Shows how the game names the way out of a map (probe 24 saw only the dialogs).
--   tools/bridge.sh Portals/research/probe27_travel_instances.lua
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function text(v)
    if v == nil then return 'nil' end
    if type(v) == 'userdata' then local s = try(function() return v:ToString() end) if type(s) == 'string' then return s end return '<' .. tostring(v) .. '>' end
    return tostring(v)
end
local function where(actor)
    local loc = valid(actor) and try(function() return actor:K2_GetActorLocation() end)
    if loc then return string.format('%.0f %.0f %.0f', loc.X, loc.Y, loc.Z) end
    return '?'
end
local world = try(function() return FindFirstOf('PlayerController'):GetWorld():GetFullName() end)
print('world: ' .. tostring(world))
local total = 0
for _, cls in ipairs({ 'TravelRequestVolume', 'TravelRequestVolumeOvermap', 'TravelRequestVolumeConditional', 'TravelRequestInteractable', 'TravelRequestComponent' }) do
    local list = FindAllOf(cls) or {}
    print(string.format('\n== %s: %d', cls, #list))
    for i, o in ipairs(list) do
        if i > 25 then print('   ...') break end
        if valid(o) then
            total = total + 1
            local owner = cls == 'TravelRequestComponent' and try(function() return o:GetOwner() end) or o
            local line = string.format('   %s at %s', fname(o), where(owner))
            local dn = try(function() return o.DestinationName end)
            if dn ~= nil then line = line .. ' | destination ' .. text(dn) end
            local reason = try(function() return o.m_TravelReason end) or try(function() return o.TravelReason end)
            if reason ~= nil then line = line .. ' | reason "' .. text(reason) .. '"' end
            local dt = try(function() return o.m_TravelDialogType end)
            if dt ~= nil then line = line .. ' | dialog type ' .. text(dt) end
            local sel = try(function() return o.m_bCanSelectDimensionDestination end)
            if sel ~= nil then line = line .. ' | select dimension ' .. tostring(sel) end
            local ret = try(function() return o.m_bReturnToPreviousLocation end)
            if ret ~= nil then line = line .. ' | return to previous ' .. tostring(ret) end
            print(line)
        end
    end
end
return string.format('%d instances read', total)
