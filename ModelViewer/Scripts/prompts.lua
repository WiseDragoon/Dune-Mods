-- The viewer's prompt lines, on the game's own interaction prompts, the way the Elevator mod does it (its
-- Scripts/prompts.lua has the measurements): each line is a native interaction class that nothing in the world uses;
-- its per-look objects get our texts, it may show on our consoles (CanActivateInteraction answers true there, and
-- only there), and the viewer acts when one completes on a console of ours. The Elevator mod borrows the same classes
-- for its own pieces; each mod only answers for its own, so both work side by side.
local P = {}

P.CLASSES = {
    next = '/Script/DuneSandbox.PlayShigawireReelInteraction',              -- E
    previous = '/Script/DuneSandbox.StoragePlaceableQuickDepositInteraction', -- F
    save = '/Script/DuneSandbox.EnterTurretSeatInteraction',                -- hold E
    manage = '/Game/Dune/Characters/Player/Interactions/Objects/BP_OpenPlaceableGUISecondaryInteraction.BP_OpenPlaceableGUISecondaryInteraction_C',
}
P.TEXTS = { next = 'Next model', previous = 'Previous model', save = 'Save the path' }

local function call(f)
    local ok, v = pcall(f)
    if ok then return v end
    return nil
end

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

-- The interaction class for a line, or nil. Manage is a Blueprint and may need loading; a missing native class stays
-- missing (not looked up again: a miss costs ~34 ms).
local missing = {}
function P.class(name)
    if missing[name] then return nil end
    local path = P.CLASSES[name]
    local k = StaticFindObject(path)
    if not valid(k) and name == 'manage' then k = call(function() return LoadAsset(path) end) end
    if valid(k) then return k end
    if name ~= 'manage' then missing[name] = true end
    return nil
end

-- o.isOurs(actor) -> true for our consoles; o.onUse(line, actor) runs when the player completes one of our lines on
-- one; o.onLook(actor) runs while the player looks at one (every poll of each line); o.log(text).
-- Returns false (and logs) if a borrowed class is missing: the prompts then stay off.
function P.install(o)
    local slots = {} -- class address -> line name
    for _, name in ipairs({ 'next', 'previous', 'save' }) do
        local k = P.class(name)
        if not k then
            o.log('prompt class missing (' .. P.CLASSES[name] .. '): prompts are off')
            return false
        end
        slots[k:GetAddress()] = name
    end

    local function ours(self)
        local i = call(function() return self:get() end)
        if not valid(i) then return nil end
        local name = slots[call(function() return i:GetClass():GetAddress() end) or 0]
        if not name then return nil end
        local t = call(function() return i:GetTargetActor() end)
        if not (valid(t) and o.isOurs(t)) then return nil end
        return name, i, t
    end

    RegisterHook('/Script/DuneSandbox.Interaction:CanActivateInteraction', function() end, function(self)
        local name, i, t = ours(self)
        if not name then return nil end
        call(function() o.onLook(t) end)
        local text = P.TEXTS[name]
        if call(function() return i.m_DisplayName:ToString() end) ~= text then
            call(function() i.m_DisplayName = FText(text) end)
        end
        return true
    end)

    RegisterHook('/Script/DuneSandbox.Interaction:OnCompleteInteraction', function() end, function(self)
        local name, _, t = ours(self)
        if name then
            local ok, err = pcall(o.onUse, name, t)
            if not ok then o.log('prompt error: ' .. tostring(err)) end
        end
        return nil
    end)
    return true
end

return P
