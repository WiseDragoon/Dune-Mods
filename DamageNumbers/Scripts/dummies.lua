-- Damage Numbers: the Training Dummies. Each placed Training Dummy (a WiseCore piece, WiseCore/pieces.lua: the dummy
-- model on a CHOAM side table's base) gets a body to take the hits: one of the game's soldiers, hidden inside the model.
--
-- How (measured in game through the DevBridge and read in the exe, 2026-11-30; MODDING-NOTES "A training dummy"):
-- - Only characters give damage numbers, and an NPC takes hits only if it owns the gameplay tag
--   `NPC.Hostility.Hostile` (or `Character.Type.NPC.Combat`). Lock-on abilities (Weirding Step) and the area rifle's
--   splash want it on a team hostile to the player too. So the body is a soldier spawned with no AI
--   (`AutoPossessAI` 0 before it finishes spawning), given the game's `GE_NPC_Hostile` effect and a hostile team.
-- - It never dies: `m_bKillable` false did not stop that, so its health is 1e12 (the user's sword hits for
--   millions), refilled on every pass. If it dies anyway, it is replaced: by health at 0, or by the game's own kill (a
--   finisher on a kneeling target calls KillCharacter with the health untouched; the body is then IsDead, health full).
-- - Its armor is the "Training dummy armor" setting: the soldier's eight mitigation attributes, 0.44 each by default.
-- - It never moves: its movement component is switched off, and every pass puts it back on its spot and facing (a
--   gravity grenade still shakes it while it lasts; the user wants that kept).
-- - Its body is hidden, frozen in its rest pose (no animation: hit reactions, fire and poison can't change its shape)
--   and scaled so its head meets the dummy's: shots at the dummy hit the soldier's own hitboxes, headshots included.
--   Its arms stick out of the model, invisibly; the user is fine with that.
-- - No experience from killing it: the tag naming the XP event of a kill is cleared (an FName object, never a string).
-- - No blood to harvest from it.
-- - The piece's model is attached to the body (keeping its place), so it shakes with it, and it lets through
--   Visibility, flames, combat traces and projectiles, so they reach the body; it still blocks the build tool and players.
-- - Never remove bones' physics bodies (HideBoneByName with PBO_Term) on it: that crashed the game.
-- RULE: check valid(o) before using any object from a property, a lookup or a function's return. UE4SS's GetFName,
-- GetClass and GetOuter on a null object crash the game, and pcall cannot catch that. UObjects are never kept between
-- passes: the bodies are kept by path, and looked up again (a hit costs 0.005 ms).
local D = {}

-- A dummy is an actor of its base's game class (shared with the game's CHOAM side tables) whose building type (row) is
-- ours. Both are written into saves: never change them once dummies are placed.
D.ANCHOR = 'BP_Choam_SideTable_Placeable_C'
D.ROW = 'WC_TrainingDummy'
D.MODEL_PART = 'SM_Env_Prop_Hark_SideTable' -- the piece's model part, which WiseCore swaps for the dummy model
D.MODEL = '/Game/Dune/Environment/Props/Ecolabs/Common/Dummy/Meshes/SM_Env_Prop_Eco_Common_Dummy_01.SM_Env_Prop_Eco_Common_Dummy_01'
D.SOLDIER = '/Game/Dune/AI/Characters/Npc_SoldierBase/Characters/BP_Npc_SoldierBase_Character_Baked.BP_Npc_SoldierBase_Character_Baked_C'
D.HOSTILE = '/Game/Dune/Effects/NPC/GE_NPC_Hostile.GE_NPC_Hostile_C'
D.HEALTH = 1e12
D.TEAM = 12 -- the field soldiers' team, hostile to the player; another is searched for if it isn't
D.HOSTILE_ATTITUDE = 2 -- ETeamAttitude::Hostile
D.MITIGATIONS = { 'DartMitigation', 'HeavyDartMitigation', 'EnergyMitigation', 'ExplosiveMitigation', 'HeatMitigation',
    'MeleeMitigation', 'PhysicalMitigation', 'RadiationMitigation' }
-- Collision channels the model lets through: Visibility, the flamethrowers', Trace_Combat, Weapon_Projectile. A flame looks
-- for people on channel 12, then draws a line to each on it too, and burns what that line meets first: the model, before.
D.LET_THROUGH = { 3, 12, 18, 20 }
D.EVERY_MS = 100 -- the bodies are looked after this often
D.SCAN_EVERY = 10 -- passes between looks for placed pieces (once a second)

