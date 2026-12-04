-- Research probe (DevBridge): records the player actions the game creates, to learn how it fills a join (and its
-- two checksums). Replaces the ServerPerformAction hook (it never fired: in single-player the UI does not send that
-- RPC). Only reads.
--   tools/bridge.sh StorageSorter/research/watch_actions.lua    start (S.storages from probe_storages.lua)
--   ... do the action by hand ...
--   tools/bridge.sh StorageSorter/research/watch_report.lua     print, search the checksums, stop
-- NotifyOnNewObject on PlayerAction (UE4SS matches subclasses). At construction the watched inventories (the first
-- three storages) are snapshotted, so the checksums can be searched in the state from before the action ran; the
-- action's own fields are read on the next game-thread tick, once the game has filled them in. The callback returns
-- true (which unregisters it) once S.watchActions is off.
local N = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/Scripts/native.lua')
if S.watchActions then return 'already watching (' .. #(S.moves or {}) .. ' seen)' end
S.moves, S.watchActions = {}, true
local token = {} -- an earlier watcher's callback stays registered until its next call: it retires on seeing a new token
S.watchToken = token
local SIMPLE = { IntProperty = true, UInt32Property = true, Int64Property = true, BoolProperty = true,
    ByteProperty = true, EnumProperty = true, FloatProperty = true }

local watched = {}
for i = 1, math.min(3, #(S.storages or {})) do watched[#watched + 1] = { name = S.storages[i].name, path = S.storages[i].inv } end

local function snapshot()
    local shots = {}
    for _, w in ipairs(watched) do
        local inv = StaticFindObject(w.path)
        if valid(inv) then
            local base = inv:GetAddress()
            local head = N.read(base + 448, 16)
            local ids = {}
            local a = head and N.array(head, 0)
            if a and a.count > 0 and a.count <= 1000 and a.data > 0x10000 then
                local bytes = N.read(a.data, a.count * 8) or ''
                for i = 0, #bytes // 8 - 1 do ids[#ids + 1] = string.format('%x', N.u64(bytes, i * 8)) end
            end
            shots[w.name] = { raw = N.read(base, 1024), ids = table.concat(ids, ' '), slots = head and N.read(a.data, a.count * 8) }
        end
    end
    return shots
end

local function fields(action)
    local list = {}
    local c = action:GetClass()
    for _ = 1, 5 do
        if not valid(c) then break end
        local level = c:GetFName():ToString()
        c:ForEachProperty(function(p)
            local name, kind = p:GetFName():ToString(), p:GetClass():GetFName():ToString()
            local value
            if SIMPLE[kind] then value = tostring(action[name])
            elseif kind == 'ObjectProperty' then
                local o = action[name]
                value = valid(o) and o:GetFullName() or 'none'
            elseif kind == 'StrProperty' then value = '"' .. action[name]:ToString() .. '"'
            else
                local size = N.layout(p)
                local raw = size and N.read(action:GetAddress() + p:GetOffset_Internal(), math.min(size, 64))
                value = kind .. ' ' .. (raw and N.hex(raw) or '?')
            end
            list[#list + 1] = string.format('%s.%s = %s', level, name, value)
        end)
        if level == 'PlayerAction' then break end
        c = c:GetSuperStruct()
    end
    return list
end

NotifyOnNewObject('/Script/DuneSandbox.PlayerAction', function(action)
    if not S.watchActions or S.watchToken ~= token then return true end
    local class = action:GetClass():GetFName():ToString()
    -- Inventory actions only: the game builds PlaceableActionStorageQuickDeposit actions all the time near a chest.
    if #S.moves >= 30 or not class:find('^InventoryAction') then return false end
    local rec = { class = class, before = snapshot() }
    S.moves[#S.moves + 1] = rec
    local path = action:GetFullName():match('^%S+ (.+)$')
    ExecuteInGameThread(function()
        local ok, err = pcall(function()
            local a = StaticFindObject(path)
            if not valid(a) then rec.error = 'gone before it could be read' return end
            rec.fields = fields(a)
            rec.after = snapshot()
        end)
        if not ok then rec.error = tostring(err) end
    end)
    return false
end)
return 'watching player actions'
