-- Portals research probe 32 (DevBridge): THE REAL REQUEST. Calls DuneTravelApi:RequestTravelByDestination through WiseCore's NativeCall, once, for the destination named
-- below, the way an edge zone asks for it (reason "TravelDestinationVolume", dialog type 0), with both callbacks unbound (a zero-filled delegate), dimension 0, no return
-- info. The user approved exactly this call on 2026-12-12, on foot, game saved. The game should answer with its own travel dialog (ClientRequestTravelDialog); the user
-- accepts or declines. Refuses unless the pawn is the player's character (not a vehicle). A line is appended to travel_watch.txt before the call (flushed).
--   tools/bridge.sh Portals/research/probe32_request_travel.lua
local DESTINATION = 'Overland_to_Survival1_E1'
local REASON = 'TravelDestinationVolume'
local ROOT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/Portals'
local TRAIL = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/travel_watch.txt'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function trail(text)
    local f = io.open(TRAIL, 'a')
    if f then f:write(string.format('[Probe32] %s %s\n', os.date('%H:%M:%S'), text)) f:flush() f:close() end
end

if not N.available() then return 'native helper missing, nothing called' end
local pc = try(function() return FindFirstOf('PlayerController') end)
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
local api = try(function() return StaticFindObject('/Script/DuneSandbox.Default__DuneTravelApi') end)
local fn = try(function() return StaticFindObject('/Script/DuneSandbox.DuneTravelApi:RequestTravelByDestination') end)
if not valid(pc) or not valid(pawn) or not valid(api) or not valid(fn) then return 'controller, pawn, Default__DuneTravelApi or the function is missing, nothing called' end
local pawnClass = try(function() return pawn:GetClass():GetFName():ToString() end) or '?'
print(string.format('world %s; controller %s; pawn %s (%s)', tostring(try(function() return pc:GetWorld():GetFullName() end)), pc:GetFName():ToString(), pawn:GetFName():ToString(), pawnClass))
if not pawnClass:find('PlayerCharacter', 1, true) then return 'the pawn is not the on-foot character (' .. pawnClass .. '), nothing called' end

local params = N.params(fn)
local expect = { PlayerController = { 0, 8 }, TravelDestinationName = { 8, 8 }, TravelQueueUpdatedCallback = { 16, 16 }, TravelRequestResultCallback = { 32, 16 },
    Reason = { 48, 16 }, TravelDialogType = { 64, 1 }, TargetDimension = { 68, 4 }, bRecordReturnInfo = { 72, 1 } }
if not params or N.size(fn, 'params') ~= 73 then return 'the parameter block is not the 73 bytes seen in probe 31, nothing called' end
for name, e in pairs(expect) do
    local p = params[name]
    if not p or p.offset ~= e[1] or p.size ~= e[2] or not p.input then return 'parameter ' .. name .. ' is not as in probe 31, nothing called' end
end

-- the destination name: an FName, checked by a round trip through the bridge
local fname = try(function() return FName(DESTINATION) end)
local ci = fname ~= nil and try(function() return fname:GetComparisonIndex() end)
if type(ci) ~= 'number' or NativeName(ci, 0) ~= DESTINATION then return 'the destination name does not round-trip, nothing called' end

-- the reason: an FString whose characters live in memory from the game's own allocator
local units = {}
for i = 1, #REASON do units[#units + 1] = string.char(REASON:byte(i), 0) end
units[#units + 1] = string.char(0, 0)
local chars = table.concat(units)
local memory = NativeRealloc(0, #chars)
if type(memory) ~= 'number' or memory < 0x10000 then return 'the allocator gave no memory, nothing called' end
if not NativeWrite(memory, N.hex(chars)) then return 'the reason text could not be written, nothing called' end
local reason = N.pack(memory, 8) .. N.pack(#REASON + 1, 4) .. N.pack(#REASON + 1, 4)

local inputs = {
    PlayerController = N.ptr(pc),
    TravelDestinationName = N.pack(ci, 4) .. N.pack(0, 4),
    TravelQueueUpdatedCallback = string.rep('\0', 16),
    TravelRequestResultCallback = string.rep('\0', 16),
    Reason = reason,
    TravelDialogType = '\0',
    TargetDimension = N.pack(0, 4),
    bRecordReturnInfo = '\0',
}
trail('about to call RequestTravelByDestination for ' .. DESTINATION)
local raw, why = N.call(api, fn, inputs)
if not raw then
    trail('the call returned nothing: ' .. tostring(why))
    return 'the call answered nothing: ' .. tostring(why)
end
trail('RequestTravelByDestination returned (void) for ' .. DESTINATION)
return 'RequestTravelByDestination returned for ' .. DESTINATION .. '; the game should now show its travel dialog'
