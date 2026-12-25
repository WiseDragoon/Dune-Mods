-- The car's floor tiles: the game's own floor and rooftop pieces, chosen per elevator (hold E on its console) and kept
-- in the mod's folder (tiles.txt), one line per elevator, keyed by where its platform was placed. The launcher keeps
-- files a mod writes itself when it updates the mod. Pure Lua: no game access.
--
-- icon: the piece's own picture in the game's build menu (its building tables name it), shown in the window that asks for the tiles.
-- surface: the walk surface above the mesh's pivot, measured in game on 2026-11-27 by tracing down onto each mesh
-- (simple and complex collision agree). It is not the top of the mesh's bounds: the Observer Floor's trims reach
-- 3.66 cm, its floor is at 1.81.
local HERE = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local spots = dofile(HERE .. '/spots.lua')
local S = {}

S.LIST = {
    { id = 'choam-rooftop', label = 'CHOAM Facility Rooftop', rail = 'choam-facility', surface = 2.34,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Choam/Level2/Meshes/SM_Env_PB_Choam_Level2_RoofTop_02.SM_Env_PB_Choam_Level2_RoofTop_02',
      icon = '/Game/Dune/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacChoamLevel2Rooftop02_D.T_UI_IconPlacChoamLevel2Rooftop02_D' },
    { id = 'choam-floor', label = 'CHOAM Facility Floor', rail = 'choam-facility', surface = 1.11,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Choam/Level2/Meshes/SM_Env_PB_Choam_Level2_Floor.SM_Env_PB_Choam_Level2_Floor',
      icon = '/Game/Dune/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacChoamLevel2Floor_D.T_UI_IconPlacChoamLevel2Floor_D' },
    { id = 'observer-floor', label = 'Observer Floor', rail = 'observer', surface = 1.81,
      mesh = '/Game/DLC/MTX/Environment/PlayerBuilt/Choam/TwitchReward/Meshes/SM_MTX_Env_PB_Choam_TwitchReward_Floor.SM_MTX_Env_PB_Choam_TwitchReward_Floor',
      icon = '/Game/DLC/MTX/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacMTXChoamTwitchRewardFloor_D.T_UI_IconPlacMTXChoamTwitchRewardFloor_D' },
    { id = 'shelter-rooftop', label = 'CHOAM Shelter Rooftop', rail = 'choam-shelter', surface = 2.78,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Choam/Shelter/Meshes/SM_Env_PB_Choam_Shelter_RoofTop_02.SM_Env_PB_Choam_Shelter_RoofTop_02',
      icon = '/Game/Dune/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacChoamRooftop_02_D.T_UI_IconPlacChoamRooftop_02_D' },
    { id = 'shelter-floor', label = 'CHOAM Shelter Floor', rail = 'choam-shelter', surface = 0.97,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Choam/Shelter/Meshes/SM_Env_PB_Choam_Shelter_Floor.SM_Env_PB_Choam_Shelter_Floor',
      icon = '/Game/Dune/Systems/Building/Thumbnails/Choam_Shelter/T_SM_Env_PB_Choam_Shelter_Floor_D.T_SM_Env_PB_Choam_Shelter_Floor_D' },
    { id = 'harkonnen-rooftop', label = 'Harkonnen Rooftop', rail = 'harkonnen', surface = 2.00,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Hark/Level3/Meshes/SM_Env_PB_Hark_Level3_RoofTop_02.SM_Env_PB_Hark_Level3_RoofTop_02',
      icon = '/Game/Dune/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacHarkLevel3RoofTop02R_D.T_UI_IconPlacHarkLevel3RoofTop02R_D' },
    { id = 'harkonnen-floor', label = 'Harkonnen Floor', rail = 'harkonnen', surface = 1.92,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Hark/Level3/Meshes/SM_Env_PB_Hark_Level3_Floor.SM_Env_PB_Hark_Level3_Floor',
      icon = '/Game/Dune/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacHarkLevel3FloorR_D.T_UI_IconPlacHarkLevel3FloorR_D' },
    { id = 'atreides-rooftop', label = 'Atreides Rooftop', rail = 'atreides', surface = 16.55,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Atre/Outpost/Meshes/SM_Env_PB_Atre_Outpost_Rooftop_02.SM_Env_PB_Atre_Outpost_Rooftop_02',
      icon = '/Game/Dune/Systems/Building/Thumbnails/Atre/T_SM_Env_PB_Atre_OutposRooftop_02_D.T_SM_Env_PB_Atre_OutposRooftop_02_D' },
    { id = 'atreides-floor', label = 'Atreides Floor', rail = 'atreides', surface = 2.03,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Atre/Outpost/Meshes/SM_Env_PB_Atre_Outpost_Floor.SM_Env_PB_Atre_Outpost_Floor',
      icon = '/Game/Dune/Systems/Building/Thumbnails/Atre/T_SM_Env_PB_Atre_OutposFloor_D.T_SM_Env_PB_Atre_OutposFloor_D' },
    { id = 'caladan-ceiling', label = 'Caladan Palace Ceiling', rail = 'atreides', surface = 2.03,
      mesh = '/Game/DLC/MTX/Environment/PlayerBuilt/Atre/Misc/Meshes/SM_MTX_Env_PB_Atre_FloorLight.SM_MTX_Env_PB_Atre_FloorLight',
      icon = '/Game/DLC/MTX/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacCaladanCeiling_D.T_UI_IconPlacCaladanCeiling_D' },
    { id = 'duneman-floor', label = 'Duneman Floor', rail = 'duneman', surface = 1.86,
      mesh = '/Game/DLC/MTX/Environment/PlayerBuilt/Neut/DesertMechanicSet/Meshes/SM_MTX_Env_PB_Neut_DesertMechanic_Floor.SM_MTX_Env_PB_Neut_DesertMechanic_Floor',
      icon = '/Game/DLC/MTX/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacNeutDesertMechanicFloor_D.T_UI_IconPlacNeutDesertMechanicFloor_D' },
    { id = 'smuggler-floor', label = 'Smuggler Floor', rail = 'smuggler', surface = 0.69,
      mesh = '/Game/DLC/B1C3/Player/PlayerBuilt/Smug/Meshes/SM_Player_PB_Smug_Floor.SM_Player_PB_Smug_Floor',
      icon = '/Game/DLC/B1C3/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlayerPBSmugFloor_D.T_UI_IconPlayerPBSmugFloor_D' },
    { id = 'watershipper-floor', label = 'Water Shipper Floor', rail = 'watershipper', surface = 1.48,
      mesh = '/Game/DLC/B1C4/Player/PlayerBuilt/WaterS/Meshes/SM_Player_PB_WaterS_Floor_01.SM_Player_PB_WaterS_Floor_01',
      icon = '/Game/DLC/B1C4/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlayerPBWaterSFloor01_D.T_UI_IconPlayerPBWaterSFloor01_D' },
    { id = 'watershipper-floor-2', label = 'Water Shipper Floor 2', rail = 'watershipper', surface = 1.48,
      mesh = '/Game/DLC/B1C4/Player/PlayerBuilt/WaterS/Meshes/SM_Player_PB_WaterS_Floor_02.SM_Player_PB_WaterS_Floor_02',
      icon = '/Game/DLC/B1C4/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlayerPBWaterSFloor02_D.T_UI_IconPlayerPBWaterSFloor02_D' },
    { id = 'sardaukar-rooftop', label = 'Sardaukar Rooftop', rail = 'sardaukar', surface = 52.98,
      mesh = '/Game/DLC/B1C5/Player/PlayerBuilt/Sard/Meshes/SM_Player_PB_Sard_RoofTop_02.SM_Player_PB_Sard_RoofTop_02',
      icon = '/Game/DLC/B1C5/Ui/Textures/Icons/Gameplay/Placeables/T_UI_IconPlayerPBSardRoofTop02R_D.T_UI_IconPlayerPBSardRoofTop02R_D' },
    { id = 'sardaukar-floor', label = 'Sardaukar Floor', rail = 'sardaukar', surface = 3.55,
      mesh = '/Game/DLC/B1C5/Player/PlayerBuilt/Sard/Meshes/SM_Player_PB_Sard_Floor.SM_Player_PB_Sard_Floor',
      icon = '/Game/DLC/B1C5/Ui/Textures/Icons/Gameplay/Placeables/T_UI_IconPlayerPBSardFloorR_D.T_UI_IconPlayerPBSardFloorR_D' },
    { id = 'sardaukar-floor-2', label = 'Sardaukar Floor 2', rail = 'sardaukar', surface = 3.55,
      mesh = '/Game/DLC/B1C5/Player/PlayerBuilt/Sard/Meshes/SM_Player_PB_Sard_Floor_02.SM_Player_PB_Sard_Floor_02',
      icon = '/Game/DLC/B1C5/Ui/Textures/Icons/Gameplay/Placeables/T_UI_IconPlayerPBSardFloor02R_D.T_UI_IconPlayerPBSardFloor02R_D' },
}