-- ---- rules (offline-tested) --------------------------------------------------------------------------------------

-- The body's scale so the top of its mesh meets the top of the model. meshTop: the mesh's height over its origin at
-- scale 1; foot: its origin over the floor; top: the model's top over the floor.
function D.scale(meshTop, foot, top)
    if type(meshTop) ~= 'number' or type(foot) ~= 'number' or type(top) ~= 'number' or meshTop <= 0 then return nil end
    local s = (top - foot) / meshTop
    if s > 0.5 and s < 3 then return s end
end

-- An armor setting (percent) as the game's mitigation value.
function D.mitigation(armor) return math.max(0, math.min(100, tonumber(armor) or 0)) / 100 end

-- Where a piece's body stands: the piece's place (its pivot is on the floor), facing as its model does. The soldier's
-- mesh sits turned -90 degrees in its actor, so the body turns +90 to line it up with the model.
function D.spot(at, yaw) return { x = at.X, y = at.Y, floor = at.Z, yaw = yaw + 90 } end

-- Whether a body has left its spot (moved over 2 cm, or turned).
function D.off(at, rot, spot, half)
    local dyaw = math.abs(((rot.Yaw - spot.yaw) + 180) % 360 - 180)
    return math.abs(at.X - spot.x) + math.abs(at.Y - spot.y) + math.abs(at.Z - (spot.floor + half)) > 2
        or dyaw > 0.5 or math.abs(rot.Pitch) > 0.5 or math.abs(rot.Roll) > 0.5
end

-- Whether a piece moved (so its body must follow).
function D.moved(a, b)
    return not a or math.abs(a.x - b.x) + math.abs(a.y - b.y) + math.abs(a.floor - b.floor) > 0.5
        or math.abs(((a.yaw - b.yaw) + 180) % 360 - 180) > 0.1
end

-- ---- the game's side ---------------------------------------------------------------------------------------------
local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function pathOf(o) local n = call(function() return o:GetFullName() end) return n and n:match('^%S+ (.+)$') end
local function addressOf(o) return call(function() return o:GetAddress() end) end
local function nameOf(o) if valid(o) then return call(function() return o:GetFName():ToString() end) end end
local function find(path)
    if not path then return nil end
    local o = call(function() return StaticFindObject(path) end)
    if valid(o) then return o end
end
local function v3(x, y, z) return { X = x, Y = y, Z = z } end
local function each(list, fn) -- a UE4SS array: a Lua table of wrappers, or a TArray
    if type(list) == 'table' then
        for _, e in ipairs(list) do fn(e.get and call(function() return e:get() end) or e) end
    elseif list ~= nil then
        pcall(function() list:ForEach(function(_, e) fn(e:get()) end) end)
    end
end

local state = { dummies = {}, armor = 0, passes = 0, loading = false, team = nil, failed = {} }
local log = function() end
local function warnOnce(key, text)
    if state.failed[key] then return end
    state.failed[key] = true
    log(text)
end

-- Native classes and default objects are found once and kept: the engine never frees them.
local kept = {}
local function static(path)
    if kept[path] == nil then kept[path] = find(path) or false end -- a miss is kept too: each costs 35 ms
    return kept[path] or nil
