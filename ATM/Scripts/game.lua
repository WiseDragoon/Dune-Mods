-- ATM: the game side (UE4SS Lua, game thread only). Everything here was found or measured live on 2026-11-30, at the
-- banker in Arrakeen and at the user's base (MODDING-NOTES, "The bank"):
--   - A banker's options are its conversation: the asset DA_Dialogue_nf7w0 of Urbano Montag ("Welcome. Would you like to deposit or
--     withdraw Solaris?": Deposit / Withdraw, each with "Select amount" (the game's amount box) and "... all", "I just
--     want to store some items." (the bank storage window), the lore, Goodbye). Its events do the work, and the game
--     checks them against the conversation's speaker (PlayerActionDepositSolaris.m_TargetActor): it must be valid and
--     near the player, and the player in a banker's conversation with it. Any speaker passes: deposits, withdrawals and
--     the storage all worked at the user's base, far from any banker.
--   - Velma Udec has one of her own, DA_Dialogue_smwql, with the same options (models.lua).
-- The speaker, the start of a conversation and the repair of a stuck one are shared/talk.lua's (WiseCore's Scripts/shared).
-- RULE: check valid(o) before using any object from a property, a lookup or a function's return (UE4SS's GetFName,
-- GetClass and GetOuter on a null object crash the game, and pcall cannot catch that). No UObject is kept between
-- passes: speakers are kept by path and looked up again (a hit costs 0.005 ms; a miss 35 ms, so a path is dropped as
-- soon as its speaker is gone).
local G = {}

local SCRIPT = '/Script/DuneSandbox.'
-- An ATM is a WiseCore piece (WiseCore/pieces.lua): an actor of its base's game class whose building type (its row)
-- is ours. Both names are written into saves (class and building_type): never change them once ATMs are placed.
G.ATM_CLASS = 'BP_SpiceSiloContainer_C' -- the Small Storage Container's class, shared with the game's containers
G.ATM_ROW = 'WC_ATM'
G.CUBE = '/Engine/BasicShapes/Cube.Cube' -- 100 cm, centred: a character's invisible collision
G.PROMPT_MARGIN = 5 -- cm around the model for the box the player looks at

local models -- Scripts/models.lua (G.init)
local talk   -- shared/talk.lua (G.init)

local function call(f)
    local ok, v = pcall(f)
    if ok then return v end
    return nil
end
G.call = call

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end
G.valid = valid

local function find(path)
    if path == nil then return nil end
    local o = call(function() return StaticFindObject(path) end)
    if valid(o) then return o end
    return nil
end

local function pathOf(o)
    local n = call(function() return o:GetFullName() end)
    return n and n:match('^%S+ (.+)$') or nil
end
G.find, G.pathOf = find, pathOf

local function nameOf(o)
    if not valid(o) then return nil end
    return call(function() return o:GetFName():ToString() end)
end

-- Native classes and default objects never go away: found once (a miss is kept too, each costs 35 ms).
local kept = {}
local function static(path)
    if kept[path] == nil then kept[path] = find(path) or false end
    return kept[path] or nil
end

-- An asset, loaded if needed (LoadAsset gives two values: the first is the object).
local function asset(path)
    local o = call(function() local a = LoadAsset(path) return a end)
    if valid(o) then return o end
    return find(path)
end

local function vec(x, y, z) return { X = x, Y = y, Z = z } end
local NO_TURN = { Pitch = 0, Yaw = 0, Roll = 0 }

-- Sets the module up; false and a reason if the game lacks what it needs.
function G.init(m, t)
    models, talk = m, t
    G.inConversation, G.speaker, G.removeSpeaker = talk.inConversation, talk.speaker, talk.remove
    G.repairConversations, G.onStartFailed = talk.repair, talk.onFailed
    if not static(SCRIPT .. 'Default__CurrencyUtilities') then return false, 'the game has no currency utilities' end
    return talk.check()
end

-- ---- the player ---------------------------------------------------------------------------------------------------
function G.player()
    local pc = call(function() return FindFirstOf('DunePlayerController') end)
    if not valid(pc) then return nil end
    local pawn = call(function() return pc.Pawn end)
    if not valid(pawn) then return nil end
    return pc, pawn
