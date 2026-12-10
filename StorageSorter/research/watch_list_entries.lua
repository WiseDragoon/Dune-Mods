-- Research (DevBridge, READS ONLY, leaves a hook installed until the game restarts), 2026-12-10, for the item "Favorite" feature:
-- does DuneListViewItemWidget:BP_SetItemData fire when a Recycler list entry gets its item (window opened, items added)? Logs the
-- entry's class, the data's class and the item's name, with a sequence number.
--   tools/bridge.sh StorageSorter/research/watch_list_entries.lua     then close and reopen the Recycler window, then read LOGFILE
local LOGFILE = 'Z:/tmp/claude-1000/s/433261165918/scratchpad/list_entries.log'
local seq = 0
local function log(s)
    seq = seq + 1
    local f = io.open(LOGFILE, 'a')
    if f then f:write(string.format('#%d %s\n', seq, s)) f:close() end
end
local function ok(o) if o == nil then return false end local s, v = pcall(function() return o:IsValid() end) return s and v == true end
local function cn(o) local s, v = pcall(function() return o:GetClass():GetFName():ToString() end) return s and v or '?' end
log('-- recorder installed')
local ok1, err = pcall(RegisterHook, '/Script/DuneSandbox.DuneListViewItemWidget:BP_SetItemData', function() end, function(self, item)
    pcall(function()
        local e = self:get()
        local d = item:get()
        local name = ''
        pcall(function() name = d.m_ItemStaticData.Name:ToString() end)
        log('BP_SetItemData entry=' .. (ok(e) and cn(e) or '?') .. ' data=' .. (ok(d) and cn(d) or '?') .. ' name=' .. name)
    end)
end)
return 'hook: ' .. tostring(ok1) .. ' ' .. tostring(err)
