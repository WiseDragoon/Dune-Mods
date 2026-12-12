-- Portals research probe 34 (DevBridge, SEARCH ONLY: nothing is called): which game functions put a player into a vehicle's seat, and which pick up a harness load. Lists the functions
-- (flags and parameters) of the classes whose name has Vehicle / Ornithopter / Seat / Harness / Cable / Mount / PlayerCharacter, when the function name has one of the words below.
--   tools/bridge.sh Portals/research/probe34_seat_harness_search.lua
local CLASS_WORDS = { 'vehicle', 'ornithopter', 'seat', 'harness', 'cable', 'mount', 'playercharacter', 'interactable' }
local FN_WORDS = { 'seat', 'mount', 'embark', 'enter', 'board', 'driver', 'pilot', 'possess', 'occupy', 'getin', 'getout', 'exit', 'harness', 'attach', 'detach', 'carry', 'grab', 'pickup', 'passenger', 'ride' }
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local hits, classes = {}, 0
for _, c in ipairs(FindObjects(0, 'Class', nil, 0, 0, true) or {}) do
    if valid(c) then
        local full = try(function() return c:GetFullName() end) or ''
        if full:find('/Script/DuneSandbox.', 1, true) or full:find('/Game/', 1, true) then
            local cn = fname(c)
            local lowc = cn:lower()
            local want = false
            for _, w in ipairs(CLASS_WORDS) do if lowc:find(w, 1, true) then want = true break end end
            if want and not cn:find('Widget', 1, true) and not cn:find('Cheat', 1, true) then
                classes = classes + 1
                pcall(function()
                    c:ForEachFunction(function(f)
                        local low = fname(f):lower()
                        for _, w in ipairs(FN_WORDS) do
                            if low:find(w, 1, true) then
                                local params = {}
                                pcall(function() f:ForEachProperty(function(p) params[#params + 1] = fname(p) end) end)
                                hits[#hits + 1] = string.format('%-44s %-44s 0x%08X (%s)', cn, fname(f), tonumber(try(function() return f:GetFunctionFlags() end)) or 0, table.concat(params, ', '))
                                break
                            end
                        end
                    end)
                end)
            end
        end
    end
end
table.sort(hits)
local seen = {}
for _, h in ipairs(hits) do if not seen[h] then seen[h] = true print(h) end end
return string.format('%d classes scanned, %d functions', classes, #hits)
