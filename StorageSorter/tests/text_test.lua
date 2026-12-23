-- Offline test of Scripts/text.lua. Run from the repository root: lua5.4 StorageSorter/tests/text_test.lua
local text = dofile('StorageSorter/Scripts/text.lua')
local lower = text.lower
local passed = 0
local function check(from, to)
    if lower(from) ~= to then error(string.format('FAILED: %s gave %s, not %s', from, lower(from), to), 2) end
    passed = passed + 1
end

check('', '')
check("Iron Ore Mk2, Hunter's", "iron ore mk2, hunter's")
check('АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯё', 'абвгдеежзийклмнопрстуфхцчшщъыьэюяе') -- Russian: ё is е
check('ҐЄІЇ', 'ґєії')                                 -- Ukrainian
check('ÁÉÍÓÚÜÑÇÃÕÂÊÔÀÈÌÒÙÄÖŒÆŸ', 'áéíóúüñçãõâêôàèìòùäöœæÿ') -- Spanish, Portuguese, French, Italian, German
check('ĄĆĘŁŃÓŚŹŻ', 'ąćęłńóśźż')                       -- Polish
check('ĞŞİIı', 'ğşiii')                               -- Turkish: every i is one letter
check('слиток ß ÿ × 鉄インゴット 철 주괴 “x”', 'слиток ß ÿ × 鉄インゴット 철 주괴 “x”') -- nothing to change

local function words(name, split) return table.concat(text.words(name, split), '|') end
local function check2(got, want) if got ~= want then error(string.format('FAILED: %s, not %s', got, want), 2) end passed = passed + 1 end
check2(words("Spice-infused Hunter's 'x' -y-"), "spice-infused|hunter's|x|y")
check2(words("Lingot d'acier Karpov-38", true), 'lingot|d|acier|karpov|38')
check2(words('Аптечка, мод.\u{A0}2 «Бур» м’ята'), 'аптечка|мод|2|бур|м|ята')
check2(words('医疗包Mk2'), '医|疗|包|mk2')
check2(words('鉄のインゴット（小）・スーツ'), '鉄|の|インゴット|小|スーツ')
check2(words('철 주괴 2호'), '철|주괴|2호')
local _, alone = text.words('铁 铁锭 箱')
check2(tostring(alone[1]) .. tostring(alone[2]) .. tostring(alone[3]) .. tostring(alone[4]), 'truenilniltrue')

print(string.format('text_test: %d checks passed', passed))
