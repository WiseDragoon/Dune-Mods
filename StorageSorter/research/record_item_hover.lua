-- Research probe (DevBridge, READS ONLY, leaves hooks installed until the game restarts), 2026-12-10, for the item "Favorite"
-- feature: what the game does when the mouse moves over an item. Logs, with the time:
--   - InfoCardInputHandlerInventoryBase:OnHighlightedGameItemChanged(ItemEntityId): the id (m_Id) and the handler's class and window
--   - InfoCardWidget:UpdateActionWidgets: the info card's footer (the lines under the tooltip), after it is rebuilt
--   - InfoCardWidget:FadeIn
--   tools/bridge.sh StorageSorter/research/record_item_hover.lua    then hover items, then read LOGFILE
local LOGFILE = 'Z:/tmp/claude-1000/s/433261165918/scratchpad/hover.log'
local lines = 0
local function log(s)
    lines = lines + 1
    if lines > 1500 then return end
    local f = io.open(LOGFILE, 'a')
    if f then f:write(string.format('%.3f %s\n', os.clock(), s)) f:close() end
end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function cn(o) local ok, n = pcall(function() return o:GetClass():GetFName():ToString() end) return ok and n or '?' end
local function nm(o) local ok, n = pcall(function() return o:GetFName():ToString() end) return ok and n or '?' end
local function windowOf(o)
    local cur, n = o, 0
    while valid(cur) and n < 10 do
        local c = cn(cur)
        if c:find('^W_') then return c end
        local ok, nx = pcall(function() return cur:GetOuter() end)
        if not ok then break end
        cur, n = nx, n + 1
    end
    return '?'
end
log('-- recorder installed')
local function footer(self)
    local parts = {}
    pcall(function()
        local f = self.m_FooterList
        if not valid(f) then parts[1] = 'no footer' return end
        local n = f:GetChildrenCount()
        for k = 0, n - 1 do
            local ch = f:GetChildAt(k)
            local label = '?'
            pcall(function() label = ch.m_LabelRight:GetText():ToString() end)
            local vis = '?'
            pcall(function() vis = tostring(ch:GetVisibility()) end)
            parts[#parts + 1] = cn(ch) .. ':' .. nm(ch) .. '"' .. label .. '"v' .. vis
        end
    end)
    return table.concat(parts, ' | ')
end
local ok1, e1 = pcall(RegisterHook, '/Script/DuneSandbox.InfoCardInputHandlerInventoryBase:OnHighlightedGameItemChanged', function() end, function(self, id)
    pcall(function()
        local h = self:get()
        local v = id:get()
        local m = '?'
        pcall(function() m = tostring(v.m_Id) end)
        local t = '?'
        pcall(function() t = tostring(v) end)
        log('HIGHLIGHT id=' .. m .. ' value=' .. t .. ' handler=' .. cn(h) .. ' window=' .. windowOf(h))
    end)
end)
log('hook highlight: ' .. tostring(ok1) .. ' ' .. tostring(e1))
local ok2, e2 = pcall(RegisterHook, '/Script/DuneSandbox.InfoCardWidget:UpdateActionWidgets', function() end, function(self)
    pcall(function()
        local c = self:get()
        local vis = '?'
        pcall(function() vis = tostring(c:GetVisibility()) end)
        log('UPDATE_ACTIONS card vis=' .. vis .. ' footer=' .. footer(c))
    end)
end)
log('hook update: ' .. tostring(ok2) .. ' ' .. tostring(e2))
local ok3, e3 = pcall(RegisterHook, '/Script/DuneSandbox.InfoCardWidget:FadeIn', function() end, function(self)
    pcall(function()
        local c = self:get()
        local vis = '?'
        pcall(function() vis = tostring(c:GetVisibility()) end)
        log('FADE_IN card vis=' .. vis .. ' footer=' .. footer(c))
    end)
end)
log('hook fade: ' .. tostring(ok3) .. ' ' .. tostring(e3))
return 'recorder installed; hover items, then read ' .. LOGFILE
