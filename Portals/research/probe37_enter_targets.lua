-- Portals research probe 37 (DevBridge, READ-ONLY): after probe 36, what do the live EnterVehicleInteraction objects point at, what is the player's interaction component
-- doing, and what interaction classes does each vehicle list for its prompt. Calls only the plain getters GetTargetActor / GetInstigator / IsInteractionInProgress.
--   tools/bridge.sh Portals/research/probe37_enter_targets.lua
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function cname(o) return valid(o) and try(function() return o:GetClass():GetFName():ToString() end) or '?' end
local function where(o)
    local l = valid(o) and try(function() return o:K2_GetActorLocation() end)
    if not l then return 'no place' end
    return string.format('%.0f, %.0f, %.0f', l.X, l.Y, l.Z)
end
local live = FindAllOf('EnterVehicleInteraction') or {}
print(string.format('== %d live EnterVehicleInteraction objects', #live))
for i, o in ipairs(live) do
    if valid(o) then
        local target = try(function() return o:GetTargetActor() end)
        local who = try(function() return o:GetInstigator() end)
        print(string.format('[%d] %s: target %s (%s) at %s; instigator %s; in progress %s; seated characters of the target: %s', i, fname(o), fname(target), cname(target), where(target), fname(who),
            tostring(try(function() return o:IsInteractionInProgress() end)), valid(target) and tostring(try(function() return #target:GetSeatedCharacters() end)) or '?'))
    end
end
print('\n== the player\'s interaction component')
for _, c in ipairs(FindAllOf('PlayerInteractionComponent') or {}) do
    if valid(c) then
        local owner = try(function() return c:GetOwner() end)
        local function count(name) local a = try(function() return c[name] end) return a and try(function() return a:GetArrayNum() end) or '?' end
        print(string.format('%s (owner %s): in progress %s; best %s; client %s; wheel %s', fname(c), fname(owner), fname(try(function() return c.m_InteractionInProgress end)),
            tostring(count('m_BestInteractions')), tostring(count('m_ClientInteractions')), tostring(count('m_InteractionWheelInteractions'))))
    end
end
print('\n== vehicles and the interaction classes their prompt lists')
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if valid(v) and (fname(v):sub(1, 9) ~= 'Default__') then
        local comp = try(function() return v.m_InteractionsComponent end)
        local list = valid(comp) and try(function() return comp.m_InteractionList end)
        local names = {}
        local n = list and try(function() return list:GetArrayNum() end) or 0
        for k = 1, n do
            local e = try(function() return list[k]:get() end) or try(function() return list[k] end)
            names[#names + 1] = valid(e) and fname(e) or '?'
        end
        print(string.format('%s (%s) at %s; seated %s; prompt: %s', fname(v), cname(v), where(v), tostring(try(function() return #v:GetSeatedCharacters() end)), table.concat(names, ', ')))
    end
end
return 'done'
