-- Offline test for Portals/Scripts/placed.lua against a fake game: lua5.4 Portals/tests/placed_test.lua (from the repository root).
-- The pieces standing in the world are listed whatever their height: a pillar at z -16960 cm (the low ground of a map, 2026-12-15) was
-- dropped by a floor of -1000, so no arc could snap to it.
local passed, failed = 0, 0
local function check(cond, what) if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end end

local nextAddress = 0x1000
local function piece(row, x, y, z, yaw, extra)
    nextAddress = nextAddress + 0x100
    local a = { address = nextAddress, m_BuildingType = { Name = { ToString = function() return row end } },
        name = 'BP_BasicTable_Placeable_C_' .. nextAddress, loc = { X = x, Y = y, Z = z }, rot = { Yaw = yaw } }
    for k, v in pairs(extra or {}) do a[k] = v end
    a.IsValid = function() return true end
    a.GetAddress = function(self) return self.address end
    a.GetFName = function(self) return { ToString = function() return self.name end } end
    a.K2_GetActorLocation = function(self) return self.loc end
    a.K2_GetActorRotation = function(self) return self.rot end
    return a
end

local world = {
    piece('WC_PortalPillar', 233482.1, -187679.0, -16960.4, 165),                       -- low ground
    piece('WC_PortalPillar', 233349.8, -188173.5, -16960.4 + 384, 165),                 -- the piece above it
    piece('WC_PortalArc', 233400.0, -187900.0, -16576.4, 165),
    piece('WC_PortalPillar', 100, 200, 300, 0),                                         -- an ordinary height
    piece('WC_PortalPillar', 0, 0, -1000.5, 0),                                         -- just under the old floor
    piece('WC_PortalPillar', 1, 1, 5, 0, { m_bIsHologram = true }),                     -- the hologram: left out
    piece('WC_PortalPillar', 2, 2, 5, 0, { bHidden = true }),                           -- hidden: left out
    piece('WC_PortalPillar', 3, 3, 5, 0, { bActorIsBeingDestroyed = true }),            -- being dismantled: left out
    piece('WC_PortalPillar', 4, 4, 5, 0, { name = 'Default__BP_BasicTable_Placeable_C' }), -- the class default: left out
    piece('SomethingElse', 5, 5, 5, 0),                                                 -- not ours
}
function FindAllOf(cls) if cls == 'BP_BasicTable_Placeable_C' then return world end end

local placed = dofile('Portals/Scripts/placed.lua')
local pillars, arcs = placed.list()
check(#pillars == 4, 'four pillars are listed: the low ones, the ordinary one and the one just under the old floor (' .. #pillars .. ')')
check(#arcs == 1, 'the arc at z -16576 is listed (' .. #arcs .. ')')
local lowest = math.huge
for _, p in ipairs(pillars) do lowest = math.min(lowest, p.z) end
check(math.abs(lowest - -16960.4) < 0.01, 'the pillar at z -16960.4 is among them, as it stands')
check(math.abs(arcs[1].z - -16576.4) < 0.01 and math.abs(arcs[1].yaw - 165) < 0.01, 'the arc keeps its height and its yaw')

local skipped = placed.list({ world[1].address })
check(#skipped == 3, 'a piece named in skip (the preview) is left out')

print(string.format('placed_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
