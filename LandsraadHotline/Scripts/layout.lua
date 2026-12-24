-- Landsraad Hotline: where everything of the station stands, as the user placed it in game (2026-12-24). The station's frame: the
-- origin is the middle of the projector on the floor, +Y the front (the player's side), cm.
--   - the projector at 75 %, turned 30 degrees: its three protrusions leave the desk standing between two of them;
--   - the desk (the piece's own part, WiseCore/pieces.lua `model`), 168 cm in front of the middle, at 75 %;
--   - on the desk's slope, at their own size: the panel in the middle, three rows of three small buttons on the left, three wide ones and
--     three small ones on the right.
-- The mesh paths come from WiseCore/pieces.lua, the one place they are written.
local ROOT = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/Scripts/[^/]+$')
local L = {}

L.piece = assert(loadfile(ROOT .. '/WiseCore/pieces.lua', 't', {}))()[1]
L.FLOAT = 110 -- the representative's feet over the floor: the projector's rim is at 96

local meshes = {}
for _, path in ipairs(L.piece.previewMeshes) do meshes[path:match('%.([^.]+)$')] = path end
local function mesh(name) return assert(meshes[name], 'WiseCore/pieces.lua lists no ' .. name) end
local PROJECTOR, PANEL = mesh('SM_Env_Prop_Eco_Common_HoloProjector'), mesh('SM_Env_Prop_ConsolePuzzle_01')
local SQUARE, WIDE, ROUND = mesh('SM_Env_Prop_Neut_Button_01'), mesh('SM_Env_Prop_Neut_Button_02'), mesh('SM_Env_Prop_Neut_Button_03')

local desk = { x = L.piece.model.location[1], y = L.piece.model.location[2], z = L.piece.model.location[3], scale = L.piece.model.scale[1] }
L.desk = desk
-- the desk's sloped tray, measured on the mesh at its full size: its middle, and how far it leans towards the player
local TRAY = { y = 12.9, z = 96.2, tilt = 30.8 }
local LIFT = { button = 4, panel = 0.5 } -- cm over the tray: a button's light sits deep in its housing, lower the tray covers it

local parts = { { mesh = PROJECTOR, x = 0, y = 0, z = 0, yaw = 30, roll = 0, scale = 0.75, solid = true } }
-- A part on the tray: `across` from its middle (+X), `down` the slope towards the player, `lift` cm off it.
local function lay(path, across, down, lift)
    local t = math.rad(TRAY.tilt)
    parts[#parts + 1] = { mesh = path, x = desk.x + across, yaw = 0, roll = TRAY.tilt, scale = 1,
        y = desk.y + desk.scale * TRAY.y + down * math.cos(t) + lift * math.sin(t),
        z = desk.z + desk.scale * TRAY.z - down * math.sin(t) + lift * math.cos(t) }
end
lay(PANEL, 0, 0, LIFT.panel)
for i, across in ipairs({ -64, -49, -34 }) do
    for j, down in ipairs({ -17, 0, 17 }) do lay((i + j) % 2 == 1 and ROUND or SQUARE, across, down, LIFT.button) end
end
for _, down in ipairs({ -17, 0, 17 }) do lay(WIDE, 38, down, LIFT.button) end
for j, down in ipairs({ -17, 0, 17 }) do lay(j == 2 and ROUND or SQUARE, 60, down, LIFT.button) end
-- What the mod draws: { mesh, x, y, z, yaw, roll, scale, solid (the player bumps into it) } each.
L.parts = parts

-- What glows on them, for silent_view.lua's `light` (read from the game's materials, 2026-12-24; the desk has no light): the buttons, the
-- panel, and the projector's lamps, which are the third layer of its one material.
L.lights = {
    MI_Env_Prop_Neut_Buttons_Emissive = { { value = 'Light Source - Emissive Power' } },
    MI_Env_Prop_ConsolePuzzle_Light = { { value = 'Light Source - Emissive Power' } },
    ML_Env_Prop_Eco_Common_HoloProjector = { { value = 'Layer Emissive', layer = 2 }, { value = 'Wear Emissive', layer = 2 } },
}

-- The same parts in the frame of the piece's own model, the desk: what the build preview's ghosts are laid on (shared/piece_preview.lua).
function L.ghosts()
    local list = {}
    for i, p in ipairs(parts) do
        list[i] = { mesh = p.mesh, yaw = p.yaw, roll = p.roll, scale = p.scale / desk.scale,
            at = { (p.x - desk.x) / desk.scale, (p.y - desk.y) / desk.scale, (p.z - desk.z) / desk.scale } }
    end
    return list
end

-- The box the player looks at for the prompt: the desk (287 x 154 x 131 cm at full size) with a margin.
L.promptBox = { center = { x = desk.x, y = desk.y + 3, z = 55 }, half = { x = 115, y = 66, z = 60 } }

return L
