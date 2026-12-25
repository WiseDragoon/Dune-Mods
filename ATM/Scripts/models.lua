-- ATM: its models (pure Lua, tested by tests/models_test.lua). F on an ATM opens a window with their pictures, in the
-- user's order (2026-11-30): seven terminals, then two characters standing there. The pictures (Icons/Looks) are photographs of the
-- real models, made with tools/look_pictures.py: the game has none (the user, 2026-12-25). A newly built ATM shows
-- the first. The build preview shows Harkonnen Terminal 2, the one terminal that does not hum (WiseCore/pieces.lua; game.lua
-- has why).
-- Each ATM's choice is kept by its position in models.txt (a value set on a placed piece is not known to be saved by
-- the game); when the player moves an ATM, its choice goes with it (M.follow), as the Storage Sorter's looks do.
local M = {}

-- The ATM's front is the piece's +Y: every terminal's screen faces its model's +Y (each reaches further that way, and
-- the Faction Console's screen was seen facing it, 2026-11-30), so the terminals stand unturned. A character faces its
-- actor's +X, so the speaker (the character, or the hidden one inside a terminal) turns FRONT_YAW from the piece.
M.FRONT_YAW = 90

-- { name, path, kind ('static' | 'character'), bounds = { minX, maxX, minY, maxY, minZ, maxZ } (cm, model space) }.
-- The terminals' bounds were read from the meshes in game (2026-11-30): all stand on their pivot. The characters'
-- are a person facing +Y with the arms down (their mesh bounds are the T-pose's, 119 cm wide).
-- The terminals are silent: the conversation they use is voiced by Urbano Montag, and a machine speaking with his voice
-- sounded wrong (the user, 2026-11-30). Urbano and Velma speak: `bank` is each one's own conversation, with their own
-- voice and face animations (the user, 2026-12-24; Velma's was found in the game's files that day).
-- hums: the game's ambient sound rules play a loop near this model (read live 2026-11-30: PE_Props_Terminal_FactionTrainer,
-- PE_Prop_Terminal, PE_Props_Terminal_HarkComms01); game.lua shows the terminals so that they don't.
-- The bankers' conversations: { tree, welcome, smallTalk }. welcome: the line that offers the bank's options; smallTalk: the
-- reply that leads to their lore. Both as { id, nodeId }, the authoring tool's fixed numbers (Urbano's read live 2026-11-30,
-- Velma's from the game's files 2026-12-24).
local URBANO = { tree = '/Game/Dune/NPCs/Dialogue/Generated/DA_Dialogue_nf7w0.DA_Dialogue_nf7w0',
    welcome = { id = 5, nodeId = 28349374 }, smallTalk = { id = 8, nodeId = 42576481 } }
local VELMA = { tree = '/Game/Dune/NPCs/Dialogue/Generated/DA_Dialogue_smwql.DA_Dialogue_smwql',
    welcome = { id = 29, nodeId = 58356671 }, smallTalk = { id = 5, nodeId = 20081361 } }

M.LIST = {
    { name = 'Faction Console', kind = 'static', hums = true, bounds = { -65.0, 65.0, -32.0, 46.3, 0, 197.4 },
        path = '/Game/Dune/Environment/Props/Neut/Console/Meshes/SM_Env_Prop_Neut_Console_FactionTrainer.SM_Env_Prop_Neut_Console_FactionTrainer' },
    { name = 'CHOAM Terminal', kind = 'static', hums = true, bounds = { -61.0, 61.0, -45.3, 46.7, 0, 203.3 },
        path = '/Game/Dune/Environment/Props/Choam/Terminals/Meshes/SM_Env_Prop_Choam_Terminal_Comms01.SM_Env_Prop_Choam_Terminal_Comms01' },
    { name = 'Harkonnen Terminal 1', kind = 'static', hums = true, bounds = { -59.6, 59.5, -27.0, 57.2, 0, 206.7 },
        path = '/Game/Dune/Environment/Props/Hark/Terminals/Meshes/SM_Env_Prop_Hark_Terminal_Comms01.SM_Env_Prop_Hark_Terminal_Comms01' },
    { name = 'Harkonnen Terminal 2', kind = 'static', bounds = { -60.8, 60.8, -25.7, 51.9, -0.2, 203.2 },
        path = '/Game/Dune/Environment/Props/Hark/Terminals/Meshes/SM_Env_Prop_Hark_Terminal_Comms02.SM_Env_Prop_Hark_Terminal_Comms02' },
    { name = 'Harkonnen Terminal 3', kind = 'static', hums = true, bounds = { -56.8, 56.8, -27.0, 50.7, -0.1, 206.6 },
        path = '/Game/Dune/Environment/Props/Hark/Terminals/Meshes/SM_Env_Prop_Hark_Terminal_Comms03.SM_Env_Prop_Hark_Terminal_Comms03' },
    { name = 'Smuggler Terminal', kind = 'static', hums = true, bounds = { -86.0, 86.0, -39.4, 49.2, -0.1, 210.2 },
        path = '/Game/Dune/Environment/Props/Smug/Terminals/Meshes/SM_Env_Prop_Smug_Terminal_Comms01.SM_Env_Prop_Smug_Terminal_Comms01' },
    { name = 'Atreides Terminal', kind = 'static', hums = true, bounds = { -66.2, 66.2, -35.7, 58.3, 0, 210.9 },
        path = '/Game/Dune/Environment/Props/Atre/Terminals/Meshes/SM_Env_Prop_Atre_Terminal_Comms_01.SM_Env_Prop_Atre_Terminal_Comms_01' },
    { name = 'Urbano Montag', kind = 'character', bank = URBANO, bounds = { -30, 30, -18, 28, 0, 184 },
        path = '/Game/Dune/Characters/BakedCOIs/NamedNPCs/SK_Urbano_Montag_Urbano_Montag_BodyType_1.SK_Urbano_Montag_Urbano_Montag_BodyType_1' },
    -- her mesh is filed as Landsraad Dyvetz; she is Velma Udec (the user, 2026-11-30)
    { name = 'Velma Udec', kind = 'character', bank = VELMA, bounds = { -30, 30, -18, 28, 0, 184 },
        path = '/Game/Dune/Characters/BakedCOIs/NamedNPCs/SK_Landsraad_Dyvetz_Landsraad_Dyvetz_BodyType_2.SK_Landsraad_Dyvetz_Landsraad_Dyvetz_BodyType_2' },
}

