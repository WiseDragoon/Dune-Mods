-- Research probe (DevBridge, READS ONLY, leaves a 150 ms loop installed for ~15 minutes), 2026-12-11, for the item "Favorite" feature:
-- the favorite line's key sometimes shows as plain text "[Y]" and sometimes as another key's picture. Logs, whenever the item
-- tooltip's footer changes, every line in it: widget address, label, active key switcher index, the two key pictures' visibility and
-- the texture each one holds, the key text.   tools/bridge.sh StorageSorter/research/watch_footer_keys.lua   then hover items, read LOGFILE
local LOGFILE = 'Z:/tmp/claude-1000/s/433261165918/scratchpad/footer_keys.log'
local function log(s) local f = io.open(LOGFILE, 'a') if f then f:write(s, '\n') f:close() end end
local function valid(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end return nil end
local function texName(img)
    local r = try(function() return img.Brush.ResourceObject end)
    if valid(r) then return try(function() return r:GetFName():ToString() end) or '?' end
    return 'nil'
end
local function line(v)
    local label = try(function() return v.m_LabelRight:GetText():ToString() end) or '?'
    local keyName = try(function() return v.m_KeyName:GetText():ToString() end) or '?'
    return string.format('addr=%X label=%q switcher=%s icon(vis=%s tex=%s) icon2(vis=%s tex=%s) keyName=%q vis=%s',
        try(function() return v:GetAddress() end) or 0, label, tostring(try(function() return v.m_KeyVisualSwitcher:GetActiveWidgetIndex() end)),
        tostring(try(function() return v.m_KeyIcon:GetVisibility() end)), texName(v.m_KeyIcon),
        tostring(try(function() return v.m_KeyIcon2:GetVisibility() end)), texName(v.m_KeyIcon2), keyName,
        tostring(try(function() return v:GetVisibility() end)))
end
local last, ticks, LIMIT = '', 0, 6000
log('--- watcher installed')
LoopInGameThreadWithDelay(150, function()
    ticks = ticks + 1
    if ticks > LIMIT then return true end
    local card = FindFirstOf('W_InfoCard_C')
    if not valid(card) then return false end
    local footer = try(function() return card.m_FooterList end)
    if not valid(footer) then return false end
    local shown = try(function() return card:IsVisible() end)
    local out = { 'card visible=' .. tostring(shown) }
    for i = 0, (try(function() return footer:GetChildrenCount() end) or 0) - 1 do
        local c = try(function() return footer:GetChildAt(i) end)
        if valid(c) then out[#out + 1] = '  [' .. i .. '] ' .. (try(function() return c:GetClass():GetFName():ToString() end) or '?') .. ' ' .. line(c) end
    end
    local snap = table.concat(out, '\n')
    if snap ~= last then last = snap log(os.date('!%H:%M:%S') .. ' ' .. snap) end
    return false
end)
return 'watcher installed'
