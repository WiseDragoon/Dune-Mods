-- Research (DevBridge), ATM: test hotkeys for trying the ATM's way at the player's base, far from any banker
-- (2026-11-30). Temporary: DevBridge only, gone after a restart. Install once:
--   tools/bridge.sh ATM/research/atm_hotkeys.lua
--   Ctrl+Shift+Home    a banker NPC copy (no AI, invisible) inside a Faction Console 2 m ahead, and the banker's conversation
--   Ctrl+Shift+End     the same with the NPC copy visible as Urbano Montag (animated), no console
--   Ctrl+Shift+Insert  cleanup: ends a conversation, removes the test actors and stale camera managers, restores walking
-- (version 1 used B, U and X: the game opened its crafting and customization windows too, and an open window closes
-- or refuses the conversation: OnDialogueWindowClosed, ServerOnDialogueStartFailed. Those binds stay registered until
-- a restart: don't press them.)
--   tools/bridge.sh -e 'return S.atm.report()'   balances, bank storage, leftovers
-- Found in Arrakeen (MODDING-NOTES "The bank"): the banker's conversation is the asset DA_Dialogue_nf7w0; the game
-- accepts its deposits, withdrawals and storage with any speaker standing near the player; a speaker that is one of the
-- game's NPCs keeps the scene in place (anything else plays it on a stage at the world origin, under the map); a start
-- on an NPC with no dialogue component fails and leaves the player frozen (movement mode 0) and a camera manager behind.
local TREE = '/Game/Dune/NPCs/Dialogue/Generated/DA_Dialogue_nf7w0.DA_Dialogue_nf7w0'
local NPC_CLASS = '/Game/Dune/AI/Characters/Npc_Civilian/Characters/BP_Baked_IdleCivilian.BP_Baked_IdleCivilian_C'
local URBANO = '/Game/Dune/Characters/BakedCOIs/NamedNPCs/SK_Urbano_Montag_Urbano_Montag_BodyType_1.SK_Urbano_Montag_Urbano_Montag_BodyType_1'
local CONSOLE = '/Game/Dune/Environment/Props/Neut/Console/Meshes/SM_Env_Prop_Neut_Console_FactionTrainer.SM_Env_Prop_Neut_Console_FactionTrainer'
if S.atm and S.atm.version == 2 then return 'already installed' end
S.atm = { installed = true, version = 2, actors = {} }

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function note(t)
    if S.bt and S.bt.mark then pcall(S.bt.mark, 'ATM test: ' .. t) end
    log('[ATM test] ' .. t)
end
local function asset(path) local a = call(function() local x = LoadAsset(path) return x end) if valid(a) then return a end end
local function player()
    local pc = FindFirstOf('DunePlayerController')
    local pawn = valid(pc) and call(function() return pc.Pawn end)
    if valid(pawn) then return pc, pawn end
end
local function inDialogue(pawn)
    local u = StaticFindObject('/Script/DuneSandbox.Default__DuneDialogueUtilities')
    return call(function() return u:IsPlayerInDialogue(pawn) end) == true
end
local function balances(pc)
    local cu = StaticFindObject('/Script/DuneSandbox.Default__CurrencyUtilities')
    local id = { Name = FName('Solaris') }
    return call(function() return cu:GetCurrencyInInventory(pc, id) end), call(function() return cu:GetCurrencyInVirtualWallet(pc, id) end)
end

local function removeActors()
    for _, p in ipairs(S.atm.actors) do
        local a = StaticFindObject(p)
        if valid(a) then pcall(function() a:K2_DestroyActor() end) end
    end
    S.atm.actors = {}
end

-- Leftovers of a conversation that did not end cleanly: only while none is running.
local function cleanup(force)
    local pc, pawn = player()
    if not pawn then return 'no player' end
    if inDialogue(pawn) then
        if not force then return 'in a conversation' end
        pcall(function() FindFirstOf('DialoguePlayerComponent'):EndDialogue() end)
        return 'conversation ended (press again to clean up)'
    end
    removeActors()
    local n = 0
    for _, c in ipairs(FindAllOf('BP_DialogueCameraManager_C') or {}) do
        if valid(c) then pcall(function() c:K2_DestroyActor() end) n = n + 1 end
    end
    local mode = call(function() return pawn.CharacterMovement.MovementMode end)
    if mode == 0 then pcall(function() pawn.CharacterMovement:SetMovementMode(1, 0) end) end
    return string.format('cleaned: %d camera managers, movement mode was %s', n, tostring(mode))
end

local function open(visible)
    local pc, pawn = player()
    if not pawn then return note('no player') end
    if inDialogue(pawn) then return note('already in a conversation') end
    removeActors()
    local l, r = pawn:K2_GetActorLocation(), pawn:K2_GetActorRotation()
    local half = call(function() return pawn.CapsuleComponent:GetScaledCapsuleHalfHeight() end) or 90
    local yaw = math.rad(r.Yaw)
    local x, y, floor = l.X + math.cos(yaw) * 200, l.Y + math.sin(yaw) * 200, l.Z - half
    local face = r.Yaw + 180 -- toward the player
    -- the Faction Console's screen faces its side: turned toward the player at face, it showed 90 degrees clockwise
    -- (the user, 2026-11-30); so its front is local +Y, and it turns 90 degrees back
    local world = pawn:GetWorld()
    if not visible then
        local c = world:SpawnActor(StaticFindObject('/Script/Engine.StaticMeshActor'), { X = x, Y = y, Z = floor }, { Pitch = 0, Yaw = face - 90, Roll = 0 })
        if valid(c) then
            pcall(function() c.StaticMeshComponent:SetMobility(2) end)
            pcall(function() c.StaticMeshComponent:SetStaticMesh(asset(CONSOLE)) end)
            S.atm.actors[#S.atm.actors + 1] = full(c):match('^%S+ (.+)$')
        end
    end
    local cls = asset(NPC_CLASS)
    local gs = StaticFindObject('/Script/Engine.Default__GameplayStatics')
    local q = math.rad(face) / 2
    local xf = { Translation = { X = x, Y = y, Z = floor + 90 }, Rotation = { X = 0, Y = 0, Z = math.sin(q), W = math.cos(q) },
        Scale3D = { X = 1, Y = 1, Z = 1 } }
    local npc = cls and call(function() return gs:BeginDeferredActorSpawnFromClass(pawn, cls, xf, 1, nil, 1) end)
    if not valid(npc) then return note('the NPC could not be spawned') end
    pcall(function() npc.AutoPossessAI = 0 end) -- no AI controller: it just stands
    pcall(function() gs:FinishSpawningActor(npc, xf, 1) end)
    if not valid(npc) then return note('the NPC was gone after spawning') end
    S.atm.actors[#S.atm.actors + 1] = full(npc):match('^%S+ (.+)$')
    local mesh = call(function() return npc.Mesh end)
    if visible then
        pcall(function() mesh:SetSkeletalMeshAsset(asset(URBANO)) end)
    else
        pcall(function() mesh:SetVisibility(false, true) end)
        pcall(function() mesh:SetHiddenInGame(true, true) end)
        pcall(function() npc:SetActorEnableCollision(false) end)
    end
    local ksl = StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
    local soft = ksl:Conv_SoftObjPathToSoftObjRef(ksl:MakeSoftObjectPath(TREE))
    local coins, credit = balances(pc)
    pcall(function() FindFirstOf('DialoguePlayerComponent'):StartDialogueFromData(npc, soft) end)
    note(string.format('%s speaker at %.0f %.0f %.0f; coins %s, credit %s', visible and 'visible Urbano' or 'hidden NPC in a console',
        x, y, floor, tostring(coins), tostring(credit)))
end

local function key(k, fn, label)
    RegisterKeyBind(k, { ModifierKey.CONTROL, ModifierKey.SHIFT }, function()
        ExecuteInGameThread(function()
            local ok, e = pcall(fn)
            if not ok then note(label .. ' error: ' .. tostring(e)) elseif type(e) == 'string' then note(label .. ': ' .. e) end
        end)
    end)
end
key(Key.HOME, function() return open(false) end, 'Ctrl+Shift+Home')
key(Key.END, function() return open(true) end, 'Ctrl+Shift+End')
key(Key.INS, function() return cleanup(true) end, 'Ctrl+Shift+Insert')

function S.atm.report()
    local pc, pawn = player()
    if not pawn then return 'no player' end
    local coins, credit = balances(pc)
    local t = { string.format('coins %s, credit %s, in conversation %s, movement mode %s', tostring(coins), tostring(credit),
        tostring(inDialogue(pawn)), tostring(call(function() return pawn.CharacterMovement.MovementMode end))) }
    for _, c in ipairs(FindAllOf('BP_DialogueCameraManager_C') or {}) do t[#t + 1] = 'camera manager ' .. full(c) end
    for _, p in ipairs(S.atm.actors) do t[#t + 1] = 'test actor ' .. p .. (valid(StaticFindObject(p)) and '' or ' (gone)') end
    local l = pawn:K2_GetActorLocation()
    t[#t + 1] = string.format('player at %.0f %.0f %.0f in %s', l.X, l.Y, l.Z, full(pawn):match('^%S+ ([^:]+)') or '?')
    return table.concat(t, '\n')
end
S.atm.cleanup = cleanup
return 'ATM test hotkeys installed: Ctrl+Shift+Home (console), Ctrl+Shift+End (Urbano), Ctrl+Shift+Insert (cleanup)'
