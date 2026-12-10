-- Research probe (DevBridge, READS ONLY, leaves a hook and a loop installed until the game restarts), 2026-12-10: how the HUD's
-- red error entry ("No Matching Items", a W_InfoRingErrorNotificationEntry_C) behaves after a Quick Deposit tap: when it shows,
-- its text, visibility, time left, opacity.
--   tools/bridge.sh StorageSorter/research/record_notifications.lua      then tap F on the Terminal, then read LOGFILE
-- (a bridge chunk's print() is not kept after the chunk ends, and its globals neither: the hook and loop log to a file)
local LOGFILE = 'Z:/tmp/claude-1000/s/167208569111/scratchpad/nmprobe.log'
local function log(s)
    local f = io.open(LOGFILE, 'a')
    if f then f:write(s, '\n') f:close() end
end
log('-- recorder installed')
local armedUntil, widgets, last = 0, {}, {}
local function read(w)
    local text, vis, left, opacity = '?', '?', '?', '?'
    pcall(function()
        local tb = w.m_ErrorMessage
        if valid(tb) then text = tb:GetText():ToString() end
    end)
    pcall(function() vis = tostring(w:GetVisibility()) end)
    pcall(function() left = string.format('%.2f', w:GetTimeLeft()) end)
    pcall(function() opacity = string.format('%.2f', w:GetRenderOpacity()) end)
    return text, vis, left, opacity
end
RegisterHook('/Script/DuneSandbox.Interaction:OnCompleteInteraction', function(self)
    pcall(function()
        local i = self:get()
        if i:GetClass():GetFName():ToString():find('StoragePlaceableQuickDeposit') then
            armedUntil = os.clock() + 8
            widgets, last = {}, {}
            for _, w in ipairs(FindAllOf('ErrorMessageNotificationEntryWidget') or {}) do
                if valid(w) then widgets[#widgets + 1] = w end
            end
            log(string.format('t=%.3f tap, %d error entries', os.clock(), #widgets))
        end
    end)
end, function() end)
LoopInGameThreadWithDelay(16, function()
    if os.clock() > armedUntil then return false end
    for n, w in ipairs(widgets) do
        if valid(w) then
            local text, vis, left, opacity = read(w)
            local key = text .. '|' .. vis .. '|' .. left .. '|' .. opacity
            if last[n] ~= key then
                last[n] = key
                log(string.format('t=%.3f entry%d text="%s" vis=%s left=%s opacity=%s', os.clock(), n, text, vis, left, opacity))
            end
        end
    end
    return false
end)
return 'recorder installed: tap F on the Terminal, then read ' .. LOGFILE
