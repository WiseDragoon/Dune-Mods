-- Portals research probe 40 (DevBridge, READ-ONLY): does every vehicle's interaction component have the same layout, so the interface pointer of an EnterVehicleInteraction target is always
-- component address + 880? Lists every InteractableVehicleComponent (class, owner, address) and the 8 bytes at address + 880 (the interface's vtable pointer): equal vtable pointers mean
-- the same layout. Reads memory only (NativeRead).
--   tools/bridge.sh Portals/research/probe40_vehicle_components.lua
local ROOT = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/Portals'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local function fname(o) return valid(o) and try(function() return o:GetFName():ToString() end) or '?' end
if not N.available() then return 'native helper missing' end
local list = FindAllOf('InteractableVehicleComponent') or {}
print(string.format('== %d InteractableVehicleComponent objects', #list))
local seen = {}
for _, c in ipairs(list) do
    if valid(c) then
        local owner = try(function() return c:GetOwner() end)
        local at = c:GetAddress()
        local bytes = N.read(at + 880, 8)
        local vt = bytes and N.u64(bytes, 0) or 0
        seen[vt] = (seen[vt] or 0) + 1
        print(string.format('%-34s class %-30s owner %-44s at 0x%x vtable@+880 0x%x', fname(c), tostring(try(function() return c:GetClass():GetFName():ToString() end)), fname(owner), at, vt))
    end
end
local kinds = 0
for _ in pairs(seen) do kinds = kinds + 1 end
-- how a vehicle finds its component from Lua
local v
for _, x in ipairs(FindAllOf('DuneVehicle') or {}) do if valid(x) and fname(x):find('LightOrnithopter', 1, true) then v = x end end
if valid(v) then
    print('property VehicleInteractionComponent: ' .. fname(try(function() return v.VehicleInteractionComponent end)))
    local cls = StaticFindObject('/Script/DuneSandbox.InteractableVehicleComponent')
    print('GetComponentByClass: ' .. fname(valid(cls) and try(function() return v:GetComponentByClass(cls) end) or nil))
end
return string.format('%d components, %d different vtable pointers at +880', #list, kinds)
