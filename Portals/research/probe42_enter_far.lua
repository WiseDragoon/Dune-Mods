-- Portals research probe 42 (DevBridge): THE SECOND CALL. Builds a FRESH EnterVehicleInteraction (StaticConstructObject, outer the character, as the game does), points it at an empty parked
-- vehicle of a kind other than the Scout (the Assault Ornithopter by default) and runs OnStartInteraction() then OnCompleteInteraction() on it, to see whether the game seats the character.
-- How it is pointed: m_Instigator is set from Lua; m_Target (an interface: the vehicle's InteractableVehicleComponent and the interface's own address inside it, component + 880) is
-- written natively, after probe 40 showed that all six vehicle components share one class and one vtable pointer at +880. Checks before any call: the pawn is the on-foot character, the vehicle
-- is empty and within 15 m, the component's class is exactly InteractableVehicleComponent, its vtable pointer at +880 equals another component's, and the new object's GetTargetActor() returns
-- the vehicle. A line goes to the trail before each step (flushed).
--   tools/bridge.sh Portals/research/probe41_enter_fresh.lua
local WANT = 'TransportOrnithopter'
local ROOT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/Portals'
local TRAIL = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/seat_watch.txt'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
local function trail(text)
    local f = io.open(TRAIL, 'a')
    if f then f:write(string.format('[Probe42] %s %s\n', os.date('%H:%M:%S'), text)) f:flush() f:close() end
end
if not N.available() then return 'native helper missing, nothing called' end
local pc = try(function() return FindFirstOf('PlayerController') end)
local pawn = valid(pc) and try(function() return pc:K2_GetPawn() end)
if not valid(pawn) then return 'no pawn, nothing called' end
if not (try(function() return pawn:GetClass():GetFName():ToString() end) or ''):find('PlayerCharacter', 1, true) then return 'the pawn is not the on-foot character, nothing called' end
local here = pawn:K2_GetActorLocation()
local v, best
for _, x in ipairs(FindAllOf('DuneVehicle') or {}) do
    if valid(x) and fname(x):sub(1, 9) ~= 'Default__' and fname(x):find(WANT, 1, true) then
        local l = try(function() return x:K2_GetActorLocation() end)
        local d = l and math.sqrt((l.X - here.X) ^ 2 + (l.Y - here.Y) ^ 2 + (l.Z - here.Z) ^ 2)
        if d and (not best or d < best) then v, best = x, d end
    end
end
if not v then return 'no ' .. WANT .. ' vehicle found, nothing called' end
if best > 30000 then return string.format('the nearest %s is %.0f cm away (300 m at most), nothing called', fname(v), best) end
if try(function() return #v:GetSeatedCharacters() end) ~= 0 then return fname(v) .. ' is not empty, nothing called' end
local compClass = StaticFindObject('/Script/DuneSandbox.InteractableVehicleComponent')
local comp = valid(compClass) and try(function() return v:GetComponentByClass(compClass) end)
if not valid(comp) then return 'the vehicle has no interaction component, nothing called' end
if try(function() return comp:GetClass():GetFName():ToString() end) ~= 'InteractableVehicleComponent' then return 'the component is not exactly an InteractableVehicleComponent, nothing called' end
local vtable = N.u64(N.read(comp:GetAddress() + 880, 8), 0)
local other
for _, c in ipairs(FindAllOf('InteractableVehicleComponent') or {}) do if valid(c) and c:GetAddress() ~= comp:GetAddress() then other = c break end end
if not other then return 'no second component to compare the vtable with, nothing called' end
if N.u64(N.read(other:GetAddress() + 880, 8), 0) ~= vtable or vtable < 0x10000 then return 'the vtable pointer at +880 differs from another component\'s, nothing called' end
-- the target's offset inside an Interaction (probe 39: m_Target 0x128, m_Instigator 0x120)
local cls = StaticFindObject('/Script/DuneSandbox.EnterVehicleInteraction')
if not valid(cls) then return 'no EnterVehicleInteraction class, nothing called' end
local targetOffset
pcall(function() cls:GetSuperStruct():ForEachProperty(function(p) if p:GetFName():ToString() == 'm_Target' then targetOffset = p:GetOffset_Internal() end end) end)
if targetOffset ~= 0x128 then return 'm_Target is at ' .. tostring(targetOffset) .. ', not 0x128 as measured (a game update?), nothing called' end
trail(string.format('building a fresh EnterVehicleInteraction for %s (%.0f cm away), component 0x%x', fname(v), best, comp:GetAddress()))
local inst = StaticConstructObject(cls, pawn)
if not valid(inst) then return 'the object could not be built, nothing called' end
local okSet = pcall(function() inst.m_Instigator = pawn end)
local ok = N.write(inst:GetAddress() + targetOffset, N.pack(comp:GetAddress(), 8) .. N.pack(comp:GetAddress() + 880, 8))
local raw = N.read(inst:GetAddress() + targetOffset, 16)
trail(string.format('instigator set %s; m_Target written %s: object 0x%x interface 0x%x', tostring(okSet), tostring(ok), raw and N.u64(raw, 0) or 0, raw and N.u64(raw, 8) or 0))
local who = try(function() return inst:GetInstigator() end)
local target = try(function() return inst:GetTargetActor() end)
if not (valid(who) and who:GetAddress() == pawn:GetAddress()) then return 'the new interaction does not have the character as instigator, nothing called' end
if not (valid(target) and target:GetAddress() == v:GetAddress()) then return 'the new interaction does not resolve to the vehicle (' .. fname(target) .. '), nothing called' end
trail('the new interaction resolves to ' .. fname(target) .. '; about to call OnStartInteraction')
local ok1, err1 = pcall(function() inst:OnStartInteraction() end)
trail('OnStartInteraction returned: ' .. tostring(ok1) .. ' ' .. tostring(err1) .. '; about to call OnCompleteInteraction')
local ok2, res = pcall(function() return inst:OnCompleteInteraction() end)
trail('OnCompleteInteraction returned: ' .. tostring(ok2) .. ' ' .. tostring(res))
return string.format('fresh interaction on %s (%.0f cm away): OnStart %s, OnComplete %s -> %s', fname(v), best, tostring(ok1), tostring(ok2), tostring(res))
