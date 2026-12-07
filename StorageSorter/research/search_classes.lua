-- Research (DevBridge, reads only), 2026-12-06: which Blueprint and native widget classes could make a search field
-- for the Storage Terminal's window? Lists every loaded class whose name mentions search, text input, editable text or
-- input field.   tools/bridge.sh StorageSorter/research/search_classes.lua
local pats = { 'search', 'textinput', 'inputfield', 'editabletext', 'textbox', 'filterbar' }
local function hit(name)
    local l = name:lower()
    for _, p in ipairs(pats) do if l:find(p, 1, true) then return true end end
    return false
end
for _, kind in ipairs({ 'WidgetBlueprintGeneratedClass' }) do
    local list = FindObjects(0, kind, nil, 0, 0, true) or {}
    local n = 0
    for _, c in ipairs(list) do
        if valid(c) then
            local name = fname(c)
            if hit(name) then
                local super = '?'
                pcall(function() super = fname(c:GetSuperStruct()) end)
                print(string.format('%-24s %-52s < %s', kind, name, super))
                n = n + 1
            end
        end
    end
    print(string.format('-- %s: %d of %d classes match', kind, n, #list))
end
