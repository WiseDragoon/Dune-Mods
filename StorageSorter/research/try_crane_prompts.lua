-- Research (DevBridge), 2026-12-08, WRITES the placed Vehicle Service Cranes' interaction lists: the mod's own G.setPrompts with NO classes (no Use, Manage,
-- quick deposit). Header: local SET = true | false  (false only lists what each crane offers now)
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
if not game.init(N) then return 'init failed' end
local out = {}
for _, c in ipairs(game.cranes()) do
    local comp = c.actor.m_InteractionsComponent
    local list = comp.m_InteractionList
    local names = {}
    for i = 1, list:GetArrayNum() do
        local k = list[i]
        local okG, cls = pcall(function() return k:get() end)
        names[#names + 1] = (okG and cls and cls:IsValid()) and cls:GetFName():ToString() or '?'
    end
    out[#out + 1] = string.format('crane %s: %d interaction(s) now: %s', c.actor:GetFName():ToString(), list:GetArrayNum(), table.concat(names, ', '))
    if SET then
        local ok = game.setPrompts(c.actor, {})
        out[#out + 1] = '  setPrompts({}) -> ' .. tostring(ok) .. ', now ' .. list:GetArrayNum()
    end
end
if #out == 0 then return 'no placed crane found' end
return table.concat(out, '\n')
