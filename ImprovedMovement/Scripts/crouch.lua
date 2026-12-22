-- The crouch key, which the roll and the wall kick use: the keys bound to it, rebound ones included, are read now and
-- then, and each frame says whether one of them has just gone down. env = main.lua's helpers.
local CROUCH = '/Game/Dune/Input/HumanoidMovement/IA_Crouch.IA_Crouch'
local KEYS_S = 5 -- the keys bound to crouch are read this often

return function(env)
    local log, call, find, input = env.log, env.call, env.find, env.input
    local keys, nextKeys, held = {}, 0, false
    local listed -- the keys last logged

    local function bound() -- as IsInputKeyDown takes them
        local sub, action, out, names = input(), find(CROUCH), {}, {}
        if sub and action then
            call(function()
                for _, key in ipairs(sub:QueryKeysMappedToAction(action)) do
                    local name = key:get().KeyName:ToString()
                    out[#out + 1], names[#names + 1] = { KeyName = FName(name) }, name
                end
            end)
        end
        local now = #names > 0 and table.concat(names, ', ') or 'none read, so no roll or wall kick'
        if now ~= listed then
            listed = now
            log('crouch keys: ' .. now)
        end
        return out
    end

    return function(now, pc)
        if now >= nextKeys then
            nextKeys, keys = now + KEYS_S, bound()
        end
        local down = false
        for _, key in ipairs(keys) do
            if pc:IsInputKeyDown(key) == true then down = true break end
        end
        local pressed = down and not held
        held = down
        return pressed
    end
end
