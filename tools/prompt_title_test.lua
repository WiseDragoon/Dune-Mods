-- Offline test for shared/prompt_title.lua against a fake game: lua5.4 tools/prompt_title_test.lua (from the repository root).
-- The prompt's views are the game's: a hidden template (no text block), a visible view of another piece, and the live one.
local passed, failed = 0, 0
local function check(cond, what) if cond then passed = passed + 1 else failed = failed + 1 print('FAIL: ' .. what) end end

local nextAddress = 0x1000
local function object(t)
    nextAddress = nextAddress + 0x100
    t.IsValid = t.IsValid or function(self) return not self.gone end
    t.address = t.address or nextAddress
    t.GetAddress = t.GetAddress or function(self) return self.address end
    return t
end
local function text(s) return { text = s, ToString = function(self) return self.text end } end
function FText(s) return text(s) end

-- a piece's interactions component, with the game's own title in it
local function component(title) return object({ m_InteractableDisplayName = text(title) }) end
local function title(comp) return comp.m_InteractableDisplayName:ToString() end

-- the prompt on screen
local onScreen = text('')
local block = object({ GetText = function() return onScreen end, SetText = function(_, t) onScreen = t end })
local strangerWrites = 0
local views = {
    object({ IsVisible = function() return false end }), -- the hidden template: no m_TargetName
    object({ IsVisible = function() return true end,
        m_TargetName = object({ GetText = function() return text('Somebody else') end, SetText = function() strangerWrites = strangerWrites + 1 end }) }),
    object({ IsVisible = function() return true end, m_TargetName = block }),
}
local findAllOf = function(cls) if cls == 'W_InteractionFeedbackView_C' then return views end end
FindAllOf = findAllOf

local P = dofile('shared/prompt_title.lua')

-- the first title replaces the game's own text: written, but nothing on screen is touched (a chest of that kind could be on it)
local a = component('Small Storage Container')
onScreen = text('Small Storage Container')
P.set(a, 'Alpha\nidle')
check(title(a) == 'Alpha\nidle', 'the first title is written')
check(onScreen.text == 'Small Storage Container' and strangerWrites == 0, 'the first title does not touch the screen (it replaced the game\'s own text)')

-- a later change while it is looked at: redrawn at once
onScreen = text('Alpha\nidle')
P.set(a, 'Alpha\nbusy')
check(title(a) == 'Alpha\nbusy' and onScreen.text == 'Alpha\nbusy', 'a title changed while looked at is redrawn at once')
check(strangerWrites == 0, 'a view showing another text is left alone')

-- the same title again: no write at all
local writes = 0
local counted = component('x')
local meta = setmetatable({ IsValid = function() return true end, GetAddress = function() return 0x9999 end }, {
    __index = function(_, k) if k == 'm_InteractableDisplayName' then return counted.m_InteractableDisplayName end end,
    __newindex = function(_, k, v) if k == 'm_InteractableDisplayName' then writes = writes + 1 counted.m_InteractableDisplayName = v end end })
P.set(meta, 'one')
P.set(meta, 'one')
check(writes == 1, 'an unchanged title is not written again')

-- the player looks at something else: that text stays
onScreen = text('a different piece')
P.set(a, 'Alpha\nidle')
check(title(a) == 'Alpha\nidle' and onScreen.text == 'a different piece', 'a text on screen that is not this piece\'s old title is left alone')

-- a piece whose title was not written by this state (another mod, or an earlier run) is not redrawn: its old text is not ours to find
local other = component('Chest named by the game')
local b = component('Bravo')
onScreen = text('Bravo')
P.set(b, 'Charlie') -- the first write to b: Bravo was not written by us
check(title(b) == 'Charlie' and onScreen.text == 'Bravo', 'a title not written by this state is replaced without redrawing')
P.set(b, 'Delta')
check(onScreen.text == 'Bravo', 'the screen shows another text now: left alone')
onScreen = text('Delta')
P.set(b, 'Echo')
check(onScreen.text == 'Echo', 'then its own titles are redrawn')

-- an empty old title is never searched for
local c = component('')
onScreen = text('')
P.set(c, 'Foxtrot')
P.set(c, '')
onScreen = text('')
P.set(c, 'Golf')
check(title(c) == 'Golf' and onScreen.text == '', 'an empty old title redraws nothing')

-- nothing breaks without the views, with a dead component, or with a failing write
FindAllOf = function() error('no such class') end
P.set(a, 'Alpha\nidle 2')
check(title(a) == 'Alpha\nidle 2', 'the title is written even when the views cannot be found')
FindAllOf = function() return nil end
P.set(a, 'Alpha\nidle 3')
check(title(a) == 'Alpha\nidle 3', 'and when there are none')
FindAllOf = findAllOf
P.set(nil, 'x')
P.set(object({ gone = true }), 'x')
local kept = text('y')
local broken = setmetatable({ IsValid = function() return true end, GetAddress = function() return 0x8888 end },
    { __index = function(_, k) if k == 'm_InteractableDisplayName' then return kept end end, __newindex = function() error('read only') end })
P.set(broken, 'z')
check(title(broken) == 'y', 'a component that refuses the write is left as it was')

-- a view that went away (its text block is dead) is skipped
views[3].m_TargetName = object({ gone = true })
P.set(a, 'Alpha\nbusy 2')
check(title(a) == 'Alpha\nbusy 2', 'a view with a dead text block does not break the change')

print(string.format('prompt_title_test: %d passed, %d failed', passed, failed))
os.exit(failed == 0 and 0 or 1)
