-- Research (DevBridge, passive), 2026-12-03: what makes the crafting window's numbers jump when the player switches
-- recipes with the mouse (switching from code showed no jump). Records, for 15 s after it is run: the window's title and
-- wheel every 25 ms, and every call of the panel's selection and hover functions and of UpdateRequiredResourcesSection,
-- in order, with times. Changes nothing.
--   tools/bridge.sh StorageSorter/research/craft_jumps.lua      then switch recipes with the mouse for a few seconds
--   tools/bridge.sh -e 'return table.concat(S.jumps, "\n")'
S.jumps = {}
S.jumpsGen = (S.jumpsGen or 0) + 1
local gen = S.jumpsGen
local t0 = os.clock()
local function add(t)
    if S.jumpsGen ~= gen or os.clock() - t0 > (S.jumpsFor or 15) or #S.jumps > 3000 then return end
    S.jumps[#S.jumps + 1] = string.format('%6.3f %s', os.clock() - t0, t)
end
local function panel()
    for _, x in ipairs(FindAllOf('CraftingPanel') or {}) do if x:IsValid() and x:IsVisible() then return x end end
end
local last
local function snap()
    local p = panel()
    if not p then return end
    local wheel = {}
    pcall(function()
        p.m_RequiredResourcesPanel.m_Slots:ForEach(function(_, e)
            local s = e:get()
            if s:IsValid() and s.m_FilledContainer:IsValid() and s.m_FilledContainer:IsVisible() then
                wheel[#wheel + 1] = s.m_NameText:GetText():ToString():sub(1, 10) .. ' ' .. s.m_ValueText:GetText():ToString()
            end
        end)
    end)
    local title = '?'
    pcall(function() title = p.m_RequiredResourcesPanel.m_Title:GetText():ToString() end)
    local extra = ''
    pcall(function()
        extra = ' || warning ' .. tostring(p.m_RequiredResourcesPanel.m_WarningVisible) .. ', craft '
            .. tostring(p.m_ItemCraftOneButton:GetIsEnabled()) .. ', amount ' .. tostring(p.m_ItemCraftAmountButton:GetIsEnabled())
    end)
    local now = title .. ': ' .. table.concat(wheel, ' | ') .. extra
    if now ~= last then
        add('WHEEL ' .. now)
        last = now
    end
end
if not S.jumpsHooked then
    S.jumpsHooked = true
    for _, f in ipairs({ 'OnRecipeSelected', 'OnRecipeHoverChanged', 'OnRecipeGridItemHoverChanged', 'OnRecipeSelectorHoverChanged',
        'UpdateRequiredResourcesSection', 'UpdateTabsIsEnabled' }) do
        pcall(RegisterHook, '/Script/DuneSandbox.CraftingPanel:' .. f, function(_, a, b)
            local v = ''
            pcall(function() local x = a:get() v = type(x) == 'userdata' and (pcall(function() return x.RecipeId.Name:ToString() end) and x.RecipeId.Name:ToString() or tostring(x)) or tostring(x) end)
            if S.jumpsRecord then S.jumpsRecord('call ' .. f .. '(' .. v .. ')') end
        end, function()
            if S.jumpsSnap then S.jumpsSnap() end
        end)
    end
end
S.jumpsRecord, S.jumpsSnap = add, snap
LoopInGameThreadWithDelay(25, function()
    if S.jumpsGen ~= gen or os.clock() - t0 > (S.jumpsFor or 15) then return end
    snap()
end)
snap()
return 'recording for 15 s'
