-- Portals research probe 43 (DevBridge, READ-ONLY): the layout checks of Scripts/seat.lua, run on every loaded vehicle without building or calling anything: the vtable pointer at +0 of
-- the vehicle's InteractableVehicleComponent, the one at +880, and their difference (seat.lua accepts the interface when it is within 0x40000000 of the component's own).
--   tools/bridge.sh Portals/research/probe43_seat_dry.lua
local ROOT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/Portals'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
if not N.available() then return 'native helper missing' end
local cls = StaticFindObject('/Script/DuneSandbox.InteractableVehicleComponent')
local bad = 0
for _, v in ipairs(FindAllOf('DuneVehicle') or {}) do
    if valid(v) and fname(v):sub(1, 9) ~= 'Default__' then
        local c = valid(cls) and try(function() return v:GetComponentByClass(cls) end)
        if valid(c) then
            local at = c:GetAddress()
            local own, face = N.read(at, 8), N.read(at + 880, 8)
            local a, b = own and N.u64(own, 0) or 0, face and N.u64(face, 0) or 0
            local ok = a >= 0x10000 and b >= 0x10000 and math.abs(b - a) <= 0x40000000
            if not ok then bad = bad + 1 end
            print(string.format('%-46s +0 0x%x  +880 0x%x  difference %d  %s', fname(v), a, b, b - a, ok and 'passes' or 'FAILS'))
        else
            print(fname(v) .. ': no component')
        end
    end
end
return bad == 0 and 'all pass' or (bad .. ' fail')
