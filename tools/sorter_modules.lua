-- Storage Sorter's own modules, loaded from a checkout of the repository into a DevBridge chunk, so a check reads the game with
-- the mod's code instead of a second copy of it:
--   local req = assert(loadfile(ROOT .. 'tools/sorter_modules.lua'))(ROOT)   -- ROOT: the checkout, as the game sees it (Z:/...)
--   local N, G = req('native'), req('game')
--   local ready, why = G.init(N)
local ROOT = ...
local cache, env = {}, setmetatable({}, { __index = _G })
local function req(name)
    -- the native helper's Lua side is WiseCore's, shared by every mod (shared/native.lua); the rest is the Sorter's own
    local file = name == 'native' and ROOT .. 'shared/native.lua' or ROOT .. 'StorageSorter/Scripts/' .. name .. '.lua'
    if cache[name] == nil then cache[name] = assert(loadfile(file, 't', env))() or true end
    return cache[name]
end
env.require = req
return req
