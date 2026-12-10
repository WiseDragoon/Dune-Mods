-- Research (DevBridge, READS ONLY, every object valid-guarded), 2026-12-10, for the item "Favorite" feature: which widget is the NPC
-- vendor's window, the one that lists the player's items to sell? Lists every loaded Blueprint widget class whose name mentions vendor,
-- sell, trade, shop, merchant, barter or buy, and, for each, the instances that are VISIBLE now, with their parent class.
--   tools/bridge.sh StorageSorter/research/find_vendor_window.lua      (with the vendor's window OPEN)
local pats = { 'vendor', 'sell', 'trade', 'trading', 'shop', 'merchant', 'barter', 'buy', 'npc' }
local function ok(o) if o == nil then return false end local s, v = pcall(function() return o:IsValid() end) return s and v == true end
local function fname(o) return o:GetFName():ToString() end
local function hit(name)
    local l = name:lower()
    for _, p in ipairs(pats) do if l:find(p, 1, true) then return true end end
    return false
end
local out = {}
for _, c in ipairs(FindObjects(0, 'WidgetBlueprintGeneratedClass', nil, 0, 0, true) or {}) do
    if ok(c) then
        local name = fname(c)
        if name:find('^W_') and hit(name) then
            local super = '?'
            pcall(function() super = fname(c:GetSuperStruct()) end)
            local visible = 0
            for _, w in ipairs(FindAllOf(name) or {}) do
                if ok(w) and (pcall(function() return w:IsVisible() end)) and w:IsVisible() then visible = visible + 1 end
            end
            out[#out + 1] = string.format('%-48s < %-40s visible instances: %d', name, super, visible)
        end
    end
end
table.sort(out)
print(table.concat(out, '\n'))
print('-- ' .. #out .. ' classes')
