-- Autoloot (Game Tweaks): loots the enemies the player kills, from wherever the player is. Two settings of mod.ini:
-- AutolootEnemies (what the body carries) and AutolootCorpses (the body itself, as a Corpse item).
--
-- How it works, all seen live 2026-12-24 (GameTweaks/research/autoloot.md has the tests and the addresses):
-- - The trigger is the game's own death event, DamageableActorComponent:MulticastHandleDeath. It names who did it: the
--   controller is the player's for a kill on foot and from a vehicle's gun alike (the actor is then the turret). A downed enemy
--   has not died yet: its event comes with the real death. The hook only notes the body; the mod's 2-second pass does the rest.
-- - A body's contents reach the player in two steps, as when it is opened by hand. ServerSetCurrentLootComponent on the
--   character's personal loot container rolls the player's share of the body into that container; the "take all" interaction
--   then moves it to the backpack. Take all alone moves nothing.
-- - The game asks take all's CanActivateInteraction before it opens a body, and that refuses a body the character does not
--   face. The answer is given for it (a hook that lives for that one call), so a body behind the player, behind a wall
--   or 200 m away opens too.
-- - The interactions are built and completed here, not through the player's prompt, so the game's own conditions for taking a
--   corpse are checked here: the Deathstill's patent is unlocked, and the enemy is one that can be picked up.
-- - Taking the corpse removes the body. What it still carried is left where it lay in a bag, and a corpse that does not fit in the
--   backpack goes into a bag at the player's feet: both are the game's own doing, the same as by hand. With both settings on, the
--   corpse is taken only once the player's share came out whole, so the loot does not end up in a bag.
-- NEVER call CanActivateInteraction on an interaction built here: it reads a pointer only the game's own prompt fills in, and the
-- null one would crash the game.
local A = {}

local DEATH = '/Script/DuneSandbox.DamageableActorComponent:MulticastHandleDeath'
local MAY_OPEN = '/Script/DuneSandbox.Interaction:CanActivateInteraction'
local INTERACTION = '/Game/Dune/Characters/Player/Interactions/Objects/%s.%s_C'
local TAKE_ALL, TAKE_CORPSE = 'BP_TakeAllLootInNPCInteraction', 'BP_PickupCorpseInteraction'
local ENEMIES = '/Game/Dune/AI/Config/CDT_NPCConfigs.CDT_NPCConfigs'
local UNLOCKED = 0 -- a patent's UnlockedState when the player has it
local NOWHERE = { X = 0, Y = 0, Z = 0 }
A.TRIES = 90 -- passes a body is kept for (3 minutes: the game removes a body after 2)

