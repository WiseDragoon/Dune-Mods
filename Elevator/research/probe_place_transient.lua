-- Elevator research (2026-12-02): what happens to the build preview when an Elevator piece is placed (WiseCore pieces:
-- the preview's class is the Small Storage Container's, its row tells the piece). Read-only. Logs, frame by frame, only
-- when something changes: the brush and preview addresses, the preview's row, the claim (PreviewSteeredBy), the
-- position offset. Runs S.p11secs seconds (300) or until S.p11.stop = true. Print with S.p11dump = true and running
-- probe_place_transient.lua again (stage 'dump').
-- RULE: valid(x) before any access to x.
local function call(f) local ok, v = pcall(f) if ok then return v end end
local function addr(o) return (o and valid(o)) and (call(function() return o:GetAddress() end) or 0) or 0 end

if S.p11stage == 'dump' then
    local P = S.p11
    if not P then print('no probe ran') return end
    print(string.format('%d frames, %d changes%s', P.frames, #P.log, P.stop and ' (stopped)' or ' (running)'))
    for _, l in ipairs(P.log) do print(l) end
    return
end

if S.p11 and not S.p11.stop then S.p11.stop = true end
S.p11 = { log = {}, last = nil, frames = 0, t0 = os.clock() }
local P = S.p11
local secs = S.p11secs or 300
local handle
handle = LoopInGameThreadWithDelay(1, function()
    if P.stop or os.clock() - P.t0 > secs then
        P.stop = true
        pcall(function() CancelDelayedAction(handle) end)
        return
    end
    P.frames = P.frames + 1
    local pc = call(function() return FindFirstOf('DunePlayerController') end)
    local pawn = valid(pc) and call(function() return pc.Pawn end)
    local comp = pawn and valid(pawn) and call(function() return pawn.m_DuneBuildSystemComponent end)
    local h = comp and valid(comp) and call(function() return comp.m_BrushHandler end)
    if not (h and valid(h)) then return end
    local brush = call(function() return h.m_BuildableBrush end)
    local b = (brush and valid(brush)) and brush or nil
    local preview = b and call(function() return b.m_PlaceableBlueprint end)
    local pv = (preview and valid(preview)) and preview or nil
    local row = pv and call(function() return pv.m_BuildingType.Name:ToString() end) or '-'
    local holo = pv and call(function() return pv.m_bIsHologram end)
    local t = call(function() return h.m_FreeTranslate end)
    local x, y, z = t and call(function() return t.X end) or 0, t and call(function() return t.Y end) or 0, t and call(function() return t.Z end) or 0
    local claim = call(function() return ModRef:GetSharedVariable('PreviewSteeredBy') end)
    local line = string.format('brush %x preview %x row %s holo %s claim %s z %.1f', addr(b), addr(pv), row,
        tostring(holo), claim and string.format('%x', claim) or 'nil', z)
    if line ~= P.last then
        P.log[#P.log + 1] = string.format('%6d f %7.3f s: %s xy %.1f %.1f', P.frames, os.clock() - P.t0, line, x, y)
        P.last = line
        if #P.log > 400 then P.stop = true end
    end
end)
print('probe running for ' .. secs .. ' s')
