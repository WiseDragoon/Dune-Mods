-- Photographs models in the running game, for the pictures of the looks (the Storage Sorter's and the ATM's). Development only: it is sent
-- through DevBridge by tools/look_pictures.py, which puts `JOB` in front of it and finishes the pictures outside the game:
--   JOB = { dir = 'Z:/folder', width, height (px), models = { { file, path, kind ('character' | 'static'), field (cm across), middle (cm up) } } }
-- Each model stands alone, 60 m over the player, before a camera that sees nothing else, and two or three pictures are written of it (EXR, 16-bit
-- float): <file>.color.exr (lit: a character by a strong lamp of ours at the camera, a terminal only by the light of the moment, so that its
-- screen stands out; the depth is the alpha), of a terminal <file>.base.exr (its own colours without light; the game leaves skin
-- white there, so it is no use for a character) and <file>.normal.exr (which way its surface looks). The rest of the light is made outside the
-- game: the same for all, day or night.
-- Nothing stays in the world: the models and the camera are taken away again, and none of them is ever saved.
-- RULE: check valid(o) before using any object from a property or a lookup. No object is kept between steps, only paths.
local COLOR, BASE, NORMAL = { 'color', 3 }, { 'base', 8 }, { 'normal', 7 } -- ESceneCaptureSource: SceneColorSceneDepth, BaseColor, Normal (the
    -- game's own numbers, read live 2026-12-25: it has one kind more than the engine, so BaseColor is not 7)
local PASSES = { character = { COLOR, NORMAL }, static = { COLOR, BASE, NORMAL } }
local ONLY_LISTED = 2       -- ESceneCapturePrimitiveRenderMode::PRM_UseShowOnlyList
local RGBA16F = 6           -- ETextureRenderTargetFormat::RTF_RGBA16f: with it ExportRenderTarget writes an EXR
local UP, DISTANCE = 6000, 600 -- cm
local SETTLE_MS, STEP_MS = 2500, 150 -- for the textures to come in sharp; between two passes
local IDLE = '/Game/Dune/Animations/Humans/Common/NPC/Dialog/Body/A_Human_NpcDialogue_Confident_Idle.A_Human_NpcDialogue_Confident_Idle'
local TURN = 20             -- degrees the camera stands to the model's side
local LAMP, REACH = 10000, 1000 -- candela, far over any daylight; cm, so it touches nothing below

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function live(o) return o ~= nil and call(function() return o:IsValid() end) == true end
local function find(path) local o = path and call(function() return StaticFindObject(path) end) return live(o) and o or nil end
local function asset(path) local o = call(function() local a = LoadAsset(path) return a end) return live(o) and o or find(path) end
local function pathOf(o) return o:GetFullName():match('^%S+ (.+)$') end
local function need(o, what) if not live(o) then error('no ' .. what, 0) end return o end

local job = { at = 0, done = {}, failed = {} }
S.looks = job -- look_pictures.py reads it

local pawn = need(call(function() return FindFirstOf('DunePlayerController').Pawn end), 'player')
local world = need(pawn:GetWorld(), 'world')
local rendering = need(StaticFindObject('/Script/Engine.Default__KismetRenderingLibrary'), 'rendering library')
local here = pawn:K2_GetActorLocation()
local spot = { X = here.X, Y = here.Y, Z = here.Z + UP }

local function spawn(class, at, yaw)
    return need(world:SpawnActor(need(StaticFindObject(class), class), at, { Pitch = 0, Yaw = yaw, Roll = 0 }), class .. ' made')
end

local target = rendering:CreateRenderTarget2D(pawn, JOB.width, JOB.height, RGBA16F, { R = 0, r = 0, G = 0, g = 0, B = 0, b = 0, A = 0, a = 0 }, false, false, 0, true)
    -- (the last two are the game's own additions: no custom format, linear)
need(target, 'picture surface')
local camera = spawn('/Script/Engine.SceneCapture2D', spot, 0)
do
    local c = need(camera.CaptureComponent2D, 'capture component')
    c.bCaptureEveryFrame = false
    c.bCaptureOnMovement = false
    c.PrimitiveRenderMode = ONLY_LISTED
    c.TextureTarget = target -- (which also keeps it from being freed)
end
job.camera = pathOf(camera)
local lamp = spawn('/Script/Engine.PointLight', spot, 0)
job.lamp = pathOf(lamp)
do
    local c = need(lamp.PointLightComponent, 'lamp component')
    c:SetMobility(2)
    c:SetIntensityUnits(1) -- candela
    c:SetIntensity(0)
    c:SetAttenuationRadius(REACH)
    c:SetCastShadows(false)
end
camera, lamp, target, pawn, world, rendering = nil, nil, nil, nil, nil, nil

local function lens() return need(need(find(job.camera), 'camera').CaptureComponent2D, 'capture component') end

local function takeAway(path)
    local a = find(path)
    if a then a:K2_DestroyActor() end
end

-- The model on its spot, before the camera. Characters and terminals look along their model's +Y: a quarter turn brings that to the camera.
local function stand(model)
    world = need(need(find(job.camera), 'camera'):GetWorld(), 'world')
    local mesh = need(asset(model.path), 'model ' .. model.path)
    local a, c
    if model.kind == 'character' then
        a = spawn('/Script/Engine.SkeletalMeshActor', spot, -90)
        job.model = pathOf(a)
        c = need(a.SkeletalMeshComponent, 'mesh component')
        c:SetMobility(2)
        c.VisibilityBasedAnimTickOption = 0 -- AlwaysTickPoseAndRefreshBones: the player's own camera may not see it
        c:SetSkeletalMeshAsset(mesh)
        c:SetForcedLOD(1) -- the finest
        c:PlayAnimation(need(asset(IDLE), 'standing idle'), true)
        c:SetPosition(0, false)
        c:SetPlayRate(0) -- the same pose for everyone
    else
        a = spawn('/Script/Engine.StaticMeshActor', spot, -90)
        job.model = pathOf(a)
        c = need(a.StaticMeshComponent, 'mesh component')
        c:SetMobility(2)
        c:SetStaticMesh(mesh)
    end
    a:SetActorEnableCollision(false)
    c:PrestreamTextures(30, true, 0)
    c:PrestreamMeshLODs(30)
    world = nil
    local yaw = math.rad(TURN)
    local lamp = need(find(job.lamp), 'lamp')
    lamp.PointLightComponent:SetIntensity(model.kind == 'character' and LAMP or 0)
    for _, o in ipairs({ find(job.camera), lamp }) do
        o:K2_SetActorLocationAndRotation(
            { X = spot.X + DISTANCE * math.cos(yaw), Y = spot.Y + DISTANCE * math.sin(yaw), Z = spot.Z + model.middle },
            { Pitch = 0, Yaw = TURN + 180, Roll = 0 }, false, {}, true)
    end
    local eye = lens()
    eye.FOVAngle = math.deg(2 * math.atan(model.field / 2 / DISTANCE))
    eye:ClearShowOnlyComponents()
    eye:ShowOnlyActorComponents(a, false)
    eye:CaptureScene() -- not kept: a model's fine geometry comes in only once a camera sees it
end

local function shoot(model, pass)
    local eye = lens()
    eye.CaptureSource = pass[2]
    eye:CaptureScene()
    find('/Script/Engine.Default__KismetRenderingLibrary'):ExportRenderTarget(eye, need(eye.TextureTarget, 'picture surface'), JOB.dir,
        model.file .. '.' .. pass[1] .. '.exr')
end

local step
local function later(ms, f, model)
    ExecuteInGameThreadWithDelay(ms, function()
        if S.looks ~= job then return end -- another run has begun
        local ok, err = pcall(f)
        if ok then return end
        job.failed[#job.failed + 1] = (model and model.file or 'camera') .. ': ' .. tostring(err)
        takeAway(job.model)
        job.model = nil
        if model then later(STEP_MS, step) end
    end)
end

step = function()
    job.at = job.at + 1
    local model = JOB.models[job.at]
    if not model or job.stop then
        takeAway(job.camera)
        takeAway(job.lamp)
        job.over = true
        return
    end
    later(0, function()
        stand(model)
        local at = job.at
        local passes = PASSES[model.kind]
        for i, pass in ipairs(passes) do
            later(SETTLE_MS + STEP_MS * i, function()
                if not job.model or job.at ~= at then return end -- it failed at an earlier pass
                shoot(model, pass)
                if i < #passes then return end
                takeAway(job.model)
                job.model = nil
                job.done[#job.done + 1] = model.file
                later(STEP_MS, step)
            end, model)
        end
    end, model)
end
step()
print('photographing ' .. #JOB.models .. ' models')
