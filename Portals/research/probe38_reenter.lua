-- Portals research probe 38 (DevBridge): THE CALL. Runs OnStartInteraction() then OnCompleteInteraction() once on the surviving EnterVehicleInteraction (probe 37: its
-- instigator is the player's character, its target the parked Scout the user entered by hand), to see whether the game seats the character in the Scout. The user approved exactly
-- these two calls on 2026-12-12, game saved, standing near the Scout. Refuses unless the pawn is the on-foot character, it is the object's instigator, the target is valid and
-- nobody sits in the target. A line is written to the trail before each call (flushed).
--   tools/bridge.sh Portals/research/probe38_reenter.lua
local TRAIL = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/seat_watch.txt'
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function trail(text)
    local f = io.open(TRAIL, 'a')
    if f then f:write(string.format('[Probe38] %s %s\n', os.date('%H:%M:%S'), text)) f:flush() f:close() end
end
local pc = try(function() return FindFirstOf('PlayerController') end)
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
if not valid(pawn) then return 'no pawn, nothing called' end
local pawnClass = try(function() return pawn:GetClass():GetFName():ToString() end) or '?'
if not pawnClass:find('PlayerCharacter', 1, true) then return 'the pawn is not the on-foot character (' .. pawnClass .. '), nothing called' end
local o
for _, c in ipairs(FindAllOf('EnterVehicleInteraction') or {}) do if valid(c) then o = c end end
if not valid(o) then return 'no live EnterVehicleInteraction, nothing called' end
local who = try(function() return o:GetInstigator() end)
local target = try(function() return o:GetTargetActor() end)
if not (valid(who) and who:GetAddress() == pawn:GetAddress()) then return 'the interaction is not the pawn\'s, nothing called' end
if not valid(target) then return 'the target is gone, nothing called' end
local seated = try(function() return #target:GetSeatedCharacters() end)
if seated ~= 0 then return 'the target has ' .. tostring(seated) .. ' seated, nothing called' end
local l, t = try(function() return pawn:K2_GetActorLocation() end), try(function() return target:K2_GetActorLocation() end)
local away = l and t and math.sqrt((l.X - t.X) ^ 2 + (l.Y - t.Y) ^ 2 + (l.Z - t.Z) ^ 2) or -1
trail(string.format('about to call OnStartInteraction on %s, target %s, %.0f cm from the character', fname(o), fname(target), away))
local ok1, err1 = pcall(function() o:OnStartInteraction() end)
trail('OnStartInteraction returned: ' .. tostring(ok1) .. ' ' .. tostring(err1))
trail('about to call OnCompleteInteraction')
local ok2, res = pcall(function() return o:OnCompleteInteraction() end)
trail('OnCompleteInteraction returned: ' .. tostring(ok2) .. ' ' .. tostring(res))
return string.format('called on %s (target %s, %.0f cm away): OnStart %s, OnComplete %s -> %s', fname(o), fname(target), away, tostring(ok1), tostring(ok2), tostring(res))
