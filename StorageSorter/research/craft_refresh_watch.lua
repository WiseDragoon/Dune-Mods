-- Research (DevBridge, passive), 2026-12-03: what does the game call when the player switches a fabricator window's
-- tab (Storage) and back, which refreshes the crafting window's counts (the user found this)? Hooks a few candidate
-- reflected functions and records each call with the time. Changes nothing.
--   tools/bridge.sh StorageSorter/research/craft_refresh_watch.lua         install (once)
--   tools/bridge.sh -e 'return table.concat(S.refreshCalls, "\n")'        read
S.refreshCalls = S.refreshCalls or {}
if S.refreshWatch then return 'already watching' end
local candidates = {
    '/Script/DuneSandbox.DuneTabbedWindowWidget:OnMainNavTabChanged',
    '/Script/DuneSandbox.DuneTabbedWindowWidget:OnTabLoaded',
    '/Script/DuneSandbox.CraftingPanel:OnRecipeSelected',
    '/Script/DuneSandbox.CraftingPanel:UpdateRequiredResourcesSection',
    '/Script/DuneSandbox.CraftingPanel:UpdateTabsIsEnabled',
    '/Script/DuneSandbox.CraftingPanel:OnAvailableChargesChanged',
    '/Script/DuneSandbox.CraftingPanel:RefreshHistoryView',
    '/Script/DuneSandbox.DuneWindowWidget:BP_OnWindowOpened',
    '/Script/UMG.Widget:SetVisibility',
}
local hooked = {}
for _, path in ipairs(candidates) do
    local ok = pcall(RegisterHook, path, function(self, a)
        local who = ''
        pcall(function() who = self:get():GetClass():GetFName():ToString() end)
        if path:find('SetVisibility') and not who:find('Crafting') and not who:find('Fabricator') then return end
        local arg = ''
        pcall(function() local v = a:get() arg = type(v) == 'userdata' and (v.GetFName and v:GetFName():ToString() or tostring(v)) or tostring(v) end)
        table.insert(S.refreshCalls, string.format('%s %s on %s (%s)', os.date('%H:%M:%S'), path:match('[^:]+$'), who, arg))
        if #S.refreshCalls > 60 then table.remove(S.refreshCalls, 1) end
    end)
    hooked[#hooked + 1] = path:match('[^:]+$') .. (ok and '' or ' (FAILED)')
end
S.refreshWatch = true
return 'watching: ' .. table.concat(hooked, ', ')
