-- Portals research probe 30 (DevBridge): ONE kind of call, DuneTravelApi:CanTravelToDestination(PlayerActor, TravelDestinationName, OutDuneMapId) -> bool, made through
-- WiseCore's NativeCall with a parameter block built to its exact size (the earlier Lua call, which killed the game on 2026-12-12, passed an empty table for the
-- out struct). A query: it starts no travel. Asked for two names, the user's OK given for exactly these: Overland_to_PolarCap_N1 (this world owns it) and
-- Overland_to_Survival1_E1 (a Hagga arrival point, foreign to the Polar Cap). Before each call a line is appended to travel_watch.txt (flushed), so a game that dies
-- leaves the last step. Read the answer: the bool and the raw bytes of the out struct.
--   tools/bridge.sh Portals/research/probe30_can_travel_native.lua
local ROOT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/Portals'
local TRAIL = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/travel_watch.txt'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function trail(text)
    local f = io.open(TRAIL, 'a')
    if f then f:write(string.format('[Probe30] %s %s\n', os.date('%H:%M:%S'), text)) f:flush() f:close() end
end
local function hexs(bytes) local t = {} for i = 1, #bytes do t[#t + 1] = string.format('%02x', bytes:byte(i)) end return table.concat(t) end

if not N.available() then return 'native helper missing, nothing called' end
local pc = try(function() return FindFirstOf('PlayerController') end)
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
local api = try(function() return StaticFindObject('/Script/DuneSandbox.Default__DuneTravelApi') end)
local fn = try(function() return StaticFindObject('/Script/DuneSandbox.DuneTravelApi:CanTravelToDestination') end)
if not valid(pawn) or not valid(api) or not valid(fn) then return 'pawn, Default__DuneTravelApi or the function is missing, nothing called' end
print('world: ' .. tostring(try(function() return pc:GetWorld():GetFullName() end)))

local params = N.params(fn)
if not params then return 'the parameter layout cannot be read, nothing called' end
local order = {}
for name, p in pairs(params) do order[#order + 1] = string.format('%s@%d+%d%s%s', name, p.offset, p.size, p.input and ' in' or '', p.flags & 0x100 ~= 0 and ' out' or '') end
table.sort(order)
print(string.format('parameter block %s bytes: %s', tostring(N.size(fn, 'params')), table.concat(order, ', ')))
if not (params.PlayerActor and params.TravelDestinationName and params.OutDuneMapId and params.ReturnValue) or params.TravelDestinationName.size ~= 8 or params.PlayerActor.size ~= 8 then
    return 'the parameters are not the expected ones, nothing called'
end

local function nameBytes(text)
    local fname = try(function() return FName(text) end)
    local ci = fname ~= nil and try(function() return fname:GetComparisonIndex() end)
    if type(ci) ~= 'number' then return nil, 'FName() or GetComparisonIndex() unavailable' end
    local back = NativeName(ci, 0)
    if back ~= text then return nil, string.format('round trip gave %s', tostring(back)) end
    return N.pack(ci, 4) .. N.pack(0, 4)
end

local results = {}
for _, text in ipairs({ 'Overland_to_PolarCap_N1', 'Overland_to_Survival1_E1' }) do
    local nm, why = nameBytes(text)
    if not nm then
        print(string.format('%s: not called (%s)', text, why))
        results[#results + 1] = text .. ': not called'
    else
        trail('about to call CanTravelToDestination for ' .. text)
        local raw, p = N.call(api, fn, { PlayerActor = N.ptr(pawn), TravelDestinationName = nm })
        if not raw then
            trail('the call returned nothing: ' .. tostring(p))
            print(string.format('%s: the call answered nothing (%s)', text, tostring(p)))
            results[#results + 1] = text .. ': no answer'
            break -- a faulting call switches every native call off until the game restarts
        end
        local ret = N.u8(raw, p.ReturnValue.offset)
        local out = raw:sub(p.OutDuneMapId.offset + 1, p.OutDuneMapId.offset + p.OutDuneMapId.size)
        trail(string.format('answered %s for %s', ret ~= 0 and 'TRUE' or 'FALSE', text))
        print(string.format('%s -> %s; out struct (%d bytes) %s', text, ret ~= 0 and 'TRUE' or 'FALSE', #out, hexs(out)))
        for off = 0, #out - 4, 4 do
            local s = NativeName(N.u32(out, off), off + 8 <= #out and N.u32(out, off + 4) or 0)
            if type(s) == 'string' and #s >= 3 and s:match('^[%a_][%w_]+$') then print(string.format('     out +%d decodes as the name %s', off, s)) end
        end
        results[#results + 1] = string.format('%s: %s', text, ret ~= 0 and 'TRUE' or 'FALSE')
    end
end
return table.concat(results, ' | ')
