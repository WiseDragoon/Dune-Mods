-- Storage Sorter: the names the game gives (UTF-8) in lower case and as words, in every language it comes in. Pure Lua
-- (tests/text_test.lua). Lua's own string.lower and %w know only the English letters: a Russian name had no letters at all for
-- them, so a chest named "слиток" counted as never named (the user, 2026-12-23).
local T = {}

-- ---- lower case ----------------------------------------------------------------------------------------------------------
-- capital -> small letter. All but A to Z are two bytes in UTF-8.
local LOWER = {}
local function char(code) return string.char(0xC0 | code >> 6, 0x80 | code & 0x3F) end
local function capitals(first, last, step, offset)
    for code = first, last, step do LOWER[char(code)] = char(code + offset) end
end
for code = 0x41, 0x5A do LOWER[string.char(code)] = string.char(code + 32) end -- A to Z
capitals(0xC0, 0xDE, 1, 32)     -- À to Þ
LOWER['×'] = nil                -- (the multiplication sign is among them)
capitals(0x100, 0x136, 2, 1)    -- Ā to Ķ, each followed by its small letter: Polish, Turkish
capitals(0x139, 0x147, 2, 1)
capitals(0x14A, 0x176, 2, 1)
capitals(0x179, 0x17D, 2, 1)
LOWER['Ÿ'] = 'ÿ'
LOWER['İ'], LOWER['ı'] = 'i', 'i' -- the Turkish i's: I is the capital of ı there and of i elsewhere, so all of them are one letter here
capitals(0x410, 0x42F, 1, 32)   -- А to Я
capitals(0x400, 0x40F, 1, 80)   -- the Ukrainian Є, І, Ї
LOWER['Ё'], LOWER['ё'] = 'е', 'е' -- Russian ё is mostly written е, in the game's names too ("Легкие дротики")
LOWER['Ґ'] = 'ґ'

-- The text in lower case, to compare names with.
function T.lower(text)
    return (text:gsub('[A-Z\xC3-\xD2][\x80-\xBF]?', LOWER))
end

-- ---- words ---------------------------------------------------------------------------------------------------------------
-- Every byte from 0x80 up is part of a letter, but for these marks.
local MARKS = {
    '\xC2[\x80-\xBF]', '\xC3[\x97\xB7]',                  -- the no-break space, « » ° and the like; × and ÷
    '\xE2[\x80\x81][\x80-\xBF]',                          -- dashes, curly quotes, the ellipsis
    '\xE3\x80[\x80-\x84\x88-\xBF]', '\xE3\x83\xBB',       -- Chinese and Japanese ones; the dot between Japanese words
    '\xEF\xBC[\x80-\x8F\x9A-\xA0]',
}

-- What a character of a Chinese or Japanese name is: 'han' (a word of its own), 'hira' or 'kata' (Japanese letters: a run of
-- one kind is a word), or 'other'.
local function script(c)
    local a, b, d = c:byte(1, 3)
    if a >= 0xE4 and a <= 0xE9 or a == 0xE3 and b >= 0x90 then return 'han' end
    if a ~= 0xE3 then return 'other' end
    return (b == 0x81 or b == 0x82 and d < 0xA0) and 'hira' or 'kata'
end

-- A name's words, lower case. Dots and any other mark split words like a space does (the game allows only . - ' in names).
-- split: a hyphen and an apostrophe do too (every language but English: "Lingot d'acier", "Karpov-38"); without it they keep a word
-- whole. Chinese and Japanese are written without spaces: each Chinese character is a word there, and each run of Japanese letters
-- ("鉄のインゴット": 鉄, の, インゴット). The second table tells which words stood alone between spaces.
function T.words(text, split)
    local list, alone = {}, {}
    text = T.lower(tostring(text or ''))
    for _, mark in ipairs(MARKS) do text = text:gsub(mark, ' ') end
    if split then text = text:gsub("[%-']", ' ') end
    for w in text:gmatch("[%w%-'\x80-\xFF]+") do
        w = w:gsub("^[%-']+", ''):gsub("[%-']+$", '')
        if w:find('[\xE3-\xE9]') then
            local first, run, kind = #list + 1, '', nil
            for c in w:gmatch('[\x01-\x7F\xC2-\xF4][\x80-\xBF]*') do
                local k = script(c)
                if run ~= '' and (k ~= kind or k == 'han') then list[#list + 1], run = run, '' end
                run, kind = run .. c, k
            end
            list[#list + 1] = run
            alone[first] = #list == first or nil
        elseif w ~= '' then
            list[#list + 1] = w
            alone[#list] = true
        end
    end
    return list, alone
end

-- How many letters a word has.
function T.letters(w) return select(2, w:gsub('[^\x80-\xBF]', '')) end

function T.isHan(w) return #w == 3 and script(w) == 'han' end

return T
