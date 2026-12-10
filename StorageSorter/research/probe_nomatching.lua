-- Research probe (DevBridge, READS ONLY: lists names, reads no values), 2026-12-10: what raises the game's "No Matching Items"
-- message when the game's own Quick Deposit finds nothing to put in the Terminal or the Dump.
--   tools/bridge.sh StorageSorter/research/probe_nomatching.lua
local out = {}
local function say(s) out[#out + 1] = s end
local function funcs(path, only)
    local k = StaticFindObject(path)
    if not valid(k) then say('== ' .. path .. ': not found') return end
    say('== ' .. path)
    local c = k
    for _ = 1, 5 do
        if not valid(c) then break end
        local level = c:GetFName():ToString()
        if level == 'Object' or level == 'Actor' then break end
        say('  [' .. level .. ']')
        pcall(function()
            c:ForEachProperty(function(p) say('    prop ' .. p:GetFName():ToString() .. ' ' .. p:GetClass():GetFName():ToString()) end)
        end)
        pcall(function()
            c:ForEachFunction(function(f)
                local name = f:GetFName():ToString()
                if not only or name:find(only) then
                    local params = {}
                    pcall(function() f:ForEachProperty(function(p) params[#params + 1] = p:GetFName():ToString() .. ':' .. p:GetClass():GetFName():ToString() end) end)
                    say('    func ' .. name .. '(' .. table.concat(params, ', ') .. ')')
                end
            end)
        end)
        c = c:GetSuperStruct()
    end
end
funcs('/Script/DuneSandbox.InteractionMessageNotificationSubsystem')
funcs('/Script/DuneSandbox.InteractionMessageNotificationData')
funcs('/Script/DuneSandbox.StoragePlaceableQuickDepositInteraction')
funcs('/Script/DuneSandbox.PlaceableActionResponseStorageQuickDeposit')
funcs('/Script/DuneSandbox.DunePlayerController', 'Interaction')
funcs('/Script/DuneSandbox.Interaction')
return table.concat(out, '\n')
