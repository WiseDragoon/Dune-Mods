-- Research (DevBridge; fixes up the line experiment_footer_line.lua adds: makes it visible; stays until the game restarts), 2026-12-10.
-- After the first experiment's hook adds the collapsed "T  Favorite" line to the footer, this hook (registered later, so it runs after)
-- finds it by its label and sets its visibility to the one the game's own lines have (HitTestInvisible, 3).
--   tools/bridge.sh StorageSorter/research/experiment_footer_line2.lua   then hover items, look at the footer
local LOGFILE = 'Z:/tmp/claude-1000/s/433261165918/scratchpad/footer_experiment2.log'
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
                    local before = tostring(ch:GetVisibility())
                    ch:SetVisibility(3)
                    log('line "Favorite" at ' .. k .. ' of ' .. footer:GetChildrenCount() .. ': vis ' .. before .. ' -> ' .. tostring(ch:GetVisibility()))
                end
            end
        end
    end)
end)
log('hook: ' .. tostring(ok) .. ' ' .. tostring(err))
return 'fix-up installed'
