-- Research (DevBridge, reads only), 2026-12-06: dump a widget's tree (class, name, visibility), following panels'
-- children, content widgets' content and user widgets' own trees. Which widget: S.tree = { class = 'W_PlaceableWindowMenu_C'
-- (the first live instance), depth = 14, max = 500, grep = 'pattern' (only print the matching lines and their depth) }.
--   tools/bridge.sh StorageSorter/research/widget_tree.lua
local cfg = S.tree or {}
local root = FindFirstOf(cfg.class or 'W_PlaceableWindowMenu_C')
if not valid(root) then return 'no live ' .. (cfg.class or 'W_PlaceableWindowMenu_C') end
local UserWidget = StaticFindObject('/Script/UMG.UserWidget')
local Panel = StaticFindObject('/Script/UMG.PanelWidget')
local Content = StaticFindObject('/Script/UMG.ContentWidget')
local maxDepth, maxNodes, n = cfg.depth or 14, cfg.max or 500, 0
local function is(w, c) local ok, r = pcall(function() return w:IsA(c) end) return ok and r == true end
local function vis(w)
    local ok, v = pcall(function() return w:GetVisibility() end)
    return ok and tostring(v) or '?'
end
local function walk(w, depth)
    if not valid(w) or n >= maxNodes then return end
    n = n + 1
    local cls, name = fname(w:GetClass()), fname(w)
    local line = string.rep('  ', depth) .. cls .. ' "' .. name .. '" vis=' .. vis(w)
    if not cfg.grep or (cls .. name):lower():find(cfg.grep:lower(), 1, true) then print(line) end
    if depth >= maxDepth then return end
    if is(w, UserWidget) then
        local tree = w.WidgetTree
        if valid(tree) then walk(tree.RootWidget, depth + 1) end
    end
    if is(w, Panel) then
        local count = 0
        pcall(function() count = w:GetChildrenCount() end)
        for i = 0, count - 1 do
            local ok, child = pcall(function() return w:GetChildAt(i) end)
            if ok then walk(child, depth + 1) end
        end
    elseif is(w, Content) then
        local ok, child = pcall(function() return w:GetContent() end)
        if ok then walk(child, depth + 1) end
    end
end
print('root', full(root))
walk(root, 0)
print('-- ' .. n .. ' widgets' .. (n >= maxNodes and ' (stopped at the limit)' or ''))
