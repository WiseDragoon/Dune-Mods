-- The elevator's prompts, on the game's own interaction prompts ("E Use / F Manage"). Each prompt line is an
-- interaction class. The elevator borrows four native interactions that nothing in the world uses: their per-look
-- objects get our texts, they may show on our pieces (CanActivateInteraction answers true there, and only there), and
-- the elevator acts when one completes on a piece of ours.
--
-- Measured in game on 2026-11-27 (DevBridge, research/chair_experiment*.lua):
--   - Looking at an object makes one interaction object per line (owned by the player, its target the object) and
--     polls CanActivateInteraction about 10 times a second. Class-default texts do not reach those objects; texts set
--     on the objects do.
--   - PetAnimal and PlayShigawireReel (E, "InteractRelease") and the native StoragePlaceableQuickDeposit (F tap,
--     "InteractHoldQuickDeposit"; chests use a Blueprint copy) show and complete on our pieces with no visible effect
--     of their own. PetAnimal is hidden by its own check until CanActivate is forced.
--   - EnterTurretSeat (hold E, "InteractHold") is the native class of a vehicle's turret seat; vehicles use Blueprint
--     copies, so nothing in the world lists it. It is optional: without it the tile line is left out.
--   - BP_OpenPlaceableGUISecondaryInteraction_C is the game's Manage (hold F): General Settings, with the rename box.
--   - A line's key is its input context, a row of /Game/Dune/Input/Interactions/DT_IMC_Interactions (E and F
--     variants only). A line whose context is not one of them is not shown at all, so no line can show a number key.
--     Texts with line breaks show as several lines, in a line or in the title.
-- UE4SS writes a post-hook's returned value into a native function's result (LuaMod.cpp, process_return_value).
local P = {}

P.CLASSES = {
    call = '/Script/DuneSandbox.PetAnimalInteraction',
    up = '/Script/DuneSandbox.PlayShigawireReelInteraction',
    down = '/Script/DuneSandbox.StoragePlaceableQuickDepositInteraction',
    tiles = '/Script/DuneSandbox.EnterTurretSeatInteraction',
    manage = '/Game/Dune/Characters/Player/Interactions/Objects/BP_OpenPlaceableGUISecondaryInteraction.BP_OpenPlaceableGUISecondaryInteraction_C',
}
P.TEXTS = { call = 'Call the elevator', up = 'Up', down = 'Down', tiles = 'Change tiles' }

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

-- The interaction class for a line ('call', 'up', 'down', 'tiles', 'manage'), looked up each time it is needed (a
-- hit is cheap; Manage is a Blueprint and may need loading). nil if missing. Native classes never come or go, so one
-- that is missing is not looked up again (a miss costs ~34 ms).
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

-- o.isOurs(actor) -> true for our pieces; o.onUse(line, actor) runs when the player completes one of our lines on
-- one; o.textFor(line, actor) -> the line's text there, or nil for the usual one (P.TEXTS); o.onLook(actor) runs
-- while the player looks at one of our pieces (every poll of each of its lines); o.log(text).
-- Returns false (and logs) if a borrowed class the elevator needs is missing: the prompts then stay off.
function P.install(o)
    local isOurs, onUse, log, textFor, onLook = o.isOurs, o.onUse, o.log, o.textFor, o.onLook
    local slots = {} -- class address -> line name (native classes: permanent, so their addresses are too)
    for _, name in ipairs({ 'call', 'up', 'down', 'tiles' }) do
        local k = P.class(name)
        if k then
            slots[k:GetAddress()] = name
        elseif name == 'tiles' then
            log('prompt class missing (' .. P.CLASSES[name] .. '): no Change tiles line')
        else
            log('prompt class missing (' .. P.CLASSES[name] .. '): prompts are off')
            return false
        end
    end

    -- name, interaction, target when `self` is one of our lines on one of our pieces; nil otherwise (fast for the
    -- game's own interactions: one class-address lookup).
    local function ours(self)
        local i = call(function() return self:get() end)
        if not valid(i) then return nil end
        local name = slots[call(function() return i:GetClass():GetAddress() end) or 0]
        if not name then return nil end
        local t = call(function() return i:GetTargetActor() end)
        if not (valid(t) and isOurs(t)) then return nil end
        return name, i, t
    end

    RegisterHook('/Script/DuneSandbox.Interaction:CanActivateInteraction', function() end, function(self)
        local name, i, t = ours(self)
        if not name then return nil end
        if onLook then call(function() onLook(t) end) end
        local text = textFor and call(function() return textFor(name, t) end) or P.TEXTS[name]
        if call(function() return i.m_DisplayName:ToString() end) ~= text then
            call(function() i.m_DisplayName = FText(text) end)
        end
        return true
    end)

    RegisterHook('/Script/DuneSandbox.Interaction:OnCompleteInteraction', function() end, function(self)
        local name, _, t = ours(self)
        if name then
            local ok, err = pcall(onUse, name, t)
            if not ok then log('prompt error: ' .. tostring(err)) end
        end
        return nil
    end)
    return true
end

return P
