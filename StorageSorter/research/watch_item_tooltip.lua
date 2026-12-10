-- Research probe (DevBridge, READS ONLY, leaves a loop installed for about 20 minutes or until it has captured 3 tooltips),
-- 2026-12-10, for the item "Favorite" feature: where the game's item tooltip keeps its action lines ("X Drop Item", "Split",
-- "L.Ctrl Compare"): the widget classes, the tree around them, and the item the tooltip shows.
--   tools/bridge.sh StorageSorter/research/watch_item_tooltip.lua     then hover an item in the inventory, then read LOGFILE
-- (a bridge chunk's print() and globals do not outlive the chunk: the loop logs to a file)
local LOGFILE = 'Z:/tmp/claude-1000/s/433261165918/scratchpad/tooltip.log'
local function log(s)
    local f = io.open(LOGFILE, 'a')
    if f then f:write(s, '\n') f:close() end
end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function cn(o) local ok, n = pcall(function() return o:GetClass():GetFName():ToString() end) return ok and n or '?' end
local function nm(o) local ok, n = pcall(function() return o:GetFName():ToString() end) return ok and n or '?' end
local WANT = { ['Drop Item'] = true, ['Split'] = true, ['Compare'] = true }
local CLASSES = { 'W_InputActionView_C', 'W_InputHintWithModifier_C', 'W_PromptButton_C', 'W_InputActionPointerView_C' }
local UserWidget = StaticFindObject('/Script/UMG.UserWidget')
local Panel = StaticFindObject('/Script/UMG.PanelWidget')
local Content = StaticFindObject('/Script/UMG.ContentWidget')
local function is(w, c) local ok, r = pcall(function() return w:IsA(c) end) return ok and r == true end

local function labelOf(w)
    for _, p in ipairs({ 'm_LabelRight', 'm_LabelLeft' }) do
        local ok, t = pcall(function() local x = w[p] if not valid(x) then return nil end return x:GetText():ToString() end)
        if ok and t and t ~= '' then return t end
    end
    return nil
end

local function walk(w, depth, maxDepth, budget)
    if not valid(w) or budget.n <= 0 then return end
    budget.n = budget.n - 1
    local vis = '?'
    pcall(function() vis = tostring(w:GetVisibility()) end)
    local label = ''
    pcall(function() if is(w, StaticFindObject('/Script/UMG.TextBlock')) then label = ' text="' .. w:GetText():ToString() .. '"' end end)
    log(string.rep('  ', depth) .. cn(w) .. ' "' .. nm(w) .. '" vis=' .. vis .. label)
    if depth >= maxDepth then return end
    if is(w, UserWidget) then
        local tree = w.WidgetTree
        if valid(tree) then walk(tree.RootWidget, depth + 1, maxDepth, budget) end
    end
    if is(w, Panel) then
        local count = 0
        pcall(function() count = w:GetChildrenCount() end)
        for i = 0, count - 1 do
            local ok, c = pcall(function() return w:GetChildAt(i) end)
            if ok then walk(c, depth + 1, maxDepth, budget) end
        end
    elseif is(w, Content) then
        local ok, c = pcall(function() return w:GetContent() end)
        if ok then walk(c, depth + 1, maxDepth, budget) end
    end
end

local function classProps(k)
    local c, n = k, 0
    while c and n < 6 do
        local props = {}
        pcall(function() c:ForEachProperty(function(p) props[#props + 1] = p:GetFName():ToString() .. ':' .. p:GetClass():GetFName():ToString() end) end)
        log('  class ' .. c:GetFName():ToString() .. ': ' .. table.concat(props, ', '))
        local nm2 = c:GetFName():ToString()
        if nm2 == 'UserWidget' or nm2 == 'DuneUserWidget' then break end
        local ok, s = pcall(function() return c:GetSuperStruct() end)
        if not ok or not s then break end
        c = s n = n + 1
    end
end

local seen, captured, ticks = {}, 0, 0
log('-- watcher installed ' .. os.date('%H:%M:%S'))
LoopInGameThreadWithDelay(300, function()
    ticks = ticks + 1
    if ticks > 4000 or captured >= 3 then log('-- watcher stopped') return true end
    for _, cls in ipairs(CLASSES) do
        for _, w in ipairs(FindAllOf(cls) or {}) do
            if valid(w) then
                local label = labelOf(w)
                if label and WANT[label] then
                    -- the user widget that owns the line, and the chain above it
                    local chain, o, n, owners = {}, w, 0, {}
                    while valid(o) and n < 14 do
                        chain[#chain + 1] = cn(o) .. ':' .. nm(o)
                        if is(o, UserWidget) and o ~= w then owners[#owners + 1] = o end
                        local ok, nx = pcall(function() return o:GetOuter() end)
                        if not ok then break end
                        o = nx n = n + 1
                    end
                    local key = chain[1] .. (chain[3] or '') .. (chain[4] or '')
                    if not seen[key] then
                        seen[key] = true
                        captured = captured + 1
                        log('== found "' .. label .. '" in ' .. cls .. ' ' .. os.date('%H:%M:%S'))
                        log('chain: ' .. table.concat(chain, ' < '))
                        -- the tree of the first owner that is not a bare hint/prompt class, then of the one above it
                        local shown = 0
                        for _, ow in ipairs(owners) do
                            local c = cn(ow)
                            if not c:find('InputAction') and not c:find('InputHint') and not c:find('PromptButton') and shown < 2 then
                                shown = shown + 1
                                log('-- owner ' .. c .. ' ' .. (pcall(function() return ow:GetFullName() end) and ow:GetFullName() or '?'))
                                classProps(ow:GetClass())
                                walk(ow, 0, 14, { n = 400 })
                            end
                        end
                        log('-- end of capture')
                    end
                end
            end
        end
    end
    return false
end)
return 'watcher installed: hover an item in the inventory (tooltip open), then read ' .. LOGFILE
