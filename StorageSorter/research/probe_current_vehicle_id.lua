-- Research probe (DevBridge, READS ONLY), 2026-12-08: the character's m_CurrentVehicleId (DuneCharacter, a Struct), m_CurrentSeat and the
-- seat name, as raw bytes, next to the entity ids of the loaded vehicles, to see how the game knows which vehicle a player sits in.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local pc = FindFirstOf('DunePlayerController')
local pawn = pc and pc:K2_GetPawn()
if not (pawn and pawn:IsValid()) then return 'no pawn' end
local out = {}
local cls = StaticFindObject('/Script/DuneSandbox.DuneCharacter')
cls:ForEachProperty(function(p)
    local n = p:GetFName():ToString()
    if n == 'm_CurrentVehicleId' or n == 'm_CurrentSeat' or n == 'm_CurrentVehicleSeatName' then
        local off, size = p:GetOffset_Internal(), N.layout(p)
        local b = N.read(pawn:GetAddress() + off, size or 8)
        out[#out + 1] = string.format('%-26s +%-4d size %-3s %s', n, off, tostring(size), b and N.hex(b) or '?')
    end
end)
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() and v:GetFName():ToString():sub(1, 9) ~= 'Default__' then
        local seated = 0
        pcall(function() seated = #v:GetSeatedCharacters() end)
        out[#out + 1] = string.format('vehicle %-30s entity %016x  seated %d', v:GetClass():GetFName():ToString(), v.EntityId.m_Id & 0xffffffffffffffff, seated)
    end
end
return table.concat(out, '\n')