end

-- The player's carried and banked Solaris (for the log).
function G.solaris()
    local pc = G.player()
    local cu = static(SCRIPT .. 'Default__CurrencyUtilities')
    if not (pc and cu) then return nil end
    local id = { Name = FName('Solaris') }
    return call(function() return cu:GetCurrencyInInventory(pc, id) end), call(function() return cu:GetCurrencyInVirtualWallet(pc, id) end)
end

-- ---- the ATMs -----------------------------------------------------------------------------------------------------
-- The placed ATMs: { actor, entity, x, y, z, yaw }. The build preview (m_bIsHologram) and the hidden copies the game
-- makes (at the world's origin, with no entity and no base) are left out.
-- Whether an actor of the ATM's class is an ATM (and not one of the game's Small Storage Containers).
local function ourRow(a) return call(function() return a.m_BuildingType.Name:ToString() end) == G.ATM_ROW end

function G.atms()
    local list = {}
    for _, a in ipairs(call(function() return FindAllOf(G.ATM_CLASS) end) or {}) do
        if valid(a) and ourRow(a) and not call(function() return a.m_bIsHologram end) and not call(function() return a.bHidden end) then
            local entity = call(function() return a.EntityId.m_Id end)
            local totem = call(function() return a.m_TotemOwnerEntityId.m_Id end)
            local l = call(function() return a:K2_GetActorLocation() end)
            local r = call(function() return a:K2_GetActorRotation() end)
            if l and r and ((entity and entity ~= 0) or (totem and totem ~= 0)) then
                list[#list + 1] = { actor = a, entity = (entity and entity ~= 0) and entity or nil, x = l.X, y = l.Y, z = l.Z,
                    yaw = r.Yaw }
            end
        end
    end
    return list
end

-- The ATM record for one actor (as G.atms gives them), or nil if it is not a placed ATM.
function G.atmOf(actor)
    local addr = valid(actor) and call(function() return actor:GetAddress() end)
    if not addr then return nil end
    for _, atm in ipairs(G.atms()) do
        if call(function() return atm.actor:GetAddress() end) == addr then return atm end
    end
    return nil
end

function G.isAtm(actor)
    return nameOf(call(function() return actor:GetClass() end)) == G.ATM_CLASS and ourRow(actor)
end

