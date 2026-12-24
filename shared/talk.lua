-- Talk 1.0 (dune-mods). The canonical copy is shared/talk.lua; WiseCore carries it in Scripts/shared. One of the game's conversations
-- with a character of ours, anywhere: a copy of an NPC is spawned, and the conversation is started with it as the speaker. Found with the
-- ATM (2026-11-30; MODDING-NOTES "Starting it from Lua") and with the Landsraad representatives (2026-12-24):
--   - DialoguePlayerComponent:StartDialogueFromData(speaker, soft pointer to the conversation) starts it, in place when the speaker is one
--     of the game's NPCs. The replies, their conditions and what they do are the game's own.
--   - The copy is spawned with no AI (AutoPossessAI 0), cannot move, touches nothing, and has no talk prompt of its own.
--   - A few characters have no finished body in the files: the game puts it together when it spawns them (live, 2026-12-24, Havadisa
--     Argosaz). Those are ordered from the game's own spawner (T.order) and come a moment later (T.arrived).
--   - A start interrupted by a window opening in the same instant leaves the game's conversations refused until the world is loaded
--     again: T.repair puts that right.
-- The Landsraad Hotline and the ATM use it.
-- RULE: check valid(o) before using any object from a property or a lookup. No object is kept between calls: a speaker is kept by path.
local T = {}

local SCRIPT = '/Script/DuneSandbox.'
T.CLASS = '/Game/Dune/AI/Characters/Npc_Civilian/Characters/BP_Baked_IdleCivilian.BP_Baked_IdleCivilian_C'
T.HALF = 88 -- cm: the civilians' middle stands this high over their feet

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
local function find(path)
    local o = path and call(function() return StaticFindObject(path) end)
    if valid(o) then return o end
end
local function asset(path)
    local o = call(function() local a = LoadAsset(path) return a end) -- LoadAsset gives two values: the first is the object
    if valid(o) then return o end
    return find(path)
end

-- What the game must have for this to work: true, or false and what is missing.
function T.check()
    for _, path in ipairs({ SCRIPT .. 'DialoguePlayerComponent:StartDialogueFromData', SCRIPT .. 'Default__DuneDialogueUtilities',
        '/Script/Engine.Default__KismetSystemLibrary', '/Script/Engine.Default__GameplayStatics' }) do
        if not find(path) then return false, 'the game has no ' .. path end
    end
    return true
end

local function player()
    local pc = call(function() return FindFirstOf('DunePlayerController') end)
    local pawn = valid(pc) and call(function() return pc.Pawn end)
    if valid(pawn) then return pc, pawn end
end

function T.inConversation()
    local _, pawn = player()
    local u = pawn and find(SCRIPT .. 'Default__DuneDialogueUtilities')
    return u ~= nil and call(function() return u:IsPlayerInDialogue(pawn) end) == true
end

-- Whether a conversation can be started now: true, or false and a reason.
function T.free()
    local pc = player()
    if not pc then return false, 'no player' end
    if T.inConversation() then return false, 'already in a conversation' end
    local hud = call(function() return pc.MyHUD end)
    if valid(hud) and valid(call(function() return hud:GetActiveWindow() end)) then return false, 'a window is open' end
    return true
end

-- ---- the speaker ----------------------------------------------------------------------------------------------------
local function still(npc) -- he stays where he is put, in nobody's way
    local move = call(function() return npc.CharacterMovement end)
    if valid(move) then
        call(function() move:DisableMovement() end)
        call(function() move:SetComponentTickEnabled(false) end)
    end
    call(function() npc:SetActorEnableCollision(false) end)
end

-- A character at spot { x, y, z (the feet), yaw (where he looks) } with the body at `model`, called `name`. `context`: an actor of the
-- world. before(npc), if given, gets him before he enters the world. His path, or nil and a reason.
function T.spawn(context, spot, model, name, before)
    local class, body, gs = asset(T.CLASS), asset(model), find('/Script/Engine.Default__GameplayStatics')
    if not (class and gs) then return nil, 'the NPC class could not be loaded' end
    if not body then return nil, 'the body could not be loaded' end
    local q = math.rad(spot.yaw) / 2
    local at = { Translation = { X = spot.x, Y = spot.y, Z = spot.z + T.HALF }, Rotation = { X = 0, Y = 0, Z = math.sin(q), W = math.cos(q) },
        Scale3D = { X = 1, Y = 1, Z = 1 } }
    local npc = call(function() return gs:BeginDeferredActorSpawnFromClass(context, class, at, 1, nil, 1) end)
    if not valid(npc) then return nil, 'the character could not be spawned' end
    call(function() npc.AutoPossessAI = 0 end)
    if before then before(npc) end
    call(function() gs:FinishSpawningActor(npc, at, 1) end)
    if not valid(npc) then return nil, 'the character was gone after spawning' end
    still(npc)
    local mesh = call(function() return npc.Mesh end)
    if not valid(mesh) then
        call(function() npc:K2_DestroyActor() end)
        return nil, 'the character has no body to dress'
    end
    call(function() mesh:SetSkeletalMeshAsset(body) end)
    call(function() mesh:SetHiddenInGame(false, true) end)
    call(function() mesh:SetVisibility(true, true) end)
    call(function() npc.m_Name = FName(name) end)
    return call(function() return npc:GetFullName():match('^%S+ (.+)$') end)
end

