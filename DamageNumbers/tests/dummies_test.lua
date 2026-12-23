-- Offline test of DamageNumbers/Scripts/dummies.lua against a fake UE4SS and a fake game, built from what was measured
-- on 2026-11-30: placed Training Dummies (NBS pieces) among build previews and hidden copies; a soldier spawned with
-- deferred spawning (an AI controller unless AutoPossessAI is 0 when it finishes); its health, armor and team; its
-- mesh's rest-pose height (184.1 cm over an origin 2.7 cm under the floor); the dummy model 219.27 cm tall; floats that
-- read 1e12 as 999999995904. Run from the repository root: lua5.4 DamageNumbers/tests/dummies_test.lua
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end
local function near(a, b, eps) return math.abs(a - b) < (eps or 1e-6) end
local function f32(x) return string.unpack('f', string.pack('f', x)) end -- what the game's floats keep

local logs = {}
local function log(s) logs[#logs + 1] = s end
local function logged(text) for _, l in ipairs(logs) do if l:find(text, 1, true) then return true end end return false end

-- ---- objects: UE4SS's methods on null or dead objects crash the game; every such use fails the test ---------------
local touches = {}
local function touched(what) touches[#touches + 1] = what .. debug.traceback('', 3) end
local NULL = setmetatable({}, { __index = function(_, k)
    if k == 'IsValid' then return function() return false end end
    touched('null.' .. tostring(k))
    return function() return NULL end
end })
local byPath, nextAddr = {}, 0x1000
local Base = {}
function Base.IsValid(o) return not o.dead end
function Base.GetAddress(o) if o.dead then touched('dead.GetAddress') end return o.addr end
function Base.GetFullName(o) if o.dead then touched('dead.GetFullName') end return o.cls .. ' ' .. o.path end
function Base.GetFName(o) if o.dead then touched('dead.GetFName') end return { ToString = function() return o.name end } end
function Base.GetClass(o) if o.dead then touched('dead.GetClass') end return o.class or NULL end
local function new(kind, t)
    nextAddr = nextAddr + 0x10
    t.addr = nextAddr
    t.cls = t.cls or 'Object'
    t.name = t.name or ('obj_' .. nextAddr)
    t.path = t.path or ('/Game/Test.Test:PersistentLevel.' .. t.name)
    byPath[t.path] = t
    return setmetatable(t, { __index = function(_, k)
        local v = kind[k] or Base[k]
        if v ~= nil and type(v) == 'function' and t.dead and k ~= 'IsValid' then touched('dead.' .. k) end
        return v
    end })
end
local function named(n) return new({}, { name = n, cls = 'Class', path = '/Script/Test.' .. n }) end

-- ---- the game ------------------------------------------------------------------------------------------------------
local SET_CHARACTER, SET_MITIGATION = named('DuneCharacterAttributeSet'), named('DuneDamageMitigationAttributeSet')
local SMC_CLASS, BLOOD_CLASS = named('StaticMeshComponent'), named('BloodSourceComponent')
local SOLDIER_CLASS = new({}, { name = 'BP_Npc_SoldierBase_Character_Baked_C', cls = 'BlueprintGeneratedClass', path = '/Game/Soldier.Soldier_C' })
local HOSTILE_GE = new({}, { name = 'GE_NPC_Hostile_C', cls = 'BlueprintGeneratedClass', path = '/Game/GE.GE_C' })
local MODEL_MESH = new({ GetBoundingBox = function() return { Max = { Z = 219.27 } } end }, { name = 'SM_Dummy', cls = 'StaticMesh' })
local SKELETAL = new({ GetImportedBounds = function() return { Origin = { Z = 92.05 }, BoxExtent = { Z = 92.05 } } end }, { name = 'SK_Kirab' })

local hostileTeams = { [12] = true } -- the player's attitude toward a team: hostile for these
local spawned, finished, loads = {}, 0, 0
local soldierLoads = true

local function attr(v) return { BaseValue = f32(v), CurrentValue = f32(v) } end
local function vec(x, y, z) return { X = x, Y = y, Z = z } end

local Mesh = {}
function Mesh.GetAnimInstance(m) return m.anim and m.animInstance or NULL end
function Mesh.SetAnimClass(m, c) if c == nil then m.anim = false end end
function Mesh.SetVisibility(m, v) m.visible = v end
function Mesh.SetHiddenInGame(m, h) m.hidden = h end
function Mesh.IsVisible(m) return m.visible and not m.hidden end
function Mesh.SetRelativeScale3D(m, s) m.scale = s.Z end

local Body = {}
function Body.K2_GetActorLocation(b) return vec(b.loc.X, b.loc.Y, b.loc.Z) end
function Body.K2_GetActorRotation(b) return { Pitch = b.rot.Pitch, Yaw = b.rot.Yaw, Roll = b.rot.Roll } end
function Body.K2_SetActorLocationAndRotation(b, l, r) b.loc = vec(l.X, l.Y, l.Z) b.rot = { Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll } b.snaps = b.snaps + 1 end
function Body.K2_DestroyActor(b) b.destroyed = true end
function Body.IsDead(b) return b.killed == true end -- the game's own kill: health untouched
function Body.SetGenericTeamId(b, t) b.team = t.TeamID end
function Body.K2_GetComponentsByClass(b, c) if c == BLOOD_CLASS then return { b.blood } end return {} end

-- A gameplay tag struct: TagName is an FName property. UE4SS's setter reads the value out of an FName object; given a
-- Lua string it reads a null pointer and crashes the game (seen twice, 2026-12-08), so a string here fails the test.
local function xpTag()
    local name = 'XP.Combat.KilledEnemy.NPC'
    return setmetatable({}, {
        __index = function(_, k) if k == 'TagName' then return { ToString = function() return name end } end end,
        __newindex = function(_, k, v)
            if k ~= 'TagName' then return end
            if type(v) == 'table' and v.ToString then name = v:ToString() else touched('FName property set from ' .. type(v)) end
        end,
    })
end

local function makeBody(xf)
    local asc = new({ BP_ApplyGameplayEffectToSelf = function(a, ge) a.effects[#a.effects + 1] = ge end }, { effects = {} })
    local stats = new({}, { class = SET_CHARACTER, CurrentHealth = attr(216), MaxHealth = attr(216) })
    local mitigation = new({}, { class = SET_MITIGATION })
    for _, n in ipairs({ 'DartMitigation', 'HeavyDartMitigation', 'EnergyMitigation', 'ExplosiveMitigation', 'HeatMitigation',
        'MeleeMitigation', 'PhysicalMitigation', 'RadiationMitigation', 'RepairMitigation' }) do
        mitigation[n] = attr(n == 'RepairMitigation' and 1 or 0.44)
    end
    asc.SpawnedAttributes = { { get = function() return stats end }, { get = function() return mitigation end } }
    local body = new(Body, {
        name = 'BP_Npc_SoldierBase_Character_Baked_C_' .. (#spawned + 1), cls = 'BP_Npc_SoldierBase_Character_Baked_C',
        AutoPossessAI = 3, loc = vec(xf.Translation.X, xf.Translation.Y, xf.Translation.Z), rot = { Pitch = 0, Yaw = 0, Roll = 0 },
        team = 255, snaps = 0,
        m_DamageableActorComponent = new({}, { m_bKillable = true, m_bIgnorePersistence = false, m_AbilitySystemComponent = asc,
            m_XPEventTriggeredOnKilled = xpTag() }),
        CapsuleComponent = new({ GetUnscaledCapsuleHalfHeight = function() return 88 end }, {}),
        Mesh = new(Mesh, { SkeletalMesh = SKELETAL, RelativeLocation = vec(0, 0, -90.7), anim = true,
            animInstance = new({}, {}), visible = true, hidden = false, scale = 1 }),
        CharacterMovement = new({ DisableMovement = function(c) c.disabled = true end,
            SetComponentTickEnabled = function(c, on) c.ticking = on end }, { ticking = true }),
        blood = new({}, { m_bIsBloodAvailable = true, m_Amount = 100 }),
        stats = stats, mitigation = mitigation, asc = asc,
    })
    stats.path = body.path .. '.CharacterStats' byPath[stats.path] = stats
    mitigation.path = body.path .. '.MitigationStats' byPath[mitigation.path] = mitigation
    spawned[#spawned + 1] = body
    return body
end

local GS = new({
    BeginDeferredActorSpawnFromClass = function(_, ctx, cls, xf)
        if cls ~= SOLDIER_CLASS then return NULL end
        if not ctx or ctx.dead then touched('spawn in a dead context') end
        return makeBody(xf)
    end,
    FinishSpawningActor = function(_, b)
        finished = finished + 1
        b.controller = b.AutoPossessAI ~= 0 -- an AI controller unless it was switched off before this
        return b
    end,
}, { name = 'Default__GameplayStatics', path = '/Script/Engine.Default__GameplayStatics' })
local PAWN = new({}, { name = 'Player' })
local UTIL = new({ GetTeamAttitudeBetween = function(_, a, b) return hostileTeams[b.team] and 2 or 1 end },
    { name = 'Default__DuneGameplayUtilities', path = '/Script/DuneSandbox.Default__DuneGameplayUtilities' })
byPath['/Script/Engine.StaticMeshComponent'] = SMC_CLASS
byPath['/Script/DuneSandbox.BloodSourceComponent'] = BLOOD_CLASS

-- The placed pieces: a model part under its root, attachable to another actor's capsule.
local Model = {}
function Model.GetCollisionResponseToChannel(m, ch) return m.responses[ch] or 2 end
function Model.SetCollisionResponseToChannel(m, ch, r) m.responses[ch] = r end
function Model.K2_SetWorldLocationAndRotation(m, l, r) m.world = { loc = vec(l.X, l.Y, l.Z), yaw = r.Yaw } end
function Model.K2_AttachToComponent(m, parent, _, l, r, s) m.AttachParent = parent m.rules = { l, r, s } end
local Anchor = {}
function Anchor.K2_GetActorLocation(a) return vec(a.loc.X, a.loc.Y, a.loc.Z) end
function Anchor.K2_GetActorRotation(a) return { Pitch = 0, Yaw = a.yaw, Roll = 0 } end
function Anchor.K2_GetComponentsByClass(a, c) if c == SMC_CLASS then return { a.model } end return {} end
local anchors = {}
local function anchor(id, x, y, z, yaw, o)
    o = o or {}
    -- a WiseCore piece: the CHOAM side table's class, with building type (row) WC_TrainingDummy
    local a = new(Anchor, { name = 'BP_Choam_SideTable_Placeable_C_' .. id, cls = 'BP_Choam_SideTable_Placeable_C',
        loc = vec(x, y, z), yaw = yaw, m_BuildingType = { Name = { ToString = function() return o.row or 'WC_TrainingDummy' end } },
        bHidden = o.hidden or false, m_bIsHologram = o.hologram or false, EntityId = { m_Id = o.entity or id } })
    a.model = new(Model, { name = 'SM_Env_Prop_Hark_SideTable', responses = {}, AttachParent = new({}, { name = 'Root' }) })
    anchors[#anchors + 1] = a
    return a
end

-- ---- UE4SS globals ------------------------------------------------------------------------------------------------
local misses = 0
function StaticFindObject(path)
    local o = byPath[path]
    if o and not o.dead then return o end
    misses = misses + 1
    return NULL
end
function LoadAsset(path) -- two values, as UE4SS gives
    loads = loads + 1
    if path:find('BP_Npc_SoldierBase_Character_Baked_C', 1, true) then return soldierLoads and SOLDIER_CLASS or NULL, true end
    if path:find('GE_NPC_Hostile_C', 1, true) then return HOSTILE_GE, true end
    if path:find('SM_Env_Prop_Eco_Common_Dummy_01', 1, true) then return MODEL_MESH, true end
    return NULL, false
end
function FindAllOf(name)
    if name ~= 'BP_Choam_SideTable_Placeable_C' then return nil end
    local live = {}
    for _, a in ipairs(anchors) do if not a.gone then live[#live + 1] = a end end
    return #live > 0 and live or nil -- UE4SS gives nil when there are none
end
function FindFirstOf(name) if name == 'PlayerController' then return new({}, { Pawn = PAWN }) end return NULL end
local loop, pre, post
function LoopInGameThreadWithDelay(ms, fn) loop = { ms = ms, fn = fn } return 1 end
function RegisterLoadMapPreHook(fn) pre = fn end
function RegisterLoadMapPostHook(fn) post = fn end
NAME_None = { ToString = function() return 'None' end } -- an FName object, as in the game
local function tick(n) for _ = 1, n or 1 do loop.fn() end end

-- ---- the rules ----------------------------------------------------------------------------------------------------
local D = dofile('DamageNumbers/Scripts/dummies.lua')
check(near(D.scale(184.1, -2.7, 219.27), 1.2057, 1e-3), 'body scale: its top meets the model\'s (the 1.20 checked live)')
check(D.scale(0, -2.7, 219) == nil and D.scale(nil, 0, 219) == nil and D.scale(10, 0, 219) == nil, 'no scale from bad sizes')
check(D.mitigation(44) == 0.44 and D.mitigation(-3) == 0 and D.mitigation(140) == 1, 'armor as mitigation')
local sp = D.spot(vec(10, 20, 30), 45)
check(sp.x == 10 and sp.y == 20 and sp.floor == 30 and sp.yaw == 135, 'a body stands on its piece, turned +90 to match the model')
check(not D.off(vec(10, 20, 118), { Pitch = 0, Yaw = 135.2, Roll = 0 }, sp, 88), 'on its spot')
check(D.off(vec(13, 20, 118), { Pitch = 0, Yaw = 135, Roll = 0 }, sp, 88), 'moved 3 cm: off')
check(D.off(vec(10, 20, 118), { Pitch = 0, Yaw = -225, Roll = 0 }, sp, 88) == false, 'the same facing across 360 degrees')
check(D.off(vec(10, 20, 118), { Pitch = 0, Yaw = 140, Roll = 0 }, sp, 88), 'turned 5 degrees: off')

-- ---- start: no pieces ---------------------------------------------------------------------------------------------
D.start({ log = log, armor = 0 })
check(loop and loop.ms == 100, 'its own loop, ten times a second')
tick(25)
check(#spawned == 0 and misses == 0 and loads == 0, 'no pieces: nothing spawned, loaded or looked up')

-- ---- a placed piece, among a build preview, a hidden copy and an unplaced one -------------------------------------
local a1 = anchor(101, 1000, 2000, 300, 30)
anchor(102, 0, 0, 0, 0, { hologram = true })
anchor(103, 0, 0, 0, 0, { hidden = true })
anchor(104, 0, 0, 0, 0, { entity = 0 })
local table1 = anchor(199, 4000, 4000, 300, 0, { row = 'Choam_SideTable_Placeable' }) -- one of the game's side tables
tick(10)
check(#spawned == 1, 'one body, for the placed piece only (not the game\'s own side table, same class)')
check(table1.model.AttachParent.name == 'Root' and table1.model.responses[3] == nil, 'the game\'s side table is left alone')
local b1 = spawned[1]
check(b1.controller == false and finished == 1, 'spawned with no AI controller')
check(b1.m_DamageableActorComponent.m_bKillable == false and b1.m_DamageableActorComponent.m_bIgnorePersistence, 'unkillable, unsaved')
check(b1.m_DamageableActorComponent.m_XPEventTriggeredOnKilled.TagName:ToString() == 'None' and not logged('experience tag'), 'no experience for killing it: the XP tag is None')
check(b1.asc.effects[1] == HOSTILE_GE, 'made hostile (GE_NPC_Hostile)')
check(b1.team == 12, 'on the field soldiers\' team, hostile to the player')
check(b1.stats.CurrentHealth.CurrentValue == 1e12 and b1.stats.MaxHealth.BaseValue == 1e12, 'health 1e12 (current and max)')
check(b1.mitigation.MeleeMitigation.CurrentValue == 0 and b1.mitigation.DartMitigation.BaseValue == 0, 'no armor (the default)')
check(b1.mitigation.RepairMitigation.CurrentValue == f32(1), 'other attributes left alone')
check(b1.CharacterMovement.disabled and b1.CharacterMovement.ticking == false, 'its movement off')
check(b1.blood.m_bIsBloodAvailable == false and b1.blood.m_Amount == 0, 'no blood to harvest')
check(b1.Mesh.anim == false and b1.Mesh.visible == false and b1.Mesh.hidden == true, 'body frozen in its rest pose and hidden')
check(near(b1.Mesh.scale, (219.27 + 2.7) / 184.1), 'body scaled so its head meets the dummy\'s')
check(b1.loc.X == 1000 and b1.loc.Y == 2000 and b1.loc.Z == 388 and b1.rot.Yaw == 120, 'on the piece, facing as the model does')
check(a1.model.responses[3] == 0 and a1.model.responses[18] == 0 and a1.model.responses[20] == 0, 'the model lets Visibility, combat traces and projectiles through')
check(a1.model.responses[12] == 0, 'the model lets flames through')
check(a1.model.responses[2] == nil and a1.model.responses[14] == nil, 'the model still blocks players and the build tool')
check(a1.model.responses[2] == nil, 'and still blocks the rest (players)')
check(a1.model.AttachParent == b1.CapsuleComponent and a1.model.rules[1] == 1, 'the model rides on the body, keeping its place')
check(a1.model.world.loc.X == 1000 and a1.model.world.yaw == 30, 'put back on the piece first')
check(logged('training dummy at 1000, 2000, 300 (body scale 1.21, team 12, armor 0%)'), 'logged')

-- ---- hits: refilled; the game's float of 1e12 is full ---------------------------------------------------------------
b1.stats.CurrentHealth.CurrentValue = f32(5e11)
tick()
check(b1.stats.CurrentHealth.CurrentValue == 1e12, 'refilled after a hit')
b1.stats.CurrentHealth.CurrentValue, b1.stats.CurrentHealth.BaseValue = f32(1e12), f32(1e12)
tick()
check(b1.stats.CurrentHealth.CurrentValue == f32(1e12), 'full as the game keeps it: not written again')

-- ---- moved, turned, shown or animated by the game: put back -------------------------------------------------------
b1.loc = vec(1300, 2000, 520) b1.rot = { Pitch = 10, Yaw = 165, Roll = 0 }
tick()
check(b1.loc.X == 1000 and b1.loc.Z == 388 and b1.rot.Yaw == 120 and b1.rot.Pitch == 0, 'back on its spot and facing')
local snaps = b1.snaps
tick(3)
check(b1.snaps == snaps, 'left alone while on its spot')
b1.Mesh.visible, b1.Mesh.anim = true, true
tick()
check(b1.Mesh.visible == false and b1.Mesh.anim == false, 'hidden and frozen again')

-- ---- the armor setting ----------------------------------------------------------------------------------------------
D.setArmor(44)
check(b1.mitigation.MeleeMitigation.CurrentValue == 0.44 and b1.mitigation.HeavyDartMitigation.BaseValue == 0.44, 'armor 44%')
b1.mitigation.MeleeMitigation.CurrentValue = f32(0.44) b1.mitigation.DartMitigation.CurrentValue = f32(0.44)
tick()
check(b1.mitigation.DartMitigation.CurrentValue == f32(0.44), 'the game\'s float of 0.44 counts as set: not written again')
b1.mitigation.DartMitigation.CurrentValue = f32(0.1) -- something else changed it
tick()
check(b1.mitigation.DartMitigation.CurrentValue == 0.44, 'put back when it drifts')
D.setArmor(0)

-- ---- it dies anyway: replaced ----------------------------------------------------------------------------------------
b1.stats.CurrentHealth.CurrentValue = 0
tick()
check(b1.destroyed and logged('a training dummy died: replacing it'), 'a dead body is removed')
tick(10)
check(#spawned == 2 and not spawned[2].destroyed, 'and replaced within a second')
local b2 = spawned[2]
check(a1.model.AttachParent == b2.CapsuleComponent, 'the model rides on the new body')
check(misses == 0, 'the dead body is never looked up again')

-- ---- killed by the game (a finisher: KillCharacter, health untouched): replaced at once -------------------------------
b2.killed = true
check(b2.stats.CurrentHealth.CurrentValue >= f32(1e12) * 0.999, 'the killed body still reads full health')
tick()
check(b2.destroyed and logged('a training dummy died: replacing it (health'), 'a body the game killed is removed, though its health is full')
tick()
check(#spawned == 3 and not spawned[3].destroyed, 'and replaced on the very next pass, not up to a second later')
check(a1.model.AttachParent == spawned[3].CapsuleComponent, 'the model rides on the replacement')
b2 = spawned[3]

-- ---- the piece moved with the build tool: the body follows -----------------------------------------------------------
a1.loc = vec(1500, 2000, 300) a1.yaw = 90
tick(10)
check(b2.loc.X == 1500 and b2.rot.Yaw == 180, 'the body follows its piece')

-- ---- a team the player is hostile to, if team 12 is not ----------------------------------------------------------------
hostileTeams = { [7] = true }
local a2 = anchor(105, 0, 3000, 300, 0)
tick(10)
local b3 = spawned[#spawned]
check(b3.team == 7 and logged('training dummies join team 7'), 'another hostile team found')
hostileTeams = { [7] = true }

-- ---- a piece removed: its body goes ---------------------------------------------------------------------------------------
a2.gone = true
tick(10)
check(b3.destroyed and D._state.dummies['105'] == nil, 'the body of a removed piece is removed')

-- ---- a world load: everything forgotten; no pass while loading --------------------------------------------------------
local before = #spawned
pre()
for _, b in ipairs(spawned) do b.dead = true end -- the old world's objects are gone
for _, a in ipairs(anchors) do a.dead = true a.gone = true end
tick(20)
check(#spawned == before, 'nothing done while loading')
post()
local a3 = anchor(201, 50, 60, 70, 0)
tick(10)
check(#spawned == before + 1 and spawned[#spawned].team == 7, 'the new world\'s piece gets a body (the team found is kept)')

-- ---- the soldier's class can't be loaded: warned once, nothing else ----------------------------------------------------
soldierLoads = false
local a4 = anchor(202, 0, 0, 0, 0)
local count = #spawned
tick(30)
check(#spawned == count and logged('the soldier class could not be loaded'), 'no class: no body, one warning')
local warnings = 0
for _, l in ipairs(logs) do if l:find('could not be loaded', 1, true) then warnings = warnings + 1 end end
check(warnings == 1, 'warned once')

check(#touches == 0, 'no UE4SS method is ever used on a null or dead object (would crash the game)\n' .. (touches[1] or ''))
print(passed .. ' checks passed')