-- The ATM's prompt lines (interaction classes, in order), and room for all of them before the game folds them into its
-- wheel. Its base, the Small Storage Container, would offer Open and Manage.
function G.setPrompts(actor, classes)
    local comp = call(function() return actor.m_InteractionsComponent end)
    local list = valid(comp) and call(function() return comp.m_InteractionList end)
    if not list then return false end
    for _, k in ipairs(classes) do if not valid(k) then return false end end
    local same = call(function() return list:GetArrayNum() end) == #classes
    if same then
        for i, k in ipairs(classes) do
            local cur = call(function() return list[i]:get() end) or call(function() return list[i] end)
            if not (valid(cur) and cur:GetAddress() == k:GetAddress()) then same = false break end
        end
    end
    if not same then
        list:Empty()
        for i, k in ipairs(classes) do list[i] = k end
    end
    if (call(function() return comp.m_MaxNumInteractionsWithoutWheel end) or 0) < #classes then
        call(function() comp.m_MaxNumInteractionsWithoutWheel = #classes end)
    end
    return true
end

-- The title is set by WiseCore's shared prompt_title.lua (Scripts/shared, found by NativeSharedFolder): it also redraws the prompt at
-- once when the title is on screen. With an older WiseCore the title is written as before and shows after a look away and back.
local titleLoaded, promptTitle = pcall(function() return dofile(NativeSharedFolder() .. '/prompt_title.lua') end)
if not titleLoaded then
    print('[ATM] a new title shows only after a look away and back: WiseCore\'s prompt_title.lua is not available (' .. tostring(promptTitle) .. '), update WiseCore\n')
end

-- The prompt's title (several lines allowed), set only when it changed.
function G.setHeader(actor, text)
    local comp = call(function() return actor.m_InteractionsComponent end)
    if not valid(comp) then return end
    if titleLoaded then return promptTitle.set(comp, text) end
    if call(function() return comp.m_InteractableDisplayName:ToString() end) ~= text then
        call(function() comp.m_InteractableDisplayName = FText(text) end)
    end
end

-- The name given in Manage, or '' when never renamed (the game keeps "##<row>" until then).
function G.customName(actor)
    local s = call(function() return actor.m_PlaceableDisplayCustomName:ToString() end) or ''
    if s:sub(1, 2) == '##' then return '' end
    return s
end

-- ---- the model ----------------------------------------------------------------------------------------------------
-- The terminals hum. The game's ambient sound system (the FcAudio plugin; MODDING-NOTES "Ambient sounds") plays a loop
-- within 5 m of every visible static mesh of the models its rules list, six of the seven terminals among them
-- (models.lua: hums). It looks at an actor's static mesh components once, when the actor appears, and the loop it
-- starts outlives the actor and any change of mesh until the world unloads (live, 2026-11-30: ATM 0.2.0's Faction
-- Console, its part when it appeared, hummed on after a model change and after the ATM was dismantled). Its settings
-- ignore a few component classes, ControlPointMeshComponent among them (a plain static mesh component of the
-- landscape's; NBS Core shows its display props with it), and a Faction Console shown with one, on a StaticMeshActor of
-- its own, was silent (the user, 2026-11-30). And a base's Sub-Fief Console (BP_Totem_C), about a second after a load,
-- hangs a plain copy of every static mesh component of the base's pieces on that component (copies it owns, hidden
-- for all the game's pieces): ATM 0.3.2 drew the terminal with a ControlPointMeshComponent on the piece, the console
-- gave it a plain, visible copy, and that hummed (live, 2026-11-30). NBS's props (StaticMeshActors of their own,
-- there before the copies were made) got none, nor did a component added to the piece later. (The engine also hangs a
-- StaticMeshDecalsComponent on any component showing a mesh with decals, the views included: it shows the mesh's
-- "_MD" overlay, another asset, which no rule lists.) So:
--   - the piece's own part (SM_Base) never shows a humming model: NBS/item.ini builds it (and the build preview) as the
--     one silent terminal, and once placed it becomes an invisible box the size of the chosen model (what the
--     construction tool aims at and the player bumps into);
--   - nothing else is added to the piece: the chosen terminal is drawn by a "view", a StaticMeshActor of the mod's (its
--     own mesh part empty) carrying a ControlPointMeshComponent, standing on the ATM's spot as the speaker does. A
--     character is the speaker itself: no view. Never saved: main.lua makes them again after every load.
G.VIEW_ACTOR = '/Script/Engine.StaticMeshActor'
G.VIEW_CLASS = '/Script/Landscape.ControlPointMeshComponent'
local IDENTITY = { Translation = vec(0, 0, 0), Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Scale3D = vec(1, 1, 1) }

local function modelPart(actor)
    local sm = call(function() return actor.SM_Base end)
    if valid(sm) then return sm end
    return nil
end

local function near(a, b) return math.abs(a - b) < 0.5 end

-- Whether the ATM's own part is the hidden box of `model`'s size. True, or false and what is wrong. The game may
-- rebuild the part (a load, a move).
function G.showsModel(actor, model)
    local sm = modelPart(actor)
    local mesh = sm and call(function() return sm.StaticMesh end)
    if not (valid(mesh) and pathOf(mesh) == G.CUBE) then return false, 'the part is not the box' end
    if call(function() return sm:IsVisible() end) ~= false then return false, 'the part is visible' end
    local b = models.box(model)
    local sc = call(function() return sm.RelativeScale3D end)
    if not (sc and near(sc.X * 50, b.half.x) and near(sc.Y * 50, b.half.y) and near(sc.Z * 50, b.half.z)) then
        return false, 'the box is not the model\'s size'
    end
    return true
end

