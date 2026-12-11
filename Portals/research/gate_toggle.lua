-- Portals research (DevBridge, WRITES ONE LIST ENTRY, run it only while the user holds a build preview of a test piece):
-- flips the placement check of the test piece rows between the game's strict check (PlaceableCanBePlaced: "not enough support",
-- "Invalid position") and "inside your base" only (InsideLandclaimCanBePlaced), live, to prove that the game re-reads the row's
-- check list every frame and again when the player builds, so a mod can open the gate only while its preview stands on a valid spot.
--   tools/bridge.sh Portals/research/gate_toggle.lua            prints the state of each row
--   MODE=strict or MODE=open as the first line of a copy of this file sets them (the bridge takes no arguments)
local MODE = nil -- 'strict' | 'open' | nil (just report)
local ROWS = { 'WC_PortalTestChest', 'WC_PortalTestTable', 'WC_PortalTestPot' }
local function valid(o) if type(o) ~= 'userdata' then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function try(f) local ok, v = pcall(f) if ok then return v end end
local dt = StaticFindObject('/Game/Dune/Systems/Building/Data/CDT_PlaceableData.CDT_PlaceableData')
local strict = StaticFindObject('/Script/DuneSandbox.PlaceableCanBePlaced')
local open = StaticFindObject('/Script/DuneSandbox.InsideLandclaimCanBePlaced')
if not (valid(dt) and valid(strict) and valid(open)) then return 'table or check classes not found' end
for _, name in ipairs(ROWS) do
    local row = try(function() return dt:FindRow(name) end)
    local list = row and try(function() return row.m_CanBePlacedFunctions end)
    if not list then
        print(name .. ': no row or list')
    else
        if MODE then
            local want = MODE == 'strict' and strict or open
            for i = 1, list:GetArrayNum() do list[i] = want end
        end
        local names = {}
        for i = 1, list:GetArrayNum() do
            local c = list[i]
            names[#names + 1] = valid(c) and c:GetFName():ToString() or '?'
        end
        print(name .. ': ' .. table.concat(names, ', '))
    end
end
return 'done'
