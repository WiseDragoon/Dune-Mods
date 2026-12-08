-- Research (DevBridge): removes the hooks of watch_vehicle_service.lua.
for _, h in ipairs(VS_WATCH or {}) do pcall(UnregisterHook, h[1], h[2], h[3]) end
local n = #(VS_WATCH or {})
VS_WATCH = {}
return 'unhooked ' .. n
