-- Research helper (DevBridge chunks, reads only), 2026-12-06: walk a widget's tree and climb from a widget to its
-- window. Use: local T = dofile('Z:/.../StorageSorter/research/lib_tree.lua')(valid, fname, full)
return function(valid, fname, full)
    local UserWidget = StaticFindObject('/Script/UMG.UserWidget')
    local Panel = StaticFindObject('/Script/UMG.PanelWidget')
    local Content = StaticFindObject('/Script/UMG.ContentWidget')
    local T = {}
    local function is(w, c) local ok, r = pcall(function() return w:IsA(c) end) return ok and r == true end
    local function vis(w)
        local ok, v = pcall(function() return w:GetVisibility() end)
        return ok and tostring(v) or '?'
    end
    local function slotOf(w)
        local ok, s = pcall(function() return w.Slot end)
        return ok and valid(s) and fname(s:GetClass()) or '-'
    end
    function T.line(w, depth)
        return string.rep('  ', depth or 0) .. fname(w:GetClass()) .. ' "' .. fname(w) .. '" vis=' .. vis(w) .. ' slot=' .. slotOf(w)
    end
    -- opts: depth, max, skip (pattern of class names whose children are not listed)
    function T.walk(root, opts, out)
        opts = opts or {}
        local maxDepth, maxNodes, n = opts.depth or 30, opts.max or 3000, 0
        local function go(w, depth)
            if not valid(w) or n >= maxNodes then return end
            n = n + 1
            out(T.line(w, depth))
            if depth >= maxDepth then return end
            local cls = fname(w:GetClass())
            if opts.skip and cls:find(opts.skip) then return end
            if is(w, UserWidget) then
                local tree = w.WidgetTree
                if valid(tree) then go(tree.RootWidget, depth + 1) end
            end
            if is(w, Panel) then
                local count = 0
                pcall(function() count = w:GetChildrenCount() end)
                for i = 0, count - 1 do
                    local ok, child = pcall(function() return w:GetChildAt(i) end)
                    if ok then go(child, depth + 1) end
                end
            elseif is(w, Content) then
                local ok, child = pcall(function() return w:GetContent() end)
                if ok then go(child, depth + 1) end
            end
        end
        go(root, 0)
        out('-- ' .. n .. ' widgets' .. (n >= maxNodes and ' (stopped at the limit)' or ''))
    end
    -- The first widget below root (depth first, through user widgets' trees too) with this name, or nil.
    function T.find(root, name, depth)
        depth = depth or 0
        if not valid(root) or depth > 40 then return nil end
        if fname(root) == name then return root end
        if is(root, UserWidget) then
            local tree = root.WidgetTree
            if valid(tree) then
                local r = T.find(tree.RootWidget, name, depth + 1)
                if r then return r end
            end
        end
        if is(root, Panel) then
            local count = 0
            pcall(function() count = root:GetChildrenCount() end)
            for i = 0, count - 1 do
                local ok, child = pcall(function() return root:GetChildAt(i) end)
                if ok then
                    local r = T.find(child, name, depth + 1)
                    if r then return r end
                end
            end
        elseif is(root, Content) then
            local ok, child = pcall(function() return root:GetContent() end)
            if ok then return T.find(child, name, depth + 1) end
        end
        return nil
    end
    -- From a widget up through its parents and the user widgets owning its trees: one line each.
    function T.up(w, out)
        local cur = w
        for i = 0, 40 do
            out(T.line(cur, i))
            local p = nil
            pcall(function() p = cur:GetParent() end)
            if valid(p) then
                cur = p
            else
                local tree = nil
                pcall(function() tree = cur:GetOuter() end)
                local owner = valid(tree) and tree:GetOuter() or nil
                if valid(owner) and is(owner, UserWidget) then cur = owner else
                    out('  (top: ' .. (valid(owner) and full(owner) or (valid(tree) and full(tree) or '?')) .. ')')
                    return
                end
            end
        end
    end
    return T
end