end
-- Assets (the soldier's class, the effect, the model): loaded when first needed; LoadAsset gives two values.
local function asset(path)
    local o = call(function() local a = LoadAsset(path) return a end)
    if valid(o) then return o end
end

local function attributeSet(body, className)
    local asc = call(function() return body.m_DamageableActorComponent.m_AbilitySystemComponent end)
    if not valid(asc) then return nil end
    local found
    each(call(function() return asc.SpawnedAttributes end), function(s)
        if not found and valid(s) and nameOf(call(function() return s:GetClass() end)) == className then found = s end
    end)
    return found
end

local function refill(stats)
    return pcall(function()
        stats.MaxHealth.BaseValue = D.HEALTH stats.MaxHealth.CurrentValue = D.HEALTH
        stats.CurrentHealth.BaseValue = D.HEALTH stats.CurrentHealth.CurrentValue = D.HEALTH
    end)
end

local function setArmor(mitigation)
    local value = D.mitigation(state.armor)
    for _, name in ipairs(D.MITIGATIONS) do
        pcall(function() mitigation[name].BaseValue = value mitigation[name].CurrentValue = value end)
    end
end

local function hideBody(body)
    local mesh = call(function() return body.Mesh end)
    if not valid(mesh) then return end
    if valid(call(function() return mesh:GetAnimInstance() end)) then pcall(function() mesh:SetAnimClass(nil) end) end
    pcall(function() mesh:SetVisibility(false, true) end)
    pcall(function() mesh:SetHiddenInGame(true, true) end)
end

local function localPawn()
    local pc = call(function() return FindFirstOf('PlayerController') end)
    if not valid(pc) then return nil end
    local pawn = call(function() return pc.Pawn end)
    if valid(pawn) then return pawn end
end

-- A team the player is hostile to: D.TEAM, else the first such team (searched once).
local function joinHostileTeam(body)
    local util = static('/Script/DuneSandbox.Default__DuneGameplayUtilities')
    local pawn = localPawn()
    local function try(team)
        pcall(function() body:SetGenericTeamId({ TeamID = team }) end)
        if not util or not pawn then return true end -- can't check: keep it
        return call(function() return util:GetTeamAttitudeBetween(pawn, body) end) == D.HOSTILE_ATTITUDE
    end
    if try(state.team or D.TEAM) then state.team = state.team or D.TEAM return true end
    for team = 0, 254 do
        if try(team) then state.team = team log('training dummies join team ' .. team) return true end
    end
    warnOnce('team', 'no team hostile to the player found: lock-on abilities may skip the training dummies')
    return false
end

-- The model's top over the floor, from the model's mesh.
local modelTop
local function topOfModel()
    if modelTop then return modelTop end
    local mesh = asset(D.MODEL)
    local top = mesh and call(function() return mesh:GetBoundingBox().Max.Z end)
    if type(top) == 'number' and top > 0 then modelTop = top end
    return modelTop
end

-- The body's scale, so its head meets the dummy's (its rest pose is the mesh's own, from the asset's bounds).
local function fit(body)
    local mesh = call(function() return body.Mesh end)
    local sk = valid(mesh) and call(function() return mesh.SkeletalMesh end)
    if not valid(sk) then return nil end
    local b = call(function() return sk:GetImportedBounds() end)
    local meshTop = b and call(function() return b.Origin.Z + b.BoxExtent.Z end)
    local half = call(function() return body.CapsuleComponent:GetUnscaledCapsuleHalfHeight() end)
    local relZ = call(function() return mesh.RelativeLocation.Z end)
    local s = D.scale(meshTop, (relZ and half) and (relZ + half) or nil, topOfModel())
    if s then pcall(function() mesh:SetRelativeScale3D(v3(s, s, s)) end) end
    return s
end

-- A new body on a spot, set up as above. Returns its path (nil if it couldn't be made).
local function makeBody(anchor, spot)
    local cls = asset(D.SOLDIER)
    local gs = static('/Script/Engine.Default__GameplayStatics')
    if not cls or not gs then warnOnce('class', 'training dummies: the soldier class could not be loaded') return nil end
    local r = math.rad(spot.yaw) / 2
    local xf = { Translation = v3(spot.x, spot.y, spot.floor + 88), Rotation = { X = 0, Y = 0, Z = math.sin(r), W = math.cos(r) },
        Scale3D = v3(1, 1, 1) }
    local body = call(function() return gs:BeginDeferredActorSpawnFromClass(anchor, cls, xf, 1, nil, 1) end)
    if not valid(body) then warnOnce('spawn', 'training dummies: a body could not be spawned') return nil end
    pcall(function() body.AutoPossessAI = 0 end) -- no AI controller
    local dc = call(function() return body.m_DamageableActorComponent end)
    if valid(dc) then pcall(function() dc.m_bKillable = false dc.m_bIgnorePersistence = true end) end
    pcall(function() gs:FinishSpawningActor(body, xf, 1) end)
    if not valid(body) then return nil end
    -- No experience for killing it: a kill pays the XP event named by this tag (XP.Combat.KilledEnemy.NPC, 20 XP); None pays
    -- none. The value must be an FName object: UE4SS reads a Lua string there as a null pointer and crashes the game.
    if valid(dc) then
        pcall(function() dc.m_XPEventTriggeredOnKilled.TagName = NAME_None end)
        if call(function() return dc.m_XPEventTriggeredOnKilled.TagName:ToString() end) ~= 'None' then
            warnOnce('xp', 'training dummies: the experience tag could not be cleared: killing one may give experience')
        end
    end
    local hostile = asset(D.HOSTILE)
    local asc = valid(dc) and call(function() return dc.m_AbilitySystemComponent end)
    if hostile and valid(asc) then pcall(function() asc:BP_ApplyGameplayEffectToSelf(hostile, 1.0, {}) end) end
    joinHostileTeam(body)
    local stats = attributeSet(body, 'DuneCharacterAttributeSet')
    if stats then refill(stats) end
    local mitigation = attributeSet(body, 'DuneDamageMitigationAttributeSet')
    if mitigation then setArmor(mitigation) end
    local move = call(function() return body.CharacterMovement end)
    if valid(move) then
        pcall(function() move:DisableMovement() end)
        pcall(function() move:SetComponentTickEnabled(false) end)
    end
    local bloodClass = static('/Script/DuneSandbox.BloodSourceComponent')
    each(bloodClass and call(function() return body:K2_GetComponentsByClass(bloodClass) end), function(b)
        if valid(b) then pcall(function() b.m_bIsBloodAvailable = false b.m_Amount = 0 end) end
    end)
    hideBody(body)
    local s = fit(body)
    -- put it exactly on its spot (the capsule's own half height)
    local half = call(function() return body.CapsuleComponent:GetUnscaledCapsuleHalfHeight() end) or 88
    pcall(function() body:K2_SetActorLocationAndRotation(v3(spot.x, spot.y, spot.floor + half), { Pitch = 0, Yaw = spot.yaw, Roll = 0 }, false, {}, true) end)
    log(string.format('training dummy at %.0f, %.0f, %.0f (body scale %s, team %s, armor %d%%)', spot.x, spot.y, spot.floor,
        s and string.format('%.2f', s) or 'NOT SET', tostring(state.team), state.armor))
    return pathOf(body), stats and pathOf(stats), mitigation and pathOf(mitigation)
end

local function destroy(path)
    local body = find(path)
    if body then pcall(function() body:K2_DestroyActor() end) end
end

-- The piece's model: let weapons through, back on the piece's place, and attached to the body (keeping its place).
local function rideOn(anchor, body)
    local smc = static('/Script/Engine.StaticMeshComponent')
    local model
    each(smc and call(function() return anchor:K2_GetComponentsByClass(smc) end), function(c)
        if not model and nameOf(c) == D.MODEL_PART then model = c end
    end)
    if not model then warnOnce('model', 'training dummies: the piece has no ' .. D.MODEL_PART) return end
    if call(function() return model:GetCollisionResponseToChannel(D.LET_THROUGH[1]) end) ~= 0 then
        for _, ch in ipairs(D.LET_THROUGH) do pcall(function() model:SetCollisionResponseToChannel(ch, 0) end) end
    end
    local capsule = call(function() return body.CapsuleComponent end)
    if not valid(capsule) then return end
    local parent = call(function() return model.AttachParent end)
    if valid(parent) and addressOf(parent) == addressOf(capsule) then return end
    local at, rot = call(function() return anchor:K2_GetActorLocation() end), call(function() return anchor:K2_GetActorRotation() end)
    if at and rot then pcall(function() model:K2_SetWorldLocationAndRotation(at, rot, false, {}, true) end) end
    pcall(function() model:K2_AttachToComponent(capsule, NAME_None, 1, 1, 1, false) end)
end

-- Placed dummies only: the game also keeps hidden copies, the build preview is one with m_bIsHologram, and the game's
-- own side tables share the class (another row).
local function placedKey(a)
    if not valid(a) then return nil end
    if call(function() return a.m_BuildingType.Name:ToString() end) ~= D.ROW then return nil end
    if call(function() return a.bHidden end) or call(function() return a.m_bIsHologram end) then return nil end
    local id = call(function() return a.EntityId.m_Id end)
    if id and id ~= 0 then return tostring(id) end
end

-- Once a second: a body for every placed piece, following it if it moved; bodies of pieces gone are removed.
local function scan()
    local seen = {}
    for _, a in ipairs(call(function() return FindAllOf(D.ANCHOR) end) or {}) do
        local key = placedKey(a)
        local at = key and call(function() return a:K2_GetActorLocation() end)
        local rot = key and call(function() return a:K2_GetActorRotation() end)
        if at and rot then
            seen[key] = true
            local d = state.dummies[key] or {}
            state.dummies[key] = d
            local spot = D.spot(at, rot.Yaw)
            if D.moved(d.spot, spot) then d.spot = spot end
            local body = find(d.body)
            if not body then
                d.body, d.stats, d.mitigation = makeBody(a, d.spot)
                body = find(d.body)
            end
            if body then rideOn(a, body) end
        end
    end
    for key, d in pairs(state.dummies) do
        if not seen[key] then
            destroy(d.body)
            state.dummies[key] = nil
        end
    end
end

-- Every pass: each body full of health, armored as set, hidden and still, on its spot; replaced if it died.
local function guard(d)
    local body = find(d.body)
    if not body then d.body = nil return end
    local stats = find(d.stats)
    local hp = stats and call(function() return stats.CurrentHealth.CurrentValue end)
    -- Dead by health, or dead by the game's own kill (2026-12-08: a finisher on a kneeling target calls KillCharacter, health
    -- untouched): the body then reads full health, IsDead true, its capsule off, and lies there as a corpse for two minutes.
    local dead = call(function() return body:IsDead() end) == true
    if dead or (type(hp) == 'number' and hp <= 0) then
        log(string.format('a training dummy died: replacing it (health %s, IsDead %s)', tostring(hp), tostring(dead)))
        d.body = nil
        pcall(function() body:K2_DestroyActor() end)
        state.passes = 0 -- the next pass looks over the pieces: the new body is up in 0.1 s, not up to a second
        return
    end
    if stats and type(hp) == 'number' and hp < D.HEALTH * 0.999 then refill(stats) end -- the game's floats: 1e12 reads 999999995904
    local mitigation = find(d.mitigation)
    local armor = mitigation and call(function() return mitigation[D.MITIGATIONS[1]].CurrentValue end)
    if type(armor) == 'number' and math.abs(armor - D.mitigation(state.armor)) > 1e-4 then
        setArmor(mitigation)
    end
    local mesh = call(function() return body.Mesh end)
    if valid(mesh) and (call(function() return mesh:IsVisible() end) or valid(call(function() return mesh:GetAnimInstance() end))) then
        hideBody(body)
    end
    local at, rot = call(function() return body:K2_GetActorLocation() end), call(function() return body:K2_GetActorRotation() end)
    local half = call(function() return body.CapsuleComponent:GetUnscaledCapsuleHalfHeight() end)
    if at and rot and half and d.spot and D.off(at, rot, d.spot, half) then
        pcall(function()
            body:K2_SetActorLocationAndRotation(v3(d.spot.x, d.spot.y, d.spot.floor + half), { Pitch = 0, Yaw = d.spot.yaw, Roll = 0 }, false, {}, true)
        end)
    end
end

local function pass()
    if state.loading then return end
    state.passes = state.passes + 1
    if state.passes % D.SCAN_EVERY == 1 then scan() end
    for _, d in pairs(state.dummies) do guard(d) end
end

-- The armor setting, for every body (now and to come).
function D.setArmor(armor)
    state.armor = math.max(0, math.min(100, tonumber(armor) or 0))
    for _, d in pairs(state.dummies) do
        local mitigation = find(d.mitigation)
        if mitigation then setArmor(mitigation) end
    end
end

-- Starts looking after the dummies: its own loop, and a fresh start at every world load (the bodies go with the world).
function D.start(opts)
    opts = opts or {}
    log = opts.log or log
    state.armor = math.max(0, math.min(100, tonumber(opts.armor) or 0))
    if type(RegisterLoadMapPreHook) == 'function' and type(RegisterLoadMapPostHook) == 'function' then
        RegisterLoadMapPreHook(function() state.loading = true state.dummies = {} state.passes = 0 end)
        RegisterLoadMapPostHook(function() state.loading = false end)
    end
    local lastError, errors = nil, 0
    LoopInGameThreadWithDelay(D.EVERY_MS, function()
        local ok, err = pcall(pass)
        if not ok then
            errors = errors + 1
            if err ~= lastError or errors % 600 == 1 then log('training dummies: error (' .. errors .. '): ' .. tostring(err)) end
            lastError = err
        end
    end)
end

D._state = state -- for the offline tests
return D