-- The box the player looks at for the prompt (the base's InteractionsComponentAutoBoxCollision, Movable, a child of
-- the interactions component at 98 cm: 100 x 128 x 170 cm, too small for a 2 m terminal), around `model`. True when
-- done.
function G.fitPromptBox(actor, model)
    local cls = static('/Script/Engine.BoxComponent')
    local box
    for _, e in ipairs(cls and call(function() return actor:K2_GetComponentsByClass(cls) end) or {}) do
        local c = call(function() return e:get() end) or e
        if not box and nameOf(c) == 'InteractionsComponentAutoBoxCollision' then box = c end
    end
    if not box then return false end
    local parent = call(function() return box:GetAttachParent() end)
    local p = valid(parent) and call(function() return parent.RelativeLocation end)
    local px, py, pz = p and p.X or 0, p and p.Y or 0, p and p.Z or 0
    local b = models.box(model, G.PROMPT_MARGIN)
    call(function() box:SetBoxExtent(vec(b.half.x, b.half.y, b.half.z), true) end)
    call(function() box:K2_SetRelativeLocationAndRotation(vec(b.center.x - px, b.center.y - py, b.center.z - pz), NO_TURN, false, {}, false) end)
    return true
end

-- Makes the ATM's own part the hidden box of `model`'s size. True, or false and what is wrong.
function G.applyModel(actor, model)
    local sm = modelPart(actor)
    if not sm then return false, 'the piece has no part' end
    local cube = asset(G.CUBE)
    if not cube then return false, 'the box could not be loaded' end
    local b = models.box(model)
    call(function() sm:SetStaticMesh(cube) end)
    call(function() sm:SetRelativeScale3D(vec(b.half.x / 50, b.half.y / 50, b.half.z / 50)) end)
    call(function() sm:K2_SetRelativeLocationAndRotation(vec(b.center.x, b.center.y, b.center.z), NO_TURN, false, {}, false) end)
    call(function() sm:SetVisibility(false, false) end)
    return G.showsModel(actor, model)
end

-- ---- the view: the terminal, on an actor of its own -----------------------------------------------------------------
-- The view stands where the piece stands and turns as it does (the terminals' fronts are the piece's +Y).
local function viewSpot(atm) return vec(atm.x, atm.y, atm.z), { Pitch = 0, Yaw = atm.yaw, Roll = 0 } end

-- The view's ControlPointMeshComponent, or nil.
local function viewMesh(v)
    local cls = static(G.VIEW_CLASS)
    for _, e in ipairs(cls and call(function() return v:K2_GetComponentsByClass(cls) end) or {}) do
        local c = call(function() return e:get() end) or e
        if valid(c) then return c end
    end
    return nil
end

-- Hangs the component on the view's own (empty) part, explicitly: AddComponentByClass(cls, false, ...) left a component
-- attached to nothing, at the world's origin (live 2026-11-30, ATM 0.3.0); the Storage Sorter's boxes attach this way.
local function hang(v, c)
    local root = call(function() return v:K2_GetRootComponent() end)
    local parent = call(function() return c:GetAttachParent() end)
    if valid(root) and valid(parent) and parent:GetAddress() == root:GetAddress() then return true end
    if not valid(root) then return false end
    call(function() c:K2_AttachToComponent(root, NAME_None, 0, 0, 0, false) end)
    call(function() c:K2_SetRelativeLocationAndRotation(vec(0, 0, 0), NO_TURN, false, {}, false) end)
    parent = call(function() return c:GetAttachParent() end)
    return valid(parent) and parent:GetAddress() == root:GetAddress()
end

-- The view at `path`, or nil once it is gone.
function G.view(path) return find(path) end

