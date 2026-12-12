-- Portals research probe 24 (DevBridge): OBSERVES the game's own travel functions, calls nothing. Registers a pre-hook on each travel function that exists and logs its name,
-- the object it ran on and the plain values of its arguments (numbers, booleans, strings, names, object names; structs and arrays only as a type word) to the game log
-- ("[TravelWatch]") and to Mods/DevBridge/bridge/travel_watch.txt (written and flushed at every line, so a crash leaves the trail). The user then travels normally,
-- e.g. Hagga Basin -> Overland -> Polar Cap, and the lines show which functions the game itself runs, in which order, with which names. Run once per game start.
--   tools/bridge.sh Portals/research/probe24_travel_watch.lua
-- Written after the 2026-12-12 crash of a CALL to DuneTravelApi:CanTravelToDestination (memory: travel-api-call-crash): nothing here calls a game function but IsValid, GetFName
-- and ToString on values the game hands to the hook.
-- the game runs under Proton: the Windows-side path of the bridge folder, the same form DevBridge itself logs (Z:/home/...)
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/travel_watch.txt'

local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end

local function note(text)
    local line = string.format('[TravelWatch] %s t=%.1f %s', os.date('%H:%M:%S'), os.clock(), text)
    print(line .. '\n')
    local f = io.open(FILE, 'a')
    if f then f:write(line, '\n') f:flush() f:close() end
end

local function describe(param)
    local ok, v = pcall(function() return param:get() end)
    if not ok then return '(unreadable)' end
    local t = type(v)
    if t == 'number' or t == 'boolean' or t == 'string' then return tostring(v) end
    if t == 'userdata' then
        if valid(v) then return 'object ' .. fname(v) end
        local s = try(function() return v:ToString() end)
        if type(s) == 'string' then return 'text "' .. s .. '"' end
        return 'struct or array'
    end
    return t
end

