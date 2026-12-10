-- Research probe (DevBridge, READS ONLY, leaves a loop installed for about 25 minutes), 2026-12-10, for the item "Favorite" feature:
-- logs every widget CLASS that appears after the install (the game builds some windows and tooltips on first use), with the first
-- object's full name and its visibility, to find the item tooltip and the Recycler / vendor windows.
--   tools/bridge.sh StorageSorter/research/watch_new_widgets.lua     then open the thing in game, then read LOGFILE
local LOGFILE = 'Z:/tmp/claude-1000/s/433261165918/scratchpad/newwidgets.log'
local function log(s) local f = io.open(LOGFILE, 'a') if f then f:write(s, '\n') f:close() end end
local function valid(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local known, ticks = {}, 0
local function scan(report)
    for _, w in ipairs(FindAllOf('UserWidget') or {}) do
        if valid(w) then
            local ok, name = pcall(function() return w:GetClass():GetFName():ToString() end)
            if ok and name and not known[name] then
                known[name] = true
                if report then
                    local full, vis = '?', '?'
                    pcall(function() full = w:GetFullName() end)
                    pcall(function() vis = tostring(w:IsVisible()) end)
                    log(os.date('%H:%M:%S') .. ' NEW CLASS ' .. name .. ' visible=' .. vis .. ' ' .. full)
                end
            end
        end
    end
end
scan(false)
log('-- new-widget watcher installed ' .. os.date('%H:%M:%S'))
LoopInGameThreadWithDelay(400, function()
    ticks = ticks + 1
    if ticks > 3750 then log('-- new-widget watcher stopped') return true end
    scan(true)
    return false
end)
return 'new-widget watcher installed'