-- Orders the character at row `row` (a row name of DT_NPCConfigs_*) from the game's spawner, without a brain. The order, or nil and a
-- reason. He comes a moment later, high over the player, out of sight: T.arrived.
local BUILT, ABOVE, NEAR = 'BP_IdleCivilian_C', 3000.0, 10000 -- the class the game gives them; cm over the player; cm from him at most
function T.order(row)
    local pc = player()
    local class = find(SCRIPT .. 'DuneCheatManager')
    local spawner = pc and class and call(function() return StaticConstructObject(class, pc) end) -- a kept one is garbage collected
    if not valid(spawner) then return nil, 'the game\'s spawner is missing' end
    local known = {}
    for _, a in ipairs(call(function() return FindAllOf(BUILT) end) or {}) do
        if valid(a) then known[a:GetAddress()] = true end
    end
    if not call(function() spawner:SpawnAi(row, 1, false, 0.0, ABOVE) return true end) then return nil, 'the game\'s spawner failed' end
    return { row = row, known = known }
end

-- The path of the character ordered, once he is there with his body on; nil until then.
function T.arrived(order)
    local _, pawn = player()
    local p = pawn and call(function() return pawn:K2_GetActorLocation() end)
    for _, a in ipairs(p and call(function() return FindAllOf(BUILT) end) or {}) do
        if valid(a) and not order.known[a:GetAddress()] and call(function() return a.m_CharacterTemplateName:ToString() end) == order.row then
            local l = call(function() return a:K2_GetActorLocation() end)
            if l and (l.X - p.X) ^ 2 + (l.Y - p.Y) ^ 2 + (l.Z - p.Z) ^ 2 < NEAR ^ 2 then
                still(a)
                local mesh = call(function() return a.Mesh end)
                local body = valid(mesh) and call(function() return mesh.SkeletalMesh end)
                -- his own body is made in memory; until then he may wear one of the files'
                if call(function() return a.bHidden end) == false and valid(body) and body:GetFullName():find('/Engine/Transient', 1, true) then
                    return call(function() return a:GetFullName():match('^%S+ (.+)$') end)
                end
            end
        end
    end
end

-- Puts a speaker at spot { x, y, z (the feet), yaw }.
function T.place(path, spot)
    local npc = find(path)
    return npc ~= nil and call(function()
        return npc:K2_TeleportTo({ X = spot.x, Y = spot.y, Z = spot.z + T.HALF }, { Pitch = 0, Yaw = spot.yaw, Roll = 0 })
    end) == true
end

-- The speaker at `path`, or nil. (A removed one stays valid until the next garbage collection: drop the path when removing it, and every
-- path when a world unloads.)
function T.speaker(path) return find(path) end

function T.remove(path)
    local npc = find(path)
    if npc then call(function() npc:K2_DestroyActor() end) end
end

-- ---- the conversation -----------------------------------------------------------------------------------------------
-- Starts the conversation at `path` with npc as the speaker. before(tree), if given, gets the loaded conversation first. True, or false
-- and a reason. Whether it opened is seen after: T.inConversation, or T.onFailed.
function T.start(npc, path, before)
    local free, why = T.free()
    if not free then return false, why end
    local pc = player()
    local dialogue = call(function() return pc.m_DialoguePlayerComponent end)
    local ksl, tree = find('/Script/Engine.Default__KismetSystemLibrary'), asset(path)
    if not (valid(dialogue) and ksl and tree) then return false, 'the game\'s conversation is missing' end
    local soft = call(function() return ksl:Conv_SoftObjPathToSoftObjRef(ksl:MakeSoftObjectPath(path)) end)
    if not soft then return false, 'the conversation could not be named' end
    if before then before(tree) end
    -- The lines move his mouth through his body's morph targets, which these characters have off until the game has them talk (live,
    -- 2026-12-24: on for the real Lupino Ord, off for a copy of him, whose mouth stayed shut).
    local mesh = call(function() return npc.Mesh end)
    if valid(mesh) then call(function() mesh.bDisableMorphTarget = false end) end
    local ok, err = pcall(function() dialogue:StartDialogueFromData(npc, soft) end)
    if not ok then return false, tostring(err) end
    return true
end

-- f() runs when the game refuses a conversation. False when that cannot be hooked.
function T.onFailed(f)
    return (pcall(RegisterHook, SCRIPT .. 'DialoguePlayerComponent:ServerOnDialogueStartFailed', f, function() end))
end

-- The game's conversation state, stuck after an interrupted start: the player's dialogue component keeps a client and a server state
-- (unreflected bytes right after m_PlayerCharacter: +9 client, +10 server; Idle = 1). Measured 2026-11-30: stuck, they read client 1 and
-- server 3 with no conversation, and every start failed until the server byte was set back to 1. Written only in exactly that state, with
-- WiseCore's native helper. True when repaired; false and a reason otherwise.
function T.repair()
    if not (type(NativeRead) == 'function' and type(NativeWrite) == 'function') then return false, 'no native helper' end
    local pc = player()
    local d = pc and call(function() return pc.m_DialoguePlayerComponent end)
    if not valid(d) then return false, 'no dialogue component' end
    if T.inConversation() or valid(call(function() return d.m_DialogueState end)) then return false, 'a conversation is running' end
    local offset
    call(function()
        d:GetClass():ForEachProperty(function(p)
            if p:GetFName():ToString() == 'm_PlayerCharacter' then offset = p:GetOffset_Internal() end
        end)
    end)
    local base = call(function() return d:GetAddress() end)
    if not (offset and base and base > 0x10000) then return false, 'the component\'s layout is unknown' end
    local raw = call(function() return NativeRead(base + offset + 8, 4) end)
    if type(raw) ~= 'string' or #raw ~= 4 then return false, 'unreadable' end
    local client, server = raw:byte(2), raw:byte(3)
    if client ~= 1 or server < 2 or server > 7 then return false, string.format('state %d/%d is not the stuck one', client, server) end
    if not call(function() return NativeWrite(base + offset + 10, '01') end) then return false, 'the write failed' end
    return true
end

return T
