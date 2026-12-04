-- Research (DevBridge): subscribes the player to (or unsubscribes from) "interacting" with a storage, as opening and
-- closing its window does, through PlayerActionSystemHandler:ServerPerformAction. Inventory actions (move, split,
-- join) need the instigator to have access to both inventories, and access follows this subscription.
--   S.sub = { storage = <index in S.storages>, on = true | false }
local SCRIPT = '/Script/DuneSandbox.'
local s = S.sub
if not (s and S.storages and S.storages[s.storage]) then return 'set S.sub first' end
local actorPath = S.storages[s.storage].inv:gsub('%.ContainerInventory%.ContainerInventory_Inner$', '')
local actor = StaticFindObject(actorPath)
if not valid(actor) then return 'no actor at ' .. actorPath end
local cls = StaticFindObject(SCRIPT .. (s.on and 'PlaceableActionSubscribeInteracting' or 'PlaceableActionUnsubscribeInteracting'))
local handler = FindFirstOf('PlayerActionSystemHandler')
local act = StaticConstructObject(cls, handler)
if not valid(act) then return 'could not create the action' end
act.m_Instigator = FindFirstOf('DunePlayerController')
act.m_Placeable = actor
handler:ServerPerformAction({ m_ActionMessage = act })
return (s.on and 'subscribed to "' or 'unsubscribed from "') .. S.storages[s.storage].name .. '"'
