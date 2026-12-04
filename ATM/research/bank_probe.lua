-- Research probe (DevBridge), ATM: what a banker is. Run it standing next to a banker (Arrakeen or Harko Village),
-- before talking to them. Read-only.
--   tools/bridge.sh ATM/research/bank_probe.lua
-- Reports: the player's bank fields (m_PlayerBankAccessBankerSearchRadius, the key NPC, the bank inventory), the
-- player's dialogue component, the NPCs within 25 m (class, components; the three nearest in full), and every banking
-- dialogue event loaded in memory (their outers name the dialogue assets).
-- Rules (MODDING-NOTES): valid() before using any object; property kinds checked before kind-specific getters; TArrays
-- read only within their length.
local out = {}
local function say(...)
    local t = {}
    for i = 1, select('#', ...) do t[#t + 1] = tostring((select(i, ...))) end
    out[#out + 1] = table.concat(t, ' ')
end
local function call(f) local ok, v = pcall(f) if ok then return v end end
local function kindOf(p) return call(function() return p:GetClass():GetFName():ToString() end) or '?' end

local SIMPLE = { IntProperty = true, Int8Property = true, Int16Property = true, UInt16Property = true,
    UInt32Property = true, Int64Property = true, UInt64Property = true, BoolProperty = true, ByteProperty = true,
    EnumProperty = true, FloatProperty = true, DoubleProperty = true }

local function objText(v)
    if valid(v) then return full(v) end
    local g = call(function() return v:Get() end) or call(function() return v:get() end)
    if valid(g) then return 'weak ' .. full(g) end
    local s = call(function() return v:ToString() end)
    if type(s) == 'string' then return 'soft "' .. s .. '"' end
    return 'none'
end

local render
local function renderStruct(v, prop, depth)
    if depth > 2 then return show(v) end
    local st = call(function() return prop:GetStruct() end)
    if not valid(st) then return show(v) end
    local parts = {}
    call(function()
        st:ForEachProperty(function(q)
            local n, k = fname(q), kindOf(q)
            parts[#parts + 1] = n .. '=' .. render(call(function() return v[n] end), k, q, depth + 1)
        end)
    end)
    return '{' .. table.concat(parts, ', ') .. '}'
end

function render(v, kind, prop, depth)
    depth = depth or 0
    if v == nil then return 'nil' end
    if SIMPLE[kind] then return tostring(v) end
    if kind:find('ObjectProperty', 1, true) or kind == 'ClassProperty' or kind == 'SoftClassProperty' then return objText(v) end
    if kind == 'NameProperty' or kind == 'StrProperty' or kind == 'TextProperty' then
        local s = call(function() return v:ToString() end)
        return s and ('"' .. s .. '"') or '?'
    end
    if kind == 'StructProperty' then return renderStruct(v, prop, depth) end
    if kind == 'ArrayProperty' then
        local n = call(function() return v:GetArrayNum() end)
        local inner = call(function() return prop:GetInner() end)
        local ik = inner and kindOf(inner) or '?'
        local items = {}
        for i = 1, math.min(n or 0, 12) do
            local e = call(function() return v[i] end)
            local g = call(function() return e:get() end)
            if g ~= nil then e = g end
            items[#items + 1] = render(e, ik, inner, depth + 1)
        end
        return string.format('[%s] %s', tostring(n), table.concat(items, '; '))
    end
    return kind
end

-- Every property of o from its class down to (not including) a level named in stop, with its value.
local function dump(o, label, stop, pattern)
    say('--- ' .. label .. ': ' .. full(o))
    local c = call(function() return o:GetClass() end)
    local guard = 0
    while valid(c) and guard < 16 do
        local level = fname(c)
        if stop and stop[level] then break end
        c:ForEachProperty(function(p)
            local name, kind = fname(p), kindOf(p)
            if not pattern or name:lower():find(pattern) then
                say(string.format('  %s.%s (%s) = %s', level, name, kind, render(call(function() return o[name] end), kind, p)))
            end
        end)
        c = call(function() return c:GetSuperStruct() end)
        guard = guard + 1
    end
end

local function components(actor)
    local cls = StaticFindObject('/Script/Engine.ActorComponent')
    local list, res = {}, call(function() return actor:K2_GetComponentsByClass(cls) end)
    if type(res) == 'table' then
        for _, e in ipairs(res) do
            local c = call(function() return e:get() end) or e
            if valid(c) then list[#list + 1] = c end
        end
    end
    return list
end

local STOP_ACTOR = { Character = true, Pawn = true, Actor = true }
local STOP_COMP = { ActorComponent = true, SceneComponent = true, Object = true }

-- ---- the player ---------------------------------------------------------------------------------------------------
local pc = FindFirstOf('DunePlayerController')
local pawn = valid(pc) and call(function() return pc.Pawn end)
if not valid(pawn) then return 'no player pawn' end
say('player: ' .. full(pawn))
dump(pawn, 'player bank/npc fields', STOP_ACTOR, 'bank')
dump(pawn, 'player key npc fields', STOP_ACTOR, 'keynpc')
for _, c in ipairs(components(pawn)) do
    local cn = fname(c:GetClass())
    if cn:find('Dialogue') or cn:find('Bank') or cn:find('Wallet') or cn:find('Currency') then dump(c, 'player component', STOP_COMP) end
end

-- ---- NPCs near the player -------------------------------------------------------------------------------------------
local here = pawn:K2_GetActorLocation()
local near = {}
for _, a in ipairs(FindAllOf('DuneNpcCharacter') or {}) do
    if valid(a) then
        local l = call(function() return a:K2_GetActorLocation() end)
        if l then
            local d = math.sqrt((l.X - here.X) ^ 2 + (l.Y - here.Y) ^ 2 + (l.Z - here.Z) ^ 2)
            if d < 2500 then near[#near + 1] = { a = a, d = d } end
        end
    end
end
table.sort(near, function(x, y) return x.d < y.d end)
say(string.format('=== %d NPCs within 25 m', #near))
for i, e in ipairs(near) do
    say(string.format('NPC %.0f cm: %s', e.d, full(e.a)))
    for _, c in ipairs(components(e.a)) do say('    ' .. fname(c:GetClass()) .. '  ' .. fname(c)) end
    if i <= 3 then
        dump(e.a, 'npc fields (own levels)', STOP_ACTOR)
        for _, c in ipairs(components(e.a)) do
            local cn = fname(c:GetClass())
            if cn:find('Dialogue') or cn:find('Interact') or cn:find('Bank') then dump(c, 'npc component', STOP_COMP) end
        end
    end
end

-- ---- banking dialogue events in memory ----------------------------------------------------------------------------
for _, cls in ipairs({ 'OpenBankInventoryGuiEvent', 'DepositSolarisEvent', 'WithdrawSolarisEvent', 'DepositAllSolarisEvent',
    'WithdrawAllSolarisEvent', 'AddSolarisEvent', 'ShowUIPopupEvent' }) do
    local all = FindAllOf(cls) or {}
    say(string.format('=== %s: %d in memory', cls, #all))
    for i, ev in ipairs(all) do
        if i <= 6 and valid(ev) then dump(ev, cls, { Object = true }) end
    end
end
return table.concat(out, '\n')
