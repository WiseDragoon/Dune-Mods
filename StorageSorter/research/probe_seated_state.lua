-- Research probe (DevBridge, READS ONLY), 2026-12-08: what the controller and the character look like while the player SITS in a vehicle:
-- the controller's pawn and Character, the character's m_CurrentVehicleId / m_CurrentSeat / seat name (raw), and the vehicles' entity ids.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local pc = FindFirstOf('DunePlayerController')
local out = {}
local function nm(o) return (o and o:IsValid()) and (o:GetClass():GetFName():ToString() .. ' ' .. o:GetFullName():match('([^%.:]+)$')) or 'none' end
local pawn = pc:K2_GetPawn()
out[#out + 1] = 'K2_GetPawn: ' .. nm(pawn)
out[#out + 1] = 'pc.Character: ' .. nm(pc.Character)
local okP, p2 = pcall(function() return pc.Pawn end)
out[#out + 1] = 'pc.Pawn: ' .. (okP and nm(p2) or '?')
local ch = pc.Character
if ch and ch:IsValid() then
    StaticFindObject('/Script/DuneSandbox.DuneCharacter'):ForEachProperty(function(p)
        local n = p:GetFName():ToString()
        if n == 'm_CurrentVehicleId' or n == 'm_CurrentSeat' or n == 'm_CurrentVehicleSeatName' or n == 'm_VehicleEnterLocation' then
            local off, size = p:GetOffset_Internal(), N.layout(p)
            local b = N.read(ch:GetAddress() + off, size or 8)
            out[#out + 1] = string.format('character %-26s +%-4d size %-3s %s', n, off, tostring(size), b and N.hex(b) or '?')
        end
    end)
    local okS, seat = pcall(function() return ch.m_CurrentSeat end)
    if okS and seat then
        local okG, s = pcall(function() return seat:get() end)
        out[#out + 1] = 'm_CurrentSeat -> ' .. (okG and nm(s) or '?')
        if okG and s and s:IsValid() then
            local okO, owner = pcall(function() return s:GetOwner() end)
            out[#out + 1] = 'seat owner: ' .. (okO and nm(owner) or '?')
        end
    end
end
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if v:IsValid() and v:GetFName():ToString():sub(1, 9) ~= 'Default__' then
        local seated = 0
        pcall(function() seated = #v:GetSeatedCharacters() end)
        if seated > 0 then out[#out + 1] = string.format('seated vehicle %-28s entity %016x  address %x', v:GetClass():GetFName():ToString(), v.EntityId.m_Id & 0xffffffffffffffff, v:GetAddress()) end
    end
end
return table.concat(out, '\n')
