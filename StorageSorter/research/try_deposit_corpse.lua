-- Research (DevBridge, WRITES): one corpse from storage into the backpack, then PlaceableActionDepositCorpse for the
-- first idle deathstill in S.ds (probe_deathstill.lua first). Reports whether the corpse left the backpack and the
-- deathstill took it. S.depositCheck() (seconds later) reports again and moves a corpse still in the backpack back.
local ROOT = 'Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/'
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/shared/native.lua')
local game = dofile(ROOT .. 'game.lua')
assert(game.init(N))
function S.depositCheck()
    local t = S.depositTest
    if not t then return 'no test' end
    local _, pw = game.player()
    local b = game.backpack(pw)
    local d = StaticFindObject(t.ds)
    local still = game.holds(b, t.id)
    local back = still and game.move(assert(game.context(game.player())), t.id, StaticFindObject(t.from))
    S.depositTest = nil
    return string.format('later: in backpack %s, deposited %s%s', tostring(still), tostring(d and d.m_bIsCorpseDeposited),
        still and (', moved back: ' .. tostring(back)) or '')
end

local pc, pawn = game.player()
local ds
for _, p in ipairs(S.ds) do
    local a = StaticFindObject(p)
    if a and a:IsValid() and not a.m_bIsCorpseDeposited then ds = a break end
end
if not ds then return 'no idle deathstill' end
local c = table.remove(S.corpses)
local from = StaticFindObject(c.inv)
local ctx = assert(game.context(pc, pawn))
local bp = game.backpack(pawn)
if not game.move(ctx, c.id, bp) then return 'corpse not moved into the backpack' end
local cls = StaticFindObject('/Script/DuneSandbox.PlaceableActionDepositCorpse')
local act = StaticConstructObject(cls, ctx.handler)
act.m_Instigator = pc
act.m_Placeable = ds
ctx.handler:ServerPerformAction({ m_ActionMessage = act })
-- not moved back here: the game may handle the request after this chunk (run the check below a few seconds later)
S.depositTest = { id = c.id, from = c.inv, ds = ds:GetFullName():match('^%S+ (.+)$') }
return string.format('right after: in backpack %s, deposited %s. Later: tools/bridge.sh -e "return S.depositCheck()"',
    tostring(game.holds(bp, c.id)), tostring(ds.m_bIsCorpseDeposited))
