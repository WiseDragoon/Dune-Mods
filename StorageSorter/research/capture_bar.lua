-- Research (DevBridge, reads only), 2026-12-06: every live TextInputSearchBarWidget (the game's search box): its class and
-- asset path, where it sits (parents up to its window), its own properties and tree, and the inner text field's.
--   tools/bridge.sh StorageSorter/research/capture_bar.lua
local T = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/research/lib_tree.lua')(valid, fname, full)
local n = 0
for _, w in ipairs(FindAllOf('TextInputSearchBarWidget') or {}) do
    if valid(w) and n < 6 then
        n = n + 1
        print('==== search bar ' .. n .. ': ' .. full(w))
        print('class ' .. full(w:GetClass()))
        print('--- up from it')
        T.up(w, print)
        print('--- its properties (own class and supers)')
        props(w, 'm_')
        print('--- its tree')
        T.walk(w, { depth = 12, max = 150 }, print)
        local field = w.m_TextInputField
        if valid(field) then
            print('--- its m_TextInputField: ' .. full(field))
            props(field, 'm_')
        end
    end
end
return n .. ' search bars'