-- A new view for an ATM showing `model` (a terminal): its path, or nil and a reason.
function G.spawnView(atm, model)
    local cls, cpm = static(G.VIEW_ACTOR), static(G.VIEW_CLASS)
    local mesh = asset(model.path)
    local gs = static('/Script/Engine.Default__GameplayStatics')
    if not (cls and cpm and gs) then return nil, 'the view\'s classes are missing' end
    if not mesh then return nil, 'the model could not be loaded' end
    local at, rot = viewSpot(atm)
    local q = math.rad(rot.Yaw) / 2
    local xf = { Translation = at, Rotation = { X = 0, Y = 0, Z = math.sin(q), W = math.cos(q) }, Scale3D = vec(1, 1, 1) }
    local v = call(function() return gs:BeginDeferredActorSpawnFromClass(atm.actor, cls, xf, 1, nil, 1) end)
    if not valid(v) then return nil, 'the view could not be spawned' end
    call(function() gs:FinishSpawningActor(v, xf, 1) end)
    if not valid(v) then return nil, 'the view was gone after spawning' end
    local own = call(function() return v.StaticMeshComponent end) -- empty: nothing for the ambient sound to match
    if valid(own) then
        call(function() own:SetMobility(2) end) -- Movable: the view follows a moved ATM
        call(function() own:SetCollisionProfileName(FName('NoCollision'), true) end)
    end
    call(function() v:SetActorEnableCollision(false) end) -- the ATM's own box is what the player bumps into
    local c = call(function() return v:AddComponentByClass(cpm, true, IDENTITY, false) end)
    if not valid(c) then
        call(function() v:K2_DestroyActor() end)
        return nil, 'the view\'s mesh could not be added'
    end
    call(function() c:SetMobility(2) end)
    call(function() c:SetCollisionProfileName(FName('NoCollision'), true) end)
    hang(v, c)
    call(function() c:SetStaticMesh(mesh) end)
    call(function() c:SetVisibility(true, false) end)
    return pathOf(v)
end

-- Keeps a view on its ATM's spot (the ATM may have been moved), showing `model`. False when it can't (make another).
function G.updateView(v, atm, model)
    local at, rot = viewSpot(atm)
    local l = call(function() return v:K2_GetActorLocation() end)
    local r = call(function() return v:K2_GetActorRotation() end)
    local turned = r and math.abs(((r.Yaw - rot.Yaw) + 180) % 360 - 180) > 0.5
    if l and r and (math.abs(l.X - at.X) + math.abs(l.Y - at.Y) + math.abs(l.Z - at.Z) > 1 or turned) then
        call(function() v:K2_SetActorLocationAndRotation(at, rot, false, {}, true) end)
    end
    local c = viewMesh(v)
    if not (c and hang(v, c)) then return false end
    local shown = call(function() return c.StaticMesh end)
    if not (valid(shown) and pathOf(shown) == model.path) then
        local mesh = asset(model.path)
        if not mesh then return false end
        call(function() c:SetStaticMesh(mesh) end)
    end
    if call(function() return c:IsVisible() end) ~= true then call(function() c:SetVisibility(true, false) end) end
    return true
end

function G.removeView(path)
    local v = path and find(path)
    if v then call(function() v:K2_DestroyActor() end) end
end

-- ---- the speaker --------------------------------------------------------------------------------------------------
-- A copy of the bankers' NPC class (talk.lua), on the ATM's spot and facing its front. It is the chosen character, or
-- hidden inside the terminal. Never saved: made again after every load.
local function spot(atm) -- the feet on the piece's pivot (which sits 0 to 1 cm over the floor)
    return { x = atm.x, y = atm.y, z = atm.z, yaw = atm.yaw + models.FRONT_YAW }
end

local function dress(npc, model, name)
    local mesh = call(function() return npc.Mesh end)
    if not valid(mesh) then return false end
    if model.kind == 'character' then
        local sk = asset(model.path)
        local cur = call(function() return mesh.SkeletalMesh end)
        if sk and not (valid(cur) and cur:GetAddress() == sk:GetAddress()) then
            call(function() mesh:SetSkeletalMeshAsset(sk) end)
        end
        call(function() mesh:SetHiddenInGame(false, true) end)
        call(function() mesh:SetVisibility(true, true) end)
    else
        call(function() mesh:SetVisibility(false, true) end)
        call(function() mesh:SetHiddenInGame(true, true) end)
    end
    if call(function() return npc.m_Name:ToString() end) ~= name then call(function() npc.m_Name = FName(name) end) end
    return true
end

