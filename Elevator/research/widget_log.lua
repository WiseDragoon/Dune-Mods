-- Research (DevBridge): record the class of every UI widget the game creates (each class once), to find the rename
-- window of General Settings. Runtime only. Install: tools/bridge.sh Elevator/research/widget_log.lua
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/interaction_log.txt'
S.widgetSeen = S.widgetSeen or {}
if not S.widgetHook then
    S.widgetHook = true
    NotifyOnNewObject('/Script/UMG.UserWidget', function(w)
        local ok, cls = pcall(function() return w:GetClass():GetFName():ToString() end)
        if ok and not S.widgetSeen[cls] then
            S.widgetSeen[cls] = true
            local f = io.open(FILE, 'a')
            if f then f:write(os.date('!%H:%M:%S ') .. 'WIDGET ' .. cls .. '\n'); f:close() end
        end
    end)
end
return 'widget logger on'
