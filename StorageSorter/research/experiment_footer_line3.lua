-- Research (DevBridge; restyles the experiment line, stays until the game restarts), 2026-12-10: after experiment_footer_line.lua adds the
-- "Favorite" line and experiment_footer_line2.lua makes it visible, this hook (registered last, so it runs last) gives it the game's own
-- look: the key as a keycap picture (/Game/Dune/GUI/Textures/Input/PCIcons/T_UI_InputPCT_D, found by the game's lines' brushes),
-- the label on the right (the left one hidden), as in the game's lines (m_LabelPosition 2, switcher index 1).
--   tools/bridge.sh StorageSorter/research/experiment_footer_line3.lua   then hover items, look at the footer
local LOGFILE = 'Z:/tmp/claude-1000/s/433261165918/scratchpad/footer_experiment3.log'
local lines = 0
local function log(s)
    lines = lines + 1
    if lines > 300 then return end
    local f = io.open(LOGFILE, 'a')
    if f then f:write(string.format('%.3f %s\n', os.clock(), s)) f:close() end
end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local TEX = '/Game/Dune/GUI/Textures/Input/PCIcons/T_UI_InputPCT_D.T_UI_InputPCT_D'
local function try(label, f)
    local ok, r = pcall(f)
    if not ok then log('  ' .. label .. ': ERR ' .. tostring(r):sub(1, 160)) end
    return ok and r or nil
end
local done = 0
local ok, err = pcall(RegisterHook, '/Script/DuneSandbox.InfoCardWidget:UpdateActionWidgets', function() end, function(self)
    pcall(function()
        local card = self:get()
        local footer = valid(card) and card.m_FooterList
        if not valid(footer) then return end
        for k = 0, footer:GetChildrenCount() - 1 do
            local ch = footer:GetChildAt(k)
            if valid(ch) then
                local label = ''
                pcall(function() label = ch.m_LabelRight:GetText():ToString() end)
                if label == 'Favorite' then
                    local tex = StaticFindObject(TEX)
                    if not valid(tex) then log('texture missing') return end
                    try('label position', function() ch.m_LabelPosition = 2 end)
                    try('left label hidden', function() ch.m_LabelLeft:SetVisibility(1) end)
                    try('right label shown', function() ch.m_LabelRight:SetVisibility(3) end)
                    try('icon brush', function() ch.m_KeyIcon:SetBrushFromTexture(tex, false) end)
                    try('icon visible', function() ch.m_KeyIcon:SetVisibility(4) end)
                    try('switcher', function() ch.m_KeyVisualSwitcher:SetActiveWidgetIndex(1) end)
                    done = done + 1
                    if done <= 3 then
                        log('styled line ' .. done .. ': switcher=' .. tostring(try('read switcher', function() return ch.m_KeyVisualSwitcher:GetActiveWidgetIndex() end))
                            .. ' labelpos=' .. tostring(try('read pos', function() return ch.m_LabelPosition end)))
                    end
                end
            end
        end
    end)
end)
log('hook: ' .. tostring(ok) .. ' ' .. tostring(err))
return 'restyle installed'