-- A new speaker for an ATM: its path, or nil and a reason.
function G.spawnSpeaker(atm, model, name)
    local body = model.kind == 'character' and model.path or models.HIDDEN_BODY
    local path, why = talk.spawn(atm.actor, spot(atm), body, name)
    if path then dress(talk.speaker(path), model, name) end
    return path, why
end

-- Keeps a speaker on its ATM's spot (the ATM may have been moved), dressed as `model`, called `name`.
function G.updateSpeaker(npc, atm, model, name)
    local s = spot(atm)
    local at, rot = vec(s.x, s.y, s.z + talk.HALF), { Pitch = 0, Yaw = s.yaw, Roll = 0 }
    local l = call(function() return npc:K2_GetActorLocation() end)
    local r = call(function() return npc:K2_GetActorRotation() end)
    local turned = r and math.abs(((r.Yaw - rot.Yaw) + 180) % 360 - 180) > 1
    if l and r and (math.abs(l.X - at.X) + math.abs(l.Y - at.Y) + math.abs(l.Z - at.Z) > 2 or turned) then
        call(function() npc:K2_SetActorLocationAndRotation(at, rot, false, {}, true) end)
    end
    dress(npc, model, name)
end

-- ---- the conversation ---------------------------------------------------------------------------------------------
-- While an ATM's conversation runs, the conversation asset (shared with the real banker) is changed, and put back when
-- it ends or a world loads (G.restoreConversation), so the banker keeps his:
--   - the name over the lines is the asset's (Dialogue.Name, the banker's): the ATM's instead;
--   - a terminal is silent (models.lua): every node's voice and face animation (the DialogueNode soft pointers AudioEvent
--     and Animation) are emptied, their paths kept as text (KismetSystemLibrary:Conv_SoftObjectReferenceToString) to be
--     made again. Emptied before the start, so the conversation never loads them. Urbano and Velma keep theirs.
--   - its welcome line offers the banker's small talk ("I would like to talk about something else.", into the lore). An
--     ATM is no one to chat with (the user, 2026-11-30): the reply is left out of the welcome line's replies (its Links, a
--     list of node IDs) and the list is put back after. Both nodes are known by ID and NodeId (models.lua), not by text
--     (the game's language): if a game update changes either, nothing is left out.
local KSL = '/Script/Engine.Default__KismetSystemLibrary'
G.VOICE_FIELDS = { 'AudioEvent', 'Animation' }
-- The conversation as it was, while one of ours is changed: { tree (its path), name, muted = { { i, field, path } } (the voices),
-- trimmed = { i (the welcome node's index), id, nodeId, links (its replies) } }
local before

local function text(v) -- an FString return: a Lua string or a wrapper, depending on UE4SS's conversion
    if type(v) == 'string' then return v end
    return v ~= nil and call(function() return v:ToString() end) or nil
end

local function nodeAt(data, i)
    local e = call(function() return data[i] end)
    if e == nil then return nil end
    return call(function() return e:get() end) or e
end

local function muteVoices(tree)
    local ksl = static(KSL)
    local data = call(function() return tree.Data end)
    local n = data and call(function() return data:GetArrayNum() end) or 0
    local empty = ksl and call(function() return ksl:Conv_SoftObjPathToSoftObjRef(ksl:MakeSoftObjectPath('')) end)
    if n == 0 or not empty then return end
    before.muted = {}
    for i = 1, n do -- within the array: reading past its end would grow it
        local node = nodeAt(data, i)
        for _, field in ipairs(G.VOICE_FIELDS) do
            local cur = node and call(function() return node[field] end)
            local path = cur and text(call(function() return ksl:Conv_SoftObjectReferenceToString(cur) end))
            if path and path ~= '' and call(function() node[field] = empty return true end) then
                before.muted[#before.muted + 1] = { i = i, field = field, path = path }
            end
        end
    end
end

local function unmuteVoices(tree, list)
    local ksl = static(KSL)
    local data = call(function() return tree.Data end)
    local n = data and call(function() return data:GetArrayNum() end) or 0
    if not ksl then return end
    for _, m in ipairs(list) do
        local node = m.i <= n and nodeAt(data, m.i)
        local soft = node and call(function() return ksl:Conv_SoftObjPathToSoftObjRef(ksl:MakeSoftObjectPath(m.path)) end)
        if soft then call(function() node[m.field] = soft end) end
    end
end

-- A node's ID and NodeId, or nil.
local function ids(node)
    return node and call(function() return node.ID end), node and call(function() return node.NodeId end)
end

local function numbers(list) -- a TArray of int32: plain Lua numbers
    local out = {}
    for j = 1, (list and call(function() return list:GetArrayNum() end) or 0) do
        local v = call(function() return list[j] end)
        if type(v) ~= 'number' then v = call(function() return v:get() end) end
        if type(v) ~= 'number' then return nil end
        out[j] = v
    end
    return out
end

local function setNumbers(list, values) -- Empty and refill (checked live: the list read back identical)
    call(function()
        list:Empty()
        for j, v in ipairs(values) do list[j] = v end
    end)
end

local function trimReplies(tree, bank)
    local data = call(function() return tree.Data end)
    local n = data and call(function() return data:GetArrayNum() end) or 0
    local welcome, at, smallTalk
    for i = 1, n do -- within the array: reading past its end would grow it
        local node = nodeAt(data, i)
        local id, nodeId = ids(node)
        if id == bank.welcome.id and nodeId == bank.welcome.nodeId then welcome, at = node, i end
        if id == bank.smallTalk.id and nodeId == bank.smallTalk.nodeId then smallTalk = node end
    end
    local links = welcome and smallTalk and call(function() return welcome.Links end)
    local all = links and numbers(links)
    if not all then return end
    local kept = {}
    for _, v in ipairs(all) do if v ~= bank.smallTalk.id then kept[#kept + 1] = v end end
    if #kept == #all then return end
    before.trimmed = { i = at, id = bank.welcome.id, nodeId = bank.welcome.nodeId, links = all }
    setNumbers(links, kept)
end

local function untrimReplies(tree, t)
    local data = call(function() return tree.Data end)
    local n = data and call(function() return data:GetArrayNum() end) or 0
    local node = t.i <= n and nodeAt(data, t.i)
    local id, nodeId = ids(node)
    if id ~= t.id or nodeId ~= t.nodeId then return end
    local links = call(function() return node.Links end)
    if links then setNumbers(links, t.links) end
end

-- Puts the asset back as the game made it: its name, its voices, its replies.
function G.restoreConversation()
    local b = before
    before = nil
    local tree = b and asset(b.tree)
    if not tree then return end
    if b.trimmed then untrimReplies(tree, b.trimmed) end
    if b.muted then unmuteVoices(tree, b.muted) end
    if b.name and call(function() return tree.Name:ToString() end) ~= b.name then
        call(function() tree.Name = FText(b.name) end)
    end
end

-- Opens the bankers' conversation of `model` with `npc` as the speaker, under `name`. True, or false and a reason.
function G.startConversation(npc, name, model)
    local bank, spoken = models.bank(model)
    local ok, why = talk.start(npc, bank.tree, function(tree)
        G.restoreConversation() -- nothing to do, unless one was left changed
        before = { tree = bank.tree, name = call(function() return tree.Name:ToString() end) }
        if before.name and before.name ~= name then call(function() tree.Name = FText(name) end) end
        if not spoken then muteVoices(tree) end
        trimReplies(tree, bank)
    end)
    if not ok then G.restoreConversation() end
    return ok, why
end

-- ---- messages -----------------------------------------------------------------------------------------------------
-- Shows text on screen as a Communinet message (the storm warnings' feed; MODDING-NOTES, "Showing text on screen").
function G.showMessage(text)
    local comm = call(function() return FindFirstOf('CommuninetComponent') end)
    if not valid(comm) then return false end
    return call(function()
        comm:ClientCommuninetMessage({ Name = FName('DACNotification') }, { Name = FName('WeatherChannel') }, {}, os.time(), {}, { text })
        return true
    end) == true
end

-- A world is being left: the asset goes back as the game made it.
function G.forgetWorld()
    G.restoreConversation()
end

return G
