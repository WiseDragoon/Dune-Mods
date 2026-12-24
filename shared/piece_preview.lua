-- Piece preview 1.0 (dune-mods). The canonical copy is shared/piece_preview.lua; WiseCore carries it in Scripts/shared.
-- The whole of a piece in its build preview. The game's own preview shows the piece's model (its SM_Base) and nothing of what its mod
-- adds to a placed one. While the player holds the piece out, those other parts are drawn here as ghosts (ghost.lua: StaticMeshActors
-- in the game's translucent build material), laid on the preview's model, so they follow it as it glides and turns.
-- The Landsraad Hotline uses it. It was made for the Vehicle Service Crane: Storage Sorter's Scripts/cranepreview.lua is this code for
-- one piece, and goes at that mod's next change.
--
-- The parts are props, and a preview draws without Nanite: their meshes must have been loaded with their non-Nanite geometry.
-- WiseCore does that at the main menu for the piece's `previewMeshes` (WiseCore/pieces.lua); a mesh something else loaded first
-- draws nothing (WiseCore logs it).
--
-- Cost: with no preview out, a player lookup 4 times a second (0.3 ms); with one, per frame a few field reads, and the ghosts moved
-- when the preview moved.
-- RULE: check valid(o) before using any object from a property or a lookup (a method call on a null object crashes the game).
local M = {}

local LOOK_MS = 250        -- a preview of the piece is looked for this often
local RETRY_S = 2          -- a layout that could not be made (a mesh would not load) is tried again after this long
local HIDE_GRACE_S = 0.25  -- the game's preview hidden this long hides the ghosts (a flicker of one frame does not)

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function vec(v)
    if v == nil then return nil end
    local x, y, z = call(function() return v.X end), call(function() return v.Y end), call(function() return v.Z end)
    if type(x) == 'number' and type(y) == 'number' and type(z) == 'number' then return { x = x, y = y, z = z } end
end

-- The ghosts' tiles for a piece whose model (its SM_Base) stands at model = { x, y, z, yaw, scale } in the world: each part of the
-- layout ({ mesh, at, yaw, roll, scale }: the model's frame) turned with the model, its offset in the model's own scale, as a
-- component attached to it would be. Tiles for the ghost: { mesh, x, y, z, yaw, roll, scale }.
function M.tiles(layout, model)
    local r = math.rad(model.yaw)
    local c, s = math.cos(r), math.sin(r)
    local tiles = {}
    for i, part in ipairs(layout) do
        local x, y, z = part.at[1] * model.scale, part.at[2] * model.scale, part.at[3] * model.scale
        tiles[i] = { mesh = part.mesh, x = model.x + c * x - s * y, y = model.y + s * x + c * y, z = model.z + z,
            yaw = model.yaw + part.yaw, roll = part.roll, scale = model.scale * part.scale }
    end
    return tiles
end

-- opts.ghosts: the shared ghost.lua, loaded (handler, placeable, verdict, new); opts.row: the piece's row; opts.layout(): its parts, or nil
-- and a reason; opts.log(text); opts.silent: ghosts the game plays no hum beside (ghost.lua).
function M.install(opts)
    local ghosts = opts.ghosts
    local ghost = ghosts.new(opts.log, { silent = opts.silent })
    local S = { path = nil, running = false, key = nil, layoutFailedAt = nil, layoutTold = false, told = false, errors = 0,
        hiddenAt = nil, hiding = false, hiddenTold = false }

    -- One frame while a preview of the piece is out. Returns false once there is none.
    local function pass()
        local h = S.path and call(function() return StaticFindObject(S.path) end)
        if not valid(h) then
            ghost.forget() -- the handler is gone: the world is, and the ghosts with it
            return false
        end
        local brush, hologram, row = ghosts.placeable(h)
        if not brush or row ~= opts.row then
            ghost.hide()
            return false
        end
        local pawn = call(function() return h:GetOwner() end)
        local model = call(function() return hologram.SM_Base end)
        -- the spot refused (the game's own verdict: "Not enough support"...) or the game's preview hidden: the ghosts go too, after a moment.
        -- The verdict is the one that fires in game (live 2026-12-13: the hidden flags alone never did, a refused spot leaves the preview drawn red)
        local hidden = ghosts.verdict() == false
            or (valid(model) and (call(function() return hologram.bHidden end) == true or call(function() return model:IsVisible() end) == false))
        if hidden then
            S.hiddenAt = S.hiddenAt or os.clock()
            if not S.hiding and os.clock() - S.hiddenAt >= HIDE_GRACE_S then
                S.hiding, S.key = true, nil
                ghost.hide()
                if not S.hiddenTold then S.hiddenTold = true opts.log('preview: the game refuses the spot or hides its preview, so the other parts are hidden too') end
            end
            return true
        end
        S.hiddenAt, S.hiding = nil, false
        local where = valid(model) and vec(call(function() return model:K2_GetComponentLocation() end))
        local turn = valid(model) and call(function() return model:K2_GetComponentRotation() end)
        local size = valid(model) and vec(call(function() return model:K2_GetComponentScale() end))
        local yaw = turn and call(function() return turn.Yaw end)
        if not (valid(pawn) and where and size and type(yaw) == 'number') then return true end -- not on its feet yet: next frame
        local key = string.format('%.2f %.2f %.2f %.2f %.4f', where.x, where.y, where.z, yaw, size.x)
        if key == S.key then return true end -- nothing moved
        if S.layoutFailedAt and os.clock() - S.layoutFailedAt < RETRY_S then return true end
        local layout, why = opts.layout()
        if not layout then
            S.layoutFailedAt = os.clock()
            if not S.layoutTold then S.layoutTold = true opts.log('preview: the parts could not be laid out, only the model shows: ' .. tostring(why)) end
            return true
        end
        S.layoutFailedAt = nil
        local shown, drawn, more = pcall(ghost.show, pawn, h, M.tiles(layout, { x = where.x, y = where.y, z = where.z, yaw = yaw, scale = size.x }))
        if shown and drawn then
            if not S.told then S.told = true opts.log('preview: all ' .. #layout .. ' other parts are shown') end
            if more then key = nil end -- a ghost with more to show: asked again next frame
        elseif not shown then
            S.errors = S.errors + 1
            if S.errors == 1 then opts.log('preview error: ' .. tostring(drawn)) end
        end
        S.key = key -- a failure is not asked again until the preview moves
        return true
    end

    -- Looks for a preview of the piece 4 times a second; while one is out, a pass every frame.
    LoopInGameThreadWithDelay(LOOK_MS, function()
        if S.running then return end
        local h = call(ghosts.handler)
        if not h then return end
        local brush, _, row = ghosts.placeable(h)
        if not brush or row ~= opts.row then return end
        S.path = call(function() return h:GetFullName():match('^%S+ (.+)$') end)
        if not S.path then return end
        S.running, S.key, S.hiddenAt, S.hiding = true, nil, nil, false
        local handle
        handle = LoopInGameThreadWithDelay(1, function()
            if not S.running then return end
            local ok, more = pcall(pass)
            if not ok then
                S.errors = S.errors + 1
                if S.errors == 1 then opts.log('preview error: ' .. tostring(more)) end
                pcall(ghost.hide)
            end
            if not (ok and more) then
                S.running, S.path = false, nil
                pcall(CancelDelayedAction, handle)
            end
        end)
    end)
end

return M