-- The triangle cars' tiles (Elevator 1.1), the game's triangle floors and rooftops: every one has its pivot at the
-- triangle's middle and its apex toward -Y (measured, 2026-12-09, with the walk surfaces), so they are placed by a
-- triangle's middle and yaw (floors.lua). Their ids are kept apart from the squares' in tiles.txt only by name.
S.TRIANGLES = {
    { id = 'duneman-triangle-floor', label = 'Duneman Triangle Floor', rail = 'duneman', surface = 1.85,
      mesh = '/Game/DLC/MTX/Environment/PlayerBuilt/Neut/DesertMechanicSet/Meshes/SM_MTX_Env_PB_Neut_DesertMechanic_FloorWedge.SM_MTX_Env_PB_Neut_DesertMechanic_FloorWedge',
      icon = '/Game/DLC/MTX/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacNeutMTXDesertMechanicFloorWedge_D.T_UI_IconPlacNeutMTXDesertMechanicFloorWedge_D' },
    { id = 'atreides-triangle-rooftop', label = 'Atreides Triangle Rooftop', rail = 'atreides', surface = 15.11,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Atre/Outpost/Meshes/SM_Env_PB_Atre_Outpost_RoofTopWedge.SM_Env_PB_Atre_Outpost_RoofTopWedge',
      icon = '/Game/Dune/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacAtreOutpostRoofTopWedge_D.T_UI_IconPlacAtreOutpostRoofTopWedge_D' },
    { id = 'atreides-triangle-floor', label = 'Atreides Triangle Floor', rail = 'atreides', surface = 2.00,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Atre/Outpost/Meshes/SM_Env_PB_Atre_Outpost_FloorWedge.SM_Env_PB_Atre_Outpost_FloorWedge',
      icon = '/Game/Dune/Systems/Building/Thumbnails/Atre/T_SM_Env_PB_Atre_OutposFloorWedge_D.T_SM_Env_PB_Atre_OutposFloorWedge_D' },
    { id = 'choam-triangle-rooftop', label = 'CHOAM Facility Triangle Rooftop', rail = 'choam-facility', surface = 2.34,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Choam/Level2/Meshes/SM_Env_PB_Choam_Level2_RoofTopWedge.SM_Env_PB_Choam_Level2_RoofTopWedge',
      icon = '/Game/Dune/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacChoamLevel2RoofTopWedge_D.T_UI_IconPlacChoamLevel2RoofTopWedge_D' },
    { id = 'choam-triangle-floor', label = 'CHOAM Facility Triangle Floor', rail = 'choam-facility', surface = 1.94,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Choam/Level2/Meshes/SM_Env_PB_Choam_Level2_FloorWedge.SM_Env_PB_Choam_Level2_FloorWedge',
      icon = '/Game/Dune/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacChoamLevel2FloorWedge_D.T_UI_IconPlacChoamLevel2FloorWedge_D' },
    { id = 'shelter-triangle-rooftop', label = 'CHOAM Shelter Triangle Rooftop', rail = 'choam-shelter', surface = 2.16,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Choam/Shelter/Meshes/SM_Env_PB_Choam_Shelter_RoofTopWedge.SM_Env_PB_Choam_Shelter_RoofTopWedge',
      icon = '/Game/Dune/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacChoamShelterRoofTopWedge_D.T_UI_IconPlacChoamShelterRoofTopWedge_D' },
    { id = 'shelter-triangle-floor', label = 'CHOAM Shelter Triangle Floor', rail = 'choam-shelter', surface = 2.00,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Choam/Shelter/Meshes/SM_Env_PB_Choam_Shelter_FloorWedge.SM_Env_PB_Choam_Shelter_FloorWedge',
      icon = '/Game/Dune/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacChoamShelterFloorWedge_D.T_UI_IconPlacChoamShelterFloorWedge_D' },
    { id = 'harkonnen-triangle-rooftop', label = 'Harkonnen Triangle Rooftop', rail = 'harkonnen', surface = 1.90,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Hark/Level3/Meshes/SM_Env_PB_Hark_Level3_RoofTopWedge.SM_Env_PB_Hark_Level3_RoofTopWedge',
      icon = '/Game/Dune/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacHarkLevel3RoofTopWedge_D.T_UI_IconPlacHarkLevel3RoofTopWedge_D' },
    { id = 'harkonnen-triangle-floor', label = 'Harkonnen Triangle Floor', rail = 'harkonnen', surface = 1.90,
      mesh = '/Game/Dune/Environment/PlayerBuilt/Hark/Level3/Meshes/SM_Env_PB_Hark_Level3_FloorWedge.SM_Env_PB_Hark_Level3_FloorWedge',
      icon = '/Game/Dune/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlacHarkLevel3FloorWedgeR_D.T_UI_IconPlacHarkLevel3FloorWedgeR_D' },
    { id = 'sardaukar-triangle-rooftop', label = 'Sardaukar Triangle Rooftop', rail = 'sardaukar', surface = 52.98,
      mesh = '/Game/DLC/B1C5/Player/PlayerBuilt/Sard/Meshes/SM_Player_PB_Sard_RoofTopWedge.SM_Player_PB_Sard_RoofTopWedge',
      icon = '/Game/DLC/B1C5/Ui/Textures/Icons/Gameplay/Placeables/T_UI_IconPlayerPBSardRoofTopWedgeR_D.T_UI_IconPlayerPBSardRoofTopWedgeR_D' },
    { id = 'sardaukar-triangle-floor', label = 'Sardaukar Triangle Floor', rail = 'sardaukar', surface = 1.84,
      mesh = '/Game/DLC/B1C5/Player/PlayerBuilt/Sard/Meshes/SM_Player_PB_Sard_FloorWedge.SM_Player_PB_Sard_FloorWedge',
      icon = '/Game/DLC/B1C5/Ui/Textures/Icons/Gameplay/Placeables/T_UI_IconPlayerPBSardFloorWedgeR_D.T_UI_IconPlayerPBSardFloorWedgeR_D' },
    { id = 'smuggler-triangle-rooftop', label = 'Smuggler Triangle Rooftop', rail = 'smuggler', surface = 19.12,
      mesh = '/Game/DLC/B1C3/Player/PlayerBuilt/Smug/Meshes/SM_Player_PB_Smug_RoofTopWedge.SM_Player_PB_Smug_RoofTopWedge',
      icon = '/Game/DLC/B1C3/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlayerPBSmugRoofTopWedge_D.T_UI_IconPlayerPBSmugRoofTopWedge_D' },
    { id = 'smuggler-triangle-floor', label = 'Smuggler Triangle Floor', rail = 'smuggler', surface = 1.48,
      mesh = '/Game/DLC/B1C3/Player/PlayerBuilt/Smug/Meshes/SM_Player_PB_Smug_FloorWedge.SM_Player_PB_Smug_FloorWedge',
      icon = '/Game/DLC/B1C3/GUI/Textures/Icons/Gameplay/Placeables/T_UI_IconPlayerPBSmugFloorWedge_D.T_UI_IconPlayerPBSmugFloorWedge_D' },
}
-- The railing each style gets (the user's matching, 2026-12-21): the game's own railing of the same set, put round a car while it
-- moves (Elevator.Rails). Its pivot is on the middle of the piece's edge, its length runs along the edge and its +Y face is the
-- outside (measured on railings the game placed: Atreides, Sardaukar, Water Shipper; the others are the same piece group). The
-- game's own stand on the edge line; the car's are moved in by S.RAIL_REACH.y, so each stands on its tile, its outer face on the edge.
S.RAILS = {
    ['choam-facility'] = '/Game/Dune/Environment/PlayerBuilt/Choam/Level2/Meshes/SM_Env_PB_Choam_Level2_Railing.SM_Env_PB_Choam_Level2_Railing',
    ['choam-shelter'] = '/Game/Dune/Environment/PlayerBuilt/Choam/Shelter/Meshes/SM_Env_PB_Choam_Shelter_Railing.SM_Env_PB_Choam_Shelter_Railing',
    ['harkonnen'] = '/Game/Dune/Environment/PlayerBuilt/Hark/Level3/Meshes/SM_Env_PB_Hark_Level3_Railing.SM_Env_PB_Hark_Level3_Railing',
    ['atreides'] = '/Game/Dune/Environment/PlayerBuilt/Atre/Outpost/Meshes/SM_Env_PB_Atre_Outpost_Railing.SM_Env_PB_Atre_Outpost_Railing',
    ['duneman'] = '/Game/DLC/MTX/Environment/PlayerBuilt/Neut/DesertMechanicSet/Meshes/SM_MTX_Env_PB_Neut_DesertMechanic_Railing.SM_MTX_Env_PB_Neut_DesertMechanic_Railing',
    ['smuggler'] = '/Game/DLC/B1C3/Player/PlayerBuilt/Smug/Meshes/SM_Player_PB_Smug_Railing.SM_Player_PB_Smug_Railing',
    ['sardaukar'] = '/Game/DLC/B1C5/Player/PlayerBuilt/Sard/Meshes/SM_Player_PB_Sard_Railing.SM_Player_PB_Sard_Railing',
    ['watershipper'] = '/Game/DLC/B1C4/Player/PlayerBuilt/WaterS/Meshes/SM_Player_PB_WaterS_Railing.SM_Player_PB_WaterS_Railing',
    ['observer'] = '/Game/DLC/MTX/Environment/PlayerBuilt/Choam/TwitchReward/Meshes/SM_MTX_Env_PB_Choam_TwitchReward_Railing_01.SM_MTX_Env_PB_Choam_TwitchReward_Railing_01',
}
-- How far each railing's mesh reaches from its pivot, in cm: y toward its +Y face (its outside), z up (its bounds, read in game
-- 2026-12-21, y then z: choam-facility -29.3..29.3, -22.3..116.3; shelter -29.4..29.4, -20.6..133.6; harkonnen -35.8..35.8,
-- -28.2..112.0; atreides -30.4..31.3, -24.1..111.9; duneman -16.8..83.9, -17.9..123.2; smuggler -14.0..60.9, -34.7..120.1;
-- sardaukar -46.2..46.2, -18.0..113.3; watershipper -28.6..52.7, -33.8..113.4; observer -56.6..56.6, -2.0..113.5).
S.RAIL_REACH = {
    ['choam-facility'] = { y = 29.3, z = 116.3 }, ['choam-shelter'] = { y = 29.4, z = 133.6 }, ['harkonnen'] = { y = 35.8, z = 112.0 },
    ['atreides'] = { y = 31.3, z = 111.9 }, ['duneman'] = { y = 83.9, z = 123.2 }, ['smuggler'] = { y = 60.9, z = 120.1 },
    ['sardaukar'] = { y = 46.2, z = 113.3 }, ['watershipper'] = { y = 52.7, z = 113.4 }, ['observer'] = { y = 56.6, z = 113.5 },
}
-- A car of squares and triangles (a variable platform in a base that has both) shows a square style and a triangle one that go
-- with it: PAIRS gives each square style that has a partner its triangle style (the user, 2026-12-21: by the game's own names,
-- Floor and FloorWedge, RoofTop_02 and RoofTopWedge; Caladan Palace Ceiling goes with the Atreides Triangle Floor). A style that
-- has no partner in the other list, such as Observer Floor, is not offered to such a car. The pair is named by its square style.
local PAIRS = {
    ['choam-rooftop'] = 'choam-triangle-rooftop', ['choam-floor'] = 'choam-triangle-floor',
    ['shelter-rooftop'] = 'shelter-triangle-rooftop', ['shelter-floor'] = 'shelter-triangle-floor',
    ['harkonnen-rooftop'] = 'harkonnen-triangle-rooftop', ['harkonnen-floor'] = 'harkonnen-triangle-floor',
    ['atreides-rooftop'] = 'atreides-triangle-rooftop', ['atreides-floor'] = 'atreides-triangle-floor',
    ['caladan-ceiling'] = 'atreides-triangle-floor', ['duneman-floor'] = 'duneman-triangle-floor',
    ['smuggler-floor'] = 'smuggler-triangle-floor', ['sardaukar-rooftop'] = 'sardaukar-triangle-rooftop',
    ['sardaukar-floor'] = 'sardaukar-triangle-floor', ['sardaukar-floor-2'] = 'sardaukar-triangle-floor',
}
S.MIXED = {} -- the square styles of the pairs, in the squares' order
for _, s in ipairs(S.LIST) do
    if PAIRS[s.id] then S.MIXED[#S.MIXED + 1] = s end
end
S.DEFAULTS = { square = 'observer-floor', triangle = 'duneman-triangle-floor', mixed = 'duneman-floor' }

-- Every style by id: { style, shape }; the mixed shape's ids are its squares' that have a partner (PAIRS).
local byId, lists = {}, { square = S.LIST, triangle = S.TRIANGLES, mixed = S.MIXED }
for shape, list in pairs({ square = S.LIST, triangle = S.TRIANGLES }) do
    for _, s in ipairs(list) do byId[s.id] = { style = s, shape = shape } end
end

-- The style with this id for cars of this shape ('square', 'triangle' or 'mixed'; a square car when none is given), or the
-- shape's default: an id of another shape (a platform that was one shape and is now the other) gets the default. A mixed car's
-- style is the square one of its pair (S.tile gives each tile its own).
function S.get(id, shape)
    shape = shape or 'square'
    local e = byId[id]
    if shape == 'mixed' then return PAIRS[id] and e.style or byId[S.DEFAULTS.mixed].style end
    if e and e.shape == shape then return e.style end
    return byId[S.DEFAULTS[shape]].style
end

-- The styles a car of this shape can have, in the order they are shown.
function S.list(shape) return lists[shape] end

-- The style a tile of a car of this shape shows, from the car's style (S.get): a triangle of a mixed car shows its pair's triangle
-- style, every other tile the style itself.
function S.tile(style, shape, triangle)
    if shape == 'mixed' and triangle then return byId[PAIRS[style.id]].style end
    return style
end

-- What a car's tiles are called: the style's label, a mixed car's with its triangles' (Duneman Floor + Duneman Triangle Floor).
function S.label(style, shape)
    if shape == 'mixed' then return style.label .. ' + ' .. S.tile(style, shape, true).label end
    return style.label
end

-- The mesh names of every style of both shapes (the car tiles' meshes), as a set.
function S.meshNames()
    local set = {}
    for _, list in pairs(lists) do
        for _, s in ipairs(list) do set[s.mesh:match('%.([^.]+)$')] = true end
    end
    return set
end

-- The railing mesh of a style (S.get / S.tile give the style).
function S.railMesh(style) return S.RAILS[style.rail] end

-- How far a style's railing mesh reaches from its pivot: { y = toward its outside face (the car's railing stands that far in from the
-- tile's edge, so that face is on the edge), z = up (it starts out of sight with that much under the floor) }, in cm.
function S.railReach(style) return S.RAIL_REACH[style.rail] end

-- The mesh names of the railings, as a set (like S.meshNames: to take back the ones left in a world).
function S.railNames()
    local set = {}
    for _, mesh in pairs(S.RAILS) do set[mesh:match('%.([^.]+)$')] = true end
    return set
end

-- ---- the choices file: "<id> <x> <y> <z>" per elevator, '#' starts a comment (spots.lua reads and writes it) -------------
function S.load(path)
    return spots.load(path, function(line)
        local id, x, y, z = line:match('^%s*([%w-]+)%s+(%S+)%s+(%S+)%s+(%S+)')
        x, y, z = tonumber(x), tonumber(y), tonumber(z)
        if id and byId[id] and x and y and z then return { id = id, x = x, y = y, z = z } end
    end)
end

function S.save(path, list)
    return spots.save(path, {
        '# Elevator: the floor tiles chosen for each elevator (hold E on its console). One line per elevator:',
        '# <tiles> <x> <y> <z>, where its platform stands. Delete a line to go back to Observer Floor.',
    }, list, function(e) return string.format('%s %.2f %.2f %.2f', e.id, e.x, e.y, e.z) end)
end

local entry = spots.entry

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
