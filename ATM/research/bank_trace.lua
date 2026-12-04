-- Research (DevBridge), ATM: records what the game does while the player uses a banker: the dialogue and its events,
-- popups (the "how much" box), windows, new widgets and the player actions. Read-only: pre-hooks and watchers that
-- only record.
--   tools/bridge.sh ATM/research/bank_trace.lua          install (a second run reports instead)
--   tools/bridge.sh -e 'return S.bt.report()'            what was recorded so far
--   tools/bridge.sh -e 'return S.bt.mark("deposit")'     a marker line (between the user's steps)
--   tools/bridge.sh -e 'return S.bt.stop()'              remove the hooks, stop the watchers
-- Every line is also appended to DevBridge/bridge/bank_trace.txt (kept across a crash).
-- In single-player the UI does not send ServerPerformAction (StorageSorter research), but it does construct the
-- action objects: a NotifyOnNewObject watcher on the action base catches them, and their fields are read on the next
-- tick, once filled in.
if S.bt and S.bt.on then return 'already tracing: ' .. #S.bt.lines .. ' lines (S.bt.report())' end
local FILE = 'Z:/home/wisedragoon/Downloads/Mods/Dune/Dune Launcher/Mods/DevBridge/bridge/bank_trace.txt'
local PER_KEY = 12 -- lines kept per key (function or watched class); later calls are only counted
local bt = { on = true, lines = {}, counts = {}, hooks = {}, failed = {} }
S.bt = bt

local function call(f) local ok, v = pcall(f) if ok then return v end end
local function kindOf(p) return call(function() return p:GetClass():GetFName():ToString() end) or '?' end
local function persist(line)
    local f = io.open(FILE, 'a')
    if f then f:write(line .. '\n') f:close() end
end
local function record(key, text)
    bt.counts[key] = (bt.counts[key] or 0) + 1
    if bt.counts[key] > PER_KEY then return end
    local line = string.format('%s %9.3f %s %s', os.date('!%H:%M:%S'), os.clock(), key, text or '')
    bt.lines[#bt.lines + 1] = line
    persist(line)
end

-- ---- values -------------------------------------------------------------------------------------------------------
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
        for i = 1, math.min(n or 0, 6) do
            local e = call(function() return v[i] end)
            local g = call(function() return e:get() end)
            if g ~= nil then e = g end
            items[#items + 1] = render(e, ik, inner, depth + 1)
        end
        return string.format('[%s] %s', tostring(n), table.concat(items, '; '))
    end
    return kind
end
-- An object's own fields (its class and parents down to, not including, a level in stop).
local function fieldsOf(o, stop)
    local parts = {}
    local c = call(function() return o:GetClass() end)
    local guard = 0
    while valid(c) and guard < 10 do
        local level = fname(c)
        if stop[level] then break end
        c:ForEachProperty(function(p)
            local n, k = fname(p), kindOf(p)
            parts[#parts + 1] = level .. '.' .. n .. '=' .. render(call(function() return o[n] end), k, p)
        end)
        c = call(function() return c:GetSuperStruct() end)
        guard = guard + 1
    end
    return table.concat(parts, ' | ')
end

-- ---- hooks --------------------------------------------------------------------------------------------------------
local SCRIPT = '/Script/DuneSandbox.'
local function hook(f)
    local path = call(function() return f:GetFullName():match('^%S+ (.+)$') end)
    if not path or bt.hooks[path] then return end
    local params = {}
    call(function()
        f:ForEachProperty(function(p) params[#params + 1] = { name = fname(p), kind = kindOf(p), prop = p } end)
    end)
    local short = path:gsub('^/Script/DuneSandbox%.', '')
    local ok, pre, post = pcall(RegisterHook, path, function(self, ...)
        if not bt.on then return end
        local key = short
        if (bt.counts[key] or 0) >= PER_KEY then bt.counts[key] = bt.counts[key] + 1 return end
        local args = { ... }
        local parts = { 'self=' .. objText(call(function() return self:get() end)) }
        for i, a in ipairs(args) do
            local p = params[i]
            local v = call(function() return a:get() end)
            parts[#parts + 1] = (p and p.name or ('#' .. i)) .. '=' .. (p and render(v, p.kind, p.prop) or show(v))
        end
        record(key, table.concat(parts, ' '))
    end, function() end)
    if ok then bt.hooks[path] = { pre, post } else bt.failed[#bt.failed + 1] = short .. ': ' .. tostring(pre) end
end

-- every own function of these classes
local CLASSES = { 'DialoguePlayerComponent', 'DialogueInteractionComponent', 'DialogueWindow', 'MetaDialogWidget',
    'MetaDialogWidgetData', 'AmountSetterDialogContent', 'SolarisTransferWindow', 'DialogueEvent', 'DialogueGuiEvent',
    'BlockingDialogueEvent', 'ShowUIPopupEvent', 'OpenBankInventoryGuiEvent', 'DepositSolarisEvent',
    'WithdrawSolarisEvent', 'DepositAllSolarisEvent', 'WithdrawAllSolarisEvent', 'AddSolarisEvent',
    'DuneDialogueUtilities', 'PlayerActionDepositSolaris', 'PlayerActionWithdrawSolaris',
    'PlayerActionDialogueSubmitUIPopupResult', 'PlayerActionDialogueBase' }
local missing = {}
for _, name in ipairs(CLASSES) do
    local c = StaticFindObject(SCRIPT .. name)
    if valid(c) then
        c:ForEachFunction(function(f) hook(f) end)
    else
        missing[#missing + 1] = name
    end
end
-- single functions of busier classes
for _, path in ipairs({ 'DuneHUDBase:ShowUIWindow', 'DuneHUDBase:ShowUIWindowWithSoftRef', 'DuneHUDBase:ShowUIWindowSystem',
    'DuneHUDBase:CloseUIWindow', 'DuneHUDBase:OpenPlayerMenuWithShortcut', 'DuneGameInstance:ShowMetaDialog',
    'DuneNpcCharacter:SetIsInDialogue', 'Interaction:OnStartInteraction', 'Interaction:OnCompleteInteraction',
    'PlayerActionSystemHandler:ServerPerformAction' }) do
    local f = StaticFindObject(SCRIPT .. path)
    if valid(f) then hook(f) else missing[#missing + 1] = path end
end

-- ---- watchers -----------------------------------------------------------------------------------------------------
local STOP = { PlayerActionSystemMessage = true, Object = true }
local function watch(classPath, key, onNew)
    if not valid(StaticFindObject(classPath)) then missing[#missing + 1] = classPath return end
    NotifyOnNewObject(classPath, function(o)
        if not bt.on or S.bt ~= bt then return true end -- retires an older tracer's watcher
        local cls = call(function() return fname(o:GetClass()) end) or '?'
        if onNew then onNew(o, cls) else record(key .. ' ' .. cls, full(o)) end
        return false
    end)
end
-- the player actions: class at construction, fields on the next tick (filled in by then). The chests' quick-deposit
-- actions come all the time near a chest: counted only.
local actionBase = valid(StaticFindObject(SCRIPT .. 'PlayerActionSystemMessage')) and 'PlayerActionSystemMessage' or 'PlayerAction'
watch(SCRIPT .. actionBase, 'new action', function(o, cls)
    local key = 'action ' .. cls
    if cls:find('QuickDeposit') then bt.counts[key] = (bt.counts[key] or 0) + 1 return end
    record(key, full(o))
    local path = call(function() return o:GetFullName():match('^%S+ (.+)$') end)
    if path and (bt.counts[key] or 0) <= PER_KEY then
        ExecuteInGameThread(function()
            local a = StaticFindObject(path)
            if valid(a) then record(key .. ' fields', fieldsOf(a, STOP)) end
        end)
    end
end)
watch('/Script/UMG.UserWidget', 'new widget')

function bt.mark(text)
    record('MARK', text or '')
    return 'marked: ' .. tostring(text)
end
function bt.report(from)
    local t = {}
    for i = from or 1, #bt.lines do t[#t + 1] = bt.lines[i] end
    local keys = {}
    for k, n in pairs(bt.counts) do if n > PER_KEY then keys[#keys + 1] = string.format('%6d  %s', n, k) end end
    table.sort(keys)
    if #keys > 0 then t[#t + 1] = '--- counted beyond ' .. PER_KEY .. ' lines:' for _, k in ipairs(keys) do t[#t + 1] = k end end
    return table.concat(t, '\n')
end
function bt.stop()
    bt.on = false
    for path, ids in pairs(bt.hooks) do pcall(UnregisterHook, path, ids[1], ids[2]) end
    local n = 0
    for _ in pairs(bt.hooks) do n = n + 1 end
    bt.hooks = {}
    return n .. ' hooks removed, watchers retire on their next call'
end

local n = 0
for _ in pairs(bt.hooks) do n = n + 1 end
persist(string.format('==== trace started %s: %d hooks', os.date('!%Y-%m-%d %H:%M:%S'), n))
return string.format('%d hooks; watching %s and widgets. Missing: %s. Hook failures: %d%s', n, actionBase,
    #missing > 0 and table.concat(missing, ', ') or 'none', #bt.failed,
    #bt.failed > 0 and ('\n  ' .. table.concat(bt.failed, '\n  ')) or '')