-- env: main.lua's { log, call, valid }. Returns the pass: run(cfg), true (what goes wrong with a body is in the log).
function A.new(env)
    local log, call, valid = env.log, env.call, env.valid
    local bodies = {} -- the kills to loot, oldest first: { path, tries, looted (the share came out whole) }
    local wanted, hooked = false, false

    -- A loaded object by its path, or nil. Looked up for each body and never kept: the game may free an asset between two maps.
    local function find(path)
        local o = call(function() return StaticFindObject(path) end)
        return valid(o) and o or nil
    end

    local function same(a, b) return valid(a) and valid(b) and a:GetAddress() == b:GetAddress() end

    -- The death event: notes the body of an enemy the player killed. By path: the object may be gone by the next pass.
    local function onDeath(self, info)
        if not wanted then return end
        local comp = self:get()
        local npc = valid(comp) and comp:GetOwner()
        if not (valid(npc) and npc:IsA('/Script/DuneSandbox.DuneNpcCharacter')) then return end
        local killer = info:get().m_Controller:Get()
        if not (valid(killer) and killer:IsA('/Script/DuneSandbox.DunePlayerController')) then return end
        bodies[#bodies + 1] = { path = npc:GetFullName():match('^%S+ (.+)$'), tries = 0 }
    end

    -- Completes one of the game's interactions on the body for the player. True when the game did it, false when it refused, nil when
    -- it could not be built (yet).
    local function interact(name, npc, who)
        local class, target = find(INTERACTION:format(name, name)), npc:GetCharacterStateInteractionComponent()
        if not class or not valid(target) then return nil end
        local act = StaticConstructObject(class, who)
        if not valid(act) then return nil end
        act.m_Instigator, act.m_Target = who, target
        if not (same(act:GetTargetActor(), npc) and valid(act:GetInstigator())) then return nil end
        return act:OnCompleteInteraction() == true
    end

    -- Opens the body for the player's personal loot container (nil: closes it, and what is left goes back to the body).
    local function open(box, share)
        if not share then return box:ServerSetCurrentLootComponent(nil, NOWHERE) end
        local pre, post = RegisterHook(MAY_OPEN, function() end, function() return true end)
        local ok, why = pcall(function() box:ServerSetCurrentLootComponent(share, NOWHERE) end)
        UnregisterHook(MAY_OPEN, pre, post)
        if not ok then error(why, 0) end
        return same(box.m_CurrentLootComponent, share)
    end

    -- Takes the player's share of the body. 'all', 'some' (the rest does not fit in the backpack and stays in the body) or nil
    -- (the body did not open).
    local function takeContents(npc, who)
        local box, share = who.m_PersonalLootContainerInventory, npc.m_PerPlayerLootComponent
        if not valid(box) then return nil end
        if not valid(share) then return 'all' end -- an enemy that carries nothing
        local bag = box.m_Inventory
        if not valid(bag) or not open(box, share) then return nil end
        local ok, took = pcall(function() return bag:IsInventoryEmpty() or interact(TAKE_ALL, npc, who) end)
        local empty = bag:IsInventoryEmpty()
        open(box, nil)
        if not ok then error(took, 0) end
        if took == nil then return nil end
        return empty and 'all' or 'some'
    end

    -- Whether the game would let the player take this corpse; false and why when not.
    local function mayTakeCorpse(npc, who)
        local class, enemies = find(INTERACTION:format(TAKE_CORPSE, TAKE_CORPSE)), find(ENEMIES)
        local default = class and class:GetCDO()
        local knowledge = who.m_TechKnowledgePlayerComponent
        if not (enemies and valid(default) and valid(knowledge)) then return false, 'the game\'s corpse rules could not be read' end
        local row = enemies:FindRow(npc:GetNpcConfigDTRowName():ToString())
        if not (row and row.m_bCanBePickedUp == true) then return false, 'this enemy\'s corpse cannot be taken' end
        local patent, known = default.m_TechTreeItemRequirement:ToString(), knowledge.m_TechKnowledge.m_TechKnowledgeData
        for i = 1, #known do
            if known[i].ItemKey:ToString() == patent then
                if known[i].UnlockedState == UNLOCKED then return true end
                break
            end
        end
        return false, 'the Deathstill is not unlocked'
    end

    -- Loots one body. What came of it (for the log), or nil to try again at the next pass.
    local function loot(body, npc, who, cfg)
        if cfg.lootEnemies and not body.looted then
            local took = takeContents(npc, who)
            if not took then return nil end
            if took == 'some' then return 'the backpack has no room for all of it: the rest stays in the body' end
            body.looted = true
        end
        local contents = body.looted and 'contents taken' or 'contents not wanted'
        if not cfg.lootCorpses then return contents end
        local may, why = mayTakeCorpse(npc, who)
        if not may then return contents .. ', corpse left (' .. why .. ')' end
        local took = interact(TAKE_CORPSE, npc, who)
        if took == nil then return nil end
        return contents .. (took and ', corpse taken' or ', corpse left (the game refused it)')
    end

    return function(cfg)
        wanted = cfg.lootEnemies or cfg.lootCorpses
        if wanted and not hooked then
            RegisterHook(DEATH, function(...)
                local ok, why = pcall(onDeath, ...)
                if not ok then log('autoloot: a kill could not be read: ' .. tostring(why)) end
            end)
            hooked = true
        end
        if #bodies == 0 then return true end
        if not wanted then bodies = {} return true end
        local pc = FindFirstOf('DunePlayerController')
        local who = valid(pc) and pc:GetDunePlayerCharacter() -- the character, on foot and in every seat
        local hud = valid(pc) and pc.MyHUD
        if not valid(who) or not valid(hud) or valid(hud:GetActiveWindow()) then return true end -- a window is open: later
        local now = bodies
        bodies = {}
        for _, body in ipairs(now) do
            body.tries = body.tries + 1
            local npc = find(body.path)
            local name = body.path:match('[^.]+$')
            if not npc then
                log('autoloot: ' .. name .. ' is gone')
            else
                local ok, result = pcall(function() return npc:IsDead() and loot(body, npc, who, cfg) or nil end)
                if ok and result then
                    log('autoloot: ' .. name .. ': ' .. result)
                elseif body.tries < A.TRIES then
                    if not ok and result ~= body.error then log('autoloot: ' .. name .. ': ' .. tostring(result) .. '; trying again') end
                    body.error = not ok and result or nil
                    bodies[#bodies + 1] = body
                else
                    log('autoloot: ' .. name .. ' could not be looted')
                end
            end
        end
        return true
    end
end

return A