-- The speaker hidden inside a terminal wears a banker's body.
M.HIDDEN_BODY = M.LIST[8].path

-- The conversation a model opens, and whether it is spoken aloud.
function M.bank(model) return model.bank or URBANO, model.bank ~= nil end

-- A model's box in the piece's space: { center = { x, y, z }, half = { x, y, z } }, its bounds plus `margin` cm on
-- every side but the floor. For the box the player looks at for the prompt, and a character's invisible collision.
function M.box(model, margin)
    margin = margin or 0
    local b = model.bounds
    local bottom, top = math.max(b[5], 0), b[6] + margin
    return {
        center = { x = (b[1] + b[2]) / 2, y = (b[3] + b[4]) / 2, z = (bottom + top) / 2 },
        half = { x = (b[2] - b[1]) / 2 + margin, y = (b[4] - b[3]) / 2 + margin, z = (top - bottom) / 2 },
    }
end

-- The name an ATM shows (its title and the conversation's speaker): the name given in Manage, else a character's own
-- name, else "ATM".
function M.title(model, customName)
    if customName and customName ~= '' then return customName end
    if model and model.kind == 'character' then return model.name end
    return 'ATM'
end

-- Where a model is in the list by its path (1, the default, for nil, '' or a path no longer in the list).
function M.index(path)
    for i, m in ipairs(M.LIST) do if m.path == path then return i end end
    return 1
end

-- The model with `path` (the default for nil, '' or an unknown path).
function M.get(path) return M.LIST[M.index(path)] end

-- The models as the window (WiseCore's shared window.lua) shows them: { { id = path, name, file = its picture in `folder` } }.
function M.items(folder)
    local items = {}
    for i, m in ipairs(M.LIST) do items[i] = { id = m.path, name = m.name, file = folder .. '/' .. m.path:match('([^/.]+)$') .. '.png' } end
    return items
end

-- An ATM's key: its position, to the centimetre.
function M.key(x, y, z)
    return string.format('%d,%d,%d', math.floor(x + 0.5), math.floor(y + 0.5), math.floor(z + 0.5))
end

-- An ATM seen at `key`: if it stood elsewhere before, it was moved, and its model goes with it. The game keeps a
-- moved piece's actor and entity, so `id` (its entity) tells it is the same ATM. at: { [id] = key } where each ATM was
-- last seen (the caller keeps it); chosen: { [key] = path }. Returns true when chosen changed (to be saved).
function M.follow(chosen, at, id, key)
    local before = at[id]
    at[id] = key
    if not before or before == key then return false end
    local changed = chosen[before] ~= nil or chosen[key] ~= nil
    chosen[key], chosen[before] = chosen[before], nil
    return changed
end

-- models.txt: one "key = path" line per ATM not showing the first model.
function M.parse(text)
    local map = {}
    for line in (text or ''):gmatch('[^\r\n]+') do
        local k, v = line:match('^%s*(%-?%d+,%-?%d+,%-?%d+)%s*=%s*(%S+)%s*$')
        if k then map[k] = v end
    end
    return map
end

function M.serialize(map)
    local keys = {}
    for k, v in pairs(map) do
        if v and v ~= '' and M.index(v) ~= 1 then keys[#keys + 1] = k end
    end
    table.sort(keys)
    local lines = { '; ATM models: each ATM (by its position) and the model it shows, when not the first. Written by the mod.' }
    for _, k in ipairs(keys) do lines[#lines + 1] = k .. ' = ' .. map[k] end
    return table.concat(lines, '\n') .. '\n'
end

return M
