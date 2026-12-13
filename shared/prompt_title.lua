-- Prompt title 1.0 (dune-mods; ours, free to copy and change). The canonical copy is shared/prompt_title.lua; WiseCore carries it in
-- Scripts/shared and a mod loads it with dofile(NativeSharedFolder() .. '/prompt_title.lua') (see Elevator/Scripts/game.lua, the same way
-- it loads native.lua). A mod that cannot load it keeps writing the title as before.
--
-- The title of a piece's prompt (several lines allowed) is its interactions component's m_InteractableDisplayName. The game copies it into
-- the prompt's text block once, when the player starts to look at the piece (W_InteractionFeedbackView_C, native FeedbackListView:
-- m_TargetName, a CommonTextBlock), so a title our mods changed while it was looked at showed only after a look away and back (the
-- user, 2026-12-11). Writing the text block too redraws it at once, and the game does not overwrite it while the look lasts (live
-- 2026-12-11: set on the live view, read back every half second for 2.5 s: unchanged). FindAllOf gives the hidden template of the view
-- (no m_TargetName) and the live views in the base UMG layer; the one on screen is visible.
--
-- Only a text block that still shows the title being replaced is written: that one is drawing this piece (another piece shows another
-- text). Two pieces of the same mod with the very same title cannot be told apart this way, so a change of one of them can show on the
-- prompt of the other until the player looks away. And only a title this state wrote itself counts as ours: the first title a piece gets
-- replaces the game's own text (a chest's name, shown on every chest of that kind), and writing that on screen could hit another piece.
local P = {}

local function call(f)
    local ok, v = pcall(f)
    if ok then return v end
    return nil
end

local function valid(o) -- a live UObject (UE4SS userdata, or a test double with IsValid)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local VIEW = 'W_InteractionFeedbackView_C'
local written = {} -- a component's address -> the title this state wrote into it last

-- The text block of a visible prompt that shows `old`, now showing `new`.
local function redraw(old, new)
    for _, v in ipairs(call(function() return FindAllOf(VIEW) end) or {}) do
        if valid(v) and call(function() return v:IsVisible() end) then
            local t = call(function() return v.m_TargetName end)
            if valid(t) and call(function() return t:GetText():ToString() end) == old then
                call(function() t:SetText(FText(new)) end)
            end
        end
    end
end

-- Sets the title of the piece whose interactions component is `comp` (InteractableBaseComponent), only when it changed, and redraws
-- the prompt at once when this piece is the one on screen.
function P.set(comp, text)
    if not valid(comp) then return end
    local cur = call(function() return comp.m_InteractableDisplayName:ToString() end)
    if cur == text then return end
    if not call(function() comp.m_InteractableDisplayName = FText(text) return true end) then return end
    local addr = call(function() return comp:GetAddress() end)
    if not addr then return end
    local ours = cur ~= nil and cur ~= '' and written[addr] == cur
    written[addr] = text
    if ours then redraw(cur, text) end
end

return P
