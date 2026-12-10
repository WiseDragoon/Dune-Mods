-- Research (DevBridge; the hook ADDS ONE WIDGET to the item tooltip's footer, nothing else is changed; stays until the game restarts),
-- 2026-12-10, for the item "Favorite" feature: can a "T  Favorite" line be put in the info card's footer (the lines under an item's
-- tooltip: Drop Item, Split, Compare)? After the game rebuilds the footer (InfoCardWidget:UpdateActionWidgets) it
--   1. logs what the game's own lines look like (class, label, key box text, switcher index, which widgets show), once per label;
--   2. makes one more line of the footer's own class (card.m_InputHintClass = W_InputActionView_C), adds it to the footer, and tries
--      to make it read "T" and "Favorite", logging every step.
--   tools/bridge.sh StorageSorter/research/experiment_footer_line.lua   then hover items and look at the footer, then read LOGFILE
local LOGFILE = 'Z:/tmp/claude-1000/s/433261165918/scratchpad/footer_experiment.log'
local lines = 0
local function log(s)
    lines = lines + 1
    if lines > 800 then return end
    local f = io.open(LOGFILE, 'a')
    if f then f:write(string.format('%.3f %s\n', os.clock(), s)) f:close() end
end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function cn(o) local ok, n = pcall(function() return o:GetClass():GetFName():ToString() end) return ok and n or '?' end
local function try(label, f)
    local ok, r = pcall(f)
    log('  ' .. label .. ': ' .. (ok and ('ok ' .. tostring(r)) or ('ERR ' .. tostring(r))))
    return ok and r or nil
end
local describedLabels = {}
local function describe(ch, label)
    if describedLabels[label] then return end
    describedLabels[label] = true
    log('DESCRIBE line "' .. label .. '" ' .. cn(ch))
    try('m_bLegacyMode', function() return ch.m_bLegacyMode end)
    try('m_bIsContextual', function() return ch.m_bIsContextual end)
    try('m_LabelOverride', function() return ch.m_LabelOverride:ToString() end)
    try('m_PreviewOrLegacyLabel', function() return ch.m_PreviewOrLegacyLabel:ToString() end)
    try('m_LegacyInputActionName', function() return ch.m_LegacyInputActionName:ToString() end)
    try('action row', function() return ch.m_InputActionType.RowName:ToString() end)
    try('context row', function() return ch.m_InputContextType.RowName:ToString() end)
    try('m_LabelPosition', function() return ch.m_LabelPosition end)
    try('m_DesiredVisibility', function() return ch.m_DesiredVisibility end)
    for _, p in ipairs({ 'm_LabelLeft', 'm_LabelRight', 'm_RichLabelRight', 'm_KeyName', 'm_KeyNameParent', 'm_KeyIconParent', 'm_KeyIcon',
        'm_KeyIcon2', 'm_KeyVisualSwitcher', 'm_Border', 'm_HoldPromptIcon', 'm_IconOverlay' }) do
        try(p, function()
            local w = ch[p]
            if not valid(w) then return 'nil' end
            local s = cn(w) .. ' vis=' .. tostring(w:GetVisibility())
            pcall(function() s = s .. ' text="' .. w:GetText():ToString() .. '"' end)
            pcall(function() s = s .. ' active=' .. tostring(w:GetActiveWidgetIndex()) end)
            return s
        end)
    end
end
local function labelOf(ch)
    for _, p in ipairs({ 'm_LabelRight', 'm_LabelLeft' }) do
        local ok, t = pcall(function() local x = ch[p] if not valid(x) then return nil end return x:GetText():ToString() end)
        if ok and t and t ~= '' then return t end
    end
    return '?'
end
local lib = StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary')
log('-- experiment installed; library ' .. tostring(valid(lib)))
local ok, err = pcall(RegisterHook, '/Script/DuneSandbox.InfoCardWidget:UpdateActionWidgets', function() end, function(self)
    pcall(function()
        local card = self:get()
        if not valid(card) then return end
        local footer = card.m_FooterList
        if not valid(footer) then return end
        local n = footer:GetChildrenCount()
        for k = 0, n - 1 do
            local ch = footer:GetChildAt(k)
            if valid(ch) and cn(ch) == 'W_InputActionView_C' then describe(ch, labelOf(ch)) end
        end
        if n == 0 then return end
        -- one line of our own
        local cls = card.m_InputHintClass
        local pc = FindFirstOf('PlayerController')
        log('ADD LINE to a footer of ' .. n .. ' lines; class ' .. tostring(valid(cls)) .. ' pc ' .. tostring(valid(pc)))
        local view = try('Create', function() return lib:Create(pc, cls, pc) end)
        if not valid(view) then return end
        local slot = try('AddChildToWrapBox', function() return footer:AddChildToWrapBox(view) end)
        try('SetKeyName', function() view.m_KeyName:SetText(FText('T')) return 'done' end)
        try('SetLabelRight', function() view.m_LabelRight:SetText(FText('Favorite')) return 'done' end)
        try('SetLabelLeft', function() view.m_LabelLeft:SetText(FText('Favorite')) return 'done' end)
        try('label now', function() return labelOf(view) end)
        try('key text now', function() return view.m_KeyName:GetText():ToString() end)
        try('switcher active', function() return view.m_KeyVisualSwitcher:GetActiveWidgetIndex() end)
        try('vis', function() return tostring(view:GetVisibility()) end)
    end)
end)
log('hook: ' .. tostring(ok) .. ' ' .. tostring(err))
return 'experiment installed; hover items and look at the footer, then read ' .. LOGFILE
