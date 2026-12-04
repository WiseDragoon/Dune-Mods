-- The car's floor tiles: the game's own floor and rooftop pieces, chosen per elevator (hold E on its console) and kept
-- in the mod's folder (tiles.txt), one line per elevator, keyed by where its platform was placed. The launcher keeps
-- files a mod writes itself when it updates the mod. Pure Lua: no game access.
--
-- surface: the walk surface above the mesh's pivot, measured in game on 2026-11-27 by tracing down onto each mesh
-- (simple and complex collision agree). It is not the top of the mesh's bounds: the Observer Floor's trims reach
-- 3.66 cm, its floor is at 1.81.
local S = {}

S.LIST = {
    { id = 'choam-rooftop', label = 'CHOAM Facility Rooftop', surface = 2.34,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Choam/Level2/Meshes/SM_Env_PB_Choam_Level2_RoofTop_02.SM_Env_PB_Choam_Level2_RoofTop_02' },
    { id = 'choam-floor', label = 'CHOAM Facility Floor', surface = 1.11,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Choam/Level2/Meshes/SM_Env_PB_Choam_Level2_Floor.SM_Env_PB_Choam_Level2_Floor' },
    { id = 'observer-floor', label = 'Observer Floor', surface = 1.81,
      mesh = '/Game/DLC/MTX/Environment/PlayerBuilt/Choam/TwitchReward/Meshes/SM_MTX_Env_PB_Choam_TwitchReward_Floor.SM_MTX_Env_PB_Choam_TwitchReward_Floor' },
    { id = 'shelter-rooftop', label = 'CHOAM Shelter Rooftop', surface = 2.78,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Choam/Shelter/Meshes/SM_Env_PB_Choam_Shelter_RoofTop_02.SM_Env_PB_Choam_Shelter_RoofTop_02' },
    { id = 'shelter-floor', label = 'CHOAM Shelter Floor', surface = 0.97,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Choam/Shelter/Meshes/SM_Env_PB_Choam_Shelter_Floor.SM_Env_PB_Choam_Shelter_Floor' },
    { id = 'harkonnen-rooftop', label = 'Harkonnen Rooftop', surface = 2.00,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Hark/Level3/Meshes/SM_Env_PB_Hark_Level3_RoofTop_02.SM_Env_PB_Hark_Level3_RoofTop_02' },
    { id = 'harkonnen-floor', label = 'Harkonnen Floor', surface = 1.92,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Hark/Level3/Meshes/SM_Env_PB_Hark_Level3_Floor.SM_Env_PB_Hark_Level3_Floor' },
    { id = 'atreides-rooftop', label = 'Atreides Rooftop', surface = 16.55,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Atre/Outpost/Meshes/SM_Env_PB_Atre_Outpost_Rooftop_02.SM_Env_PB_Atre_Outpost_Rooftop_02' },
    { id = 'atreides-floor', label = 'Atreides Floor', surface = 2.03,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Atre/Outpost/Meshes/SM_Env_PB_Atre_Outpost_Floor.SM_Env_PB_Atre_Outpost_Floor' },
    { id = 'caladan-ceiling', label = 'Caladan Palace Ceiling', surface = 2.03,
      mesh = '/Game/DLC/MTX/Environment/PlayerBuilt/Atre/Misc/Meshes/SM_MTX_Env_PB_Atre_FloorLight.SM_MTX_Env_PB_Atre_FloorLight' },
    { id = 'duneman-floor', label = 'Duneman Floor', surface = 1.86,
      mesh = '/Game/DLC/MTX/Environment/PlayerBuilt/Neut/DesertMechanicSet/Meshes/SM_MTX_Env_PB_Neut_DesertMechanic_Floor.SM_MTX_Env_PB_Neut_DesertMechanic_Floor' },
    { id = 'smuggler-floor', label = 'Smuggler Floor', surface = 0.69,
      mesh = '/Game/DLC/B1C3/Player/PlayerBuilt/Smug/Meshes/SM_Player_PB_Smug_Floor.SM_Player_PB_Smug_Floor' },
    { id = 'watershipper-floor', label = 'Water Shipper Floor', surface = 1.48,
      mesh = '/Game/DLC/B1C4/Player/PlayerBuilt/WaterS/Meshes/SM_Player_PB_WaterS_Floor_01.SM_Player_PB_WaterS_Floor_01' },
    { id = 'watershipper-floor-2', label = 'Water Shipper Floor 2', surface = 1.48,
      mesh = '/Game/DLC/B1C4/Player/PlayerBuilt/WaterS/Meshes/SM_Player_PB_WaterS_Floor_02.SM_Player_PB_WaterS_Floor_02' },
}
S.DEFAULT = 'observer-floor'

local index = {}
for i, s in ipairs(S.LIST) do index[s.id] = i end

-- The style with this id, or the default one.
function S.get(id) return S.LIST[index[id] or index[S.DEFAULT]] end

-- The style after this one (the last wraps to the first).
function S.next(id) return S.LIST[(index[id] or index[S.DEFAULT]) % #S.LIST + 1] end

-- The mesh names of every style (the car tiles' meshes), as a set.
function S.meshNames()
    local set = {}
    for _, s in ipairs(S.LIST) do set[s.mesh:match('%.([^.]+)$')] = true end
    return set
end

-- ---- the choices file: "<id> <x> <y> <z>" per elevator, '#' starts a comment -----------------------------------
local SAME = 5 -- cm: a platform this close to a saved place is that elevator (placed positions are saved exactly)

function S.load(path)
    local list = {}
    local f = io.open(path, 'r')
    if not f then return list end
    for line in f:lines() do
        local id, x, y, z = line:match('^%s*([%w-]+)%s+(%S+)%s+(%S+)%s+(%S+)')
        x, y, z = tonumber(x), tonumber(y), tonumber(z)
        if id and index[id] and x and y and z then list[#list + 1] = { id = id, x = x, y = y, z = z } end
    end
    f:close()
    return list
end

function S.save(path, list)
    local f, err = io.open(path, 'w')
    if not f then return nil, err end
    f:write('# Elevator: the floor tiles chosen for each elevator (hold E on its console). One line per elevator:\n',
        '# <tiles> <x> <y> <z>, where its platform stands. Delete a line to go back to Observer Floor.\n')
    for _, e in ipairs(list) do f:write(string.format('%s %.2f %.2f %.2f\n', e.id, e.x, e.y, e.z)) end
    f:close()
    return true
end

local function entry(list, p)
    for _, e in ipairs(list) do
        if math.abs(e.x - p.x) < SAME and math.abs(e.y - p.y) < SAME and math.abs(e.z - p.z) < SAME then return e end
    end
    return nil
end

-- The style id saved for the elevator whose platform stands at p, or nil.
function S.find(list, p)
    local e = entry(list, p)
    return e and e.id or nil
end

-- Saves id as the choice for the elevator at p (in the list; S.save writes it).
function S.remember(list, p, id)
    local e = entry(list, p)
    if e then e.id = id else list[#list + 1] = { id = id, x = p.x, y = p.y, z = p.z } end
end

return S