local FUNCTIONS = {
    -- the engine's own travel
    '/Script/Engine.PlayerController:ClientTravel', '/Script/Engine.PlayerController:ClientTravelInternal', '/Script/Engine.PlayerController:LocalTravel',
    -- the player controller's travel dialogs and replies
    '/Script/DuneSandbox.DunePlayerControllerBase:ClientBeginTravel', '/Script/DuneSandbox.DunePlayerControllerBase:ClientRequestTravelDialog',
    '/Script/DuneSandbox.DunePlayerControllerBase:ClientShowTravelDimensionSelectionDialog', '/Script/DuneSandbox.DunePlayerControllerBase:ClientShowTravelQueueDialog',
    '/Script/DuneSandbox.DunePlayerControllerBase:ClientShowTravelFailedDialog', '/Script/DuneSandbox.DunePlayerControllerBase:ClientShowTravelRequirementsFailedDialog',
    '/Script/DuneSandbox.DunePlayerControllerBase:ClientNotifyTravelGranted', '/Script/DuneSandbox.DunePlayerControllerBase:ClientNotifyTravelGrantConfirmed',
    '/Script/DuneSandbox.DunePlayerControllerBase:ClientNotifyTravelCanceled', '/Script/DuneSandbox.DunePlayerControllerBase:ClientNotifyTravelQueueUpdated',
    '/Script/DuneSandbox.DunePlayerControllerBase:ServerOnRequestTravelDialogClosed', '/Script/DuneSandbox.DunePlayerControllerBase:ServerOnTravelQueueDialogClosed',
    '/Script/DuneSandbox.DunePlayerControllerBase:ServerOnTravelRequestDimensionSelected', '/Script/DuneSandbox.DunePlayerControllerBase:ServerRequestTravelToFriend',
    '/Script/DuneSandbox.DunePlayerControllerBase:ServerRequestTravelToHomeDimension', '/Script/DuneSandbox.DunePlayerControllerBase:InterruptTravel',
    '/Script/DuneSandbox.DunePlayerControllerBase:PauseClientTravel', '/Script/DuneSandbox.DunePlayerControllerBase:ResumeClientTravel',
    '/Script/DuneSandbox.DunePlayerControllerBase:ServerHandleOnClientTravelFailure',
    -- the game's travel API and the systems behind it (hooked, never called)
    '/Script/DuneSandbox.DuneTravelApi:RequestTravelByDestination', '/Script/DuneSandbox.DuneTravelApi:RequestTravelToHomeDimension',
    '/Script/DuneSandbox.DuneTravelApi:RequestTravelToReturnInfo', '/Script/DuneSandbox.DuneTravelApi:RequestTravelToFriend', '/Script/DuneSandbox.DuneTravelApi:CanTravelToDestination',
    '/Script/DuneSandbox.JourneySubsystem:OnTravelRequestResult', '/Script/DuneSandbox.TravelDestinationS2SComponent:ServerReserveTravelDestinationSlot',
    '/Script/DuneSandbox.DuneGameInstance:ShowTravelErrorMessage',
    -- the Overland map's small vehicle
    '/Script/DuneSandbox.OvermapPawn:ServerTravelToLocation', '/Script/DuneSandbox.OvermapPawn:TravelToLocation', '/Script/DuneSandbox.OvermapPawn:OnAttemptingTravelWhileLanded',
    '/Script/DuneSandbox.OvermapPawn:ServerOnAttemptingTravelWhileLanded',
    -- added 2026-12-12 for the flyer test: what the game does with a vehicle and its passengers when a travel starts, and what it checks first
    '/Script/DuneSandbox.VehicleTravelComponent:ServerInviteToTravel', '/Script/DuneSandbox.VehicleTravelComponent:ServerPrepareTravel',
    '/Script/DuneSandbox.VehicleTravelComponent:ServerReplyInviteToTravel', '/Script/DuneSandbox.VehicleTravelComponent:ServerTerminateTravelInvites',
    '/Script/DuneSandbox.VehicleTravelComponent:ClientRequestJoinTravelDialog', '/Script/DuneSandbox.VehicleTravelComponent:ClientTravelInviteEnded',
    '/Script/DuneSandbox.TravelRequestComponent:TryStartTravelRequest', '/Script/DuneSandbox.TravelFunctionLibrary:CheckTravelRequirements',
}

-- a function that fires every frame (the Overland pawn's steering) is logged for its first calls only, then once per 100 calls
local counts = {}
local FIRST = 6
_G.__travelWatch = _G.__travelWatch or {}
local installed, missing, failed = 0, {}, {}
for _, path in ipairs(FUNCTIONS) do
    if _G.__travelWatch[path] then
        installed = installed + 1
    else
        local object = try(function() return StaticFindObject(path) end)
        if not valid(object) then
            missing[#missing + 1] = path:match(':(.+)$') or path
        else
            local short = path:match('%.([^.]+:[^:]+)$') or path
            local ok, err = pcall(function()
                RegisterHook(path, function(self, ...)
                    counts[short] = (counts[short] or 0) + 1
                    local n = counts[short]
                    if n > FIRST and n % 100 ~= 0 then return end
                    local args = {}
                    for i, p in ipairs({ ... }) do args[#args + 1] = describe(p) end
                    note(string.format('%s%s on %s (%s)', short, n > FIRST and (' [call ' .. n .. ']') or '', fname(try(function() return self:get() end)), table.concat(args, ', ')))
                end)
            end)
            if ok then _G.__travelWatch[path] = true installed = installed + 1 else failed[#failed + 1] = short .. ': ' .. tostring(err) end
        end
    end
end
note(string.format('watching %d travel functions; not found: %s; hook failed: %s', installed, #missing > 0 and table.concat(missing, ', ') or 'none',
    #failed > 0 and table.concat(failed, ' | ') or 'none'))
return string.format('watching %d of %d travel functions (%d not in this build, %d failed); log: %s', installed, #FUNCTIONS, #missing, #failed, FILE)
