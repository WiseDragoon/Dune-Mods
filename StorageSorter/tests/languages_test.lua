-- Offline test of Scripts/languages.lua through Scripts/plan.lua: what chests named in every language of the game take. Run from the
-- repository root: lua5.4 StorageSorter/tests/languages_test.lua
-- The item names are the game's (read from its text files, 2026-12-23).
local plan, languages = dofile('StorageSorter/Scripts/plan.lua'), dofile('StorageSorter/Scripts/languages.lua')
local passed = 0
local function check(cond, what)
    if not cond then error('FAILED: ' .. what, 2) end
    passed = passed + 1
end

local TAGS = { IronIngot = 'Items.RefinedResources.Metal', SteelIngot = 'Items.RefinedResources.Metal', CopperIngot = 'Items.RefinedResources.Metal',
    IronOre = 'Items.RawResources.Metal', Healkit = 'Items.Consumables.Health', Healkit2 = 'Items.Consumables.Health',
    LightDarts = 'Items.Ammo.Light', FuelCell = 'Items.RawResources.Fuel', Kindjal = 'Items.Holsters.MeleeWeapons.Knife.Kindjal',
    KindjalRegis = 'Items.Holsters.MeleeWeapons.Knife.Kindjal' }

-- A language's names, then chests: { name, the items it takes ('' for a name of the player's own, which is left alone) }.
local CASES = {
    de = {
        IronIngot = 'Eisenbarren', SteelIngot = 'Stahlbarren', CopperIngot = 'Kupferbarren',
        IronOre = 'Eisenerz', Healkit = 'Heilkit', Healkit2 = 'Heilkit Typ 2',
        LightDarts = 'Leichte Pfeile', FuelCell = 'Treibstoffzelle', Kindjal = 'Kindjal',
        KindjalRegis = 'Regis, Kindjal',
        { 'Eisenbarren', 'IronIngot' }, { 'Barren', 'IronIngot SteelIngot CopperIngot' }, { 'Eisen', 'IronIngot IronOre' },
        { 'Erze', 'IronOre' }, { 'Heilkit', 'Healkit Healkit2' }, { 'Munition', 'LightDarts' },
        { 'Kindjal', 'Kindjal KindjalRegis' }, { 'Mein Zeug', '' }, { 'Sachen von Hans', '' },
        { 'Lager', '' },
    },
    fr = {
        IronIngot = 'Lingot de fer', SteelIngot = 'Lingot d\'acier', CopperIngot = 'Lingot de cuivre',
        IronOre = 'Minerai de fer', Healkit = 'Trousse de secours', Healkit2 = 'Trousse de secours Mk\u{A0}2',
        LightDarts = 'Petites aiguilles', FuelCell = 'Cellule de carburant', Kindjal = 'Kindjal',
        KindjalRegis = 'Kindjal de Regis',
        { 'Lingots', 'IronIngot SteelIngot CopperIngot' }, { 'Acier', 'SteelIngot' }, { 'Fer', 'IronIngot IronOre' },
        { 'Trousse de secours', 'Healkit Healkit2' }, { 'Munitions', 'LightDarts' }, { 'Trucs de Jean', '' },
    },
    es = {
        IronIngot = 'Lingote de hierro', SteelIngot = 'Lingote de acero', CopperIngot = 'Lingote de cobre',
        IronOre = 'Mineral de hierro', Healkit = 'Botiquín', Healkit2 = 'Botiquín v2',
        LightDarts = 'Dardos ligeros', FuelCell = 'Célula de combustible', Kindjal = 'Kindjal',
        KindjalRegis = 'Kindjal regis',
        { 'Lingotes', 'IronIngot SteelIngot CopperIngot' }, { 'Hierro', 'IronIngot IronOre' }, { 'Botiquín', 'Healkit Healkit2' },
        { 'MUNICIÓN', 'LightDarts' }, { 'Municiones', 'LightDarts' }, { 'Cosas de Juan', '' },
    },
    it = {
        IronIngot = 'Lingotto di ferro', SteelIngot = 'Lingotto d\'acciaio', CopperIngot = 'Lingotto di rame',
        IronOre = 'Minerale di ferro', Healkit = 'Kit curativo', Healkit2 = 'Kit curativo Mk2',
        LightDarts = 'Dardi leggeri', FuelCell = 'Cella a combustibile', Kindjal = 'Kindjal',
        KindjalRegis = 'Kindjal Regis',
        { 'Lingotti', 'IronIngot SteelIngot CopperIngot' }, { 'Acciaio', 'SteelIngot' }, { 'Ferro', 'IronIngot IronOre' },
        { 'Kit curativo', 'Healkit Healkit2' }, { 'Munizioni', 'LightDarts' }, { 'Roba di Luca', '' },
    },
    pl = {
        IronIngot = 'Sztabka żelaza', SteelIngot = 'Sztabka stali', CopperIngot = 'Sztabka miedzi',
        IronOre = 'Ruda żelaza', Healkit = 'Apteczka', Healkit2 = 'Apteczka Mk II',
        LightDarts = 'Lekkie groty', FuelCell = 'Ogniwo paliwowe', Kindjal = 'Handżar',
        KindjalRegis = 'Handżar Regis',
        { 'Sztabki', 'IronIngot SteelIngot CopperIngot' }, { 'Żelazo', 'IronIngot IronOre' }, { 'MIEDŹ', 'CopperIngot' },
        { 'Apteczki', 'Healkit Healkit2' }, { 'Amunicja', 'LightDarts' }, { 'Moje rzeczy', '' },
    },
    uk = {
        IronIngot = 'Залізний злиток', SteelIngot = 'Сталевий злиток', CopperIngot = 'Мідний злиток',
        IronOre = 'Залізна руда', Healkit = 'Аптечка', Healkit2 = 'Аптечка (модель\u{A0}2)',
        LightDarts = 'Легкі дротики', FuelCell = 'Паливний елемент', Kindjal = 'Кинджал',
        KindjalRegis = 'Кинджал Регіс',
        { 'Злитки', 'IronIngot SteelIngot CopperIngot' }, { 'Залізо', 'IronIngot IronOre' }, { 'Мідь', 'CopperIngot' },
        { 'Аптечка', 'Healkit Healkit2' }, { 'Амуніція', 'LightDarts' }, { 'Різне', '' },
    },
    ru = {
        IronIngot = 'Железный слиток', SteelIngot = 'Стальной слиток', CopperIngot = 'Медный слиток',
        IronOre = 'Железная руда', Healkit = 'Аптечка', Healkit2 = 'Аптечка, мод.\u{A0}2',
        LightDarts = 'Легкие дротики', FuelCell = 'Топливный элемент', Kindjal = 'Кинжал',
        KindjalRegis = 'Кинжал Правящей семьи',
        { 'слиток', 'IronIngot SteelIngot CopperIngot' }, { 'Слитки', 'IronIngot SteelIngot CopperIngot' }, { 'Железо', 'IronIngot IronOre' },
        { 'Медь', 'CopperIngot' }, { 'Аптечка', 'Healkit Healkit2' }, { 'Боеприпасы', 'LightDarts' },
        { 'Лёгкие дротики', 'LightDarts' }, { 'Ammo', 'LightDarts' }, { 'Разное', '' },
        { 'Вещи для Ивана', '' },
    },
    ['pt-BR'] = {
        IronIngot = 'Lingote de Ferro', SteelIngot = 'Lingote de Aço', CopperIngot = 'Lingote de Cobre',
        IronOre = 'Minério de Ferro', Healkit = 'Kit de Cura', Healkit2 = 'Kit de Cura Mk2',
        LightDarts = 'Dardos Leves', FuelCell = 'Célula de Combustível', Kindjal = 'Kindjal',
        KindjalRegis = 'Kindjal Regis',
        { 'Lingotes', 'IronIngot SteelIngot CopperIngot' }, { 'Aço', 'SteelIngot' }, { 'Ferro', 'IronIngot IronOre' },
        { 'Kit de Cura', 'Healkit Healkit2' }, { 'Munições', 'LightDarts' }, { 'Coisas do João', '' },
    },
    tr = {
        IronIngot = 'Demir Külçe', SteelIngot = 'Çelik Külçe', CopperIngot = 'Bakır Külçe',
        IronOre = 'Demir Cevheri', Healkit = 'Sağlık Kiti', Healkit2 = 'Sağlık Kiti Mk2',
        LightDarts = 'Hafif Dartlar', FuelCell = 'Yakıt Pili', Kindjal = 'Kincal',
        KindjalRegis = 'Asil Kincal',
        { 'KÜLÇELER', 'IronIngot SteelIngot CopperIngot' }, { 'DEMİR', 'IronIngot IronOre' }, { 'Cevher', 'IronOre' },
        { 'Sağlık Kiti', 'Healkit Healkit2' }, { 'Cephane', 'LightDarts' }, { 'Benim', '' },
    },
    ['zh-CN'] = {
        IronIngot = '铁锭', SteelIngot = '钢锭', CopperIngot = '铜锭',
        IronOre = '铁矿石', Healkit = '医疗包', Healkit2 = '医疗包Mk2',
        LightDarts = '轻型飞镖', FuelCell = '燃料电池', Kindjal = '双刃刀',
        KindjalRegis = '王族双刃刀',
        { '铁', 'IronIngot IronOre' }, { '铁锭', 'IronIngot' }, { '锭', 'IronIngot SteelIngot CopperIngot' },
        { '铜 钢', 'SteelIngot CopperIngot' }, { '医疗包', 'Healkit Healkit2' }, { '弹药', 'LightDarts' },
        { '我的东西', '' },
    },
    ['zh-TW'] = {
        IronIngot = '鐵條', SteelIngot = '鋼條', CopperIngot = '銅條',
        IronOre = '鐵礦石', Healkit = '醫療包', Healkit2 = '醫療包 Mk2',
        LightDarts = '輕型飛鏢', FuelCell = '燃料電池', Kindjal = '雙刃刀',
        KindjalRegis = '王族雙刃刀',
        { '鐵', 'IronIngot IronOre' }, { '鐵條', 'IronIngot' }, { '醫療包', 'Healkit Healkit2' },
        { '彈藥', 'LightDarts' }, { '我的東西', '' },
    },
    ko = {
        IronIngot = '철 주괴', SteelIngot = '강철 주괴', CopperIngot = '구리 주괴',
        IronOre = '철광석', Healkit = '치료키트', Healkit2 = '치료키트 2호',
        LightDarts = '경량 다트', FuelCell = '연료 전지', Kindjal = '킨잘',
        KindjalRegis = '레기스 킨잘',
        { '주괴', 'IronIngot SteelIngot CopperIngot' }, { '철', 'IronIngot IronOre' }, { '광석', 'IronOre' },
        { '치료키트', 'Healkit Healkit2' }, { '탄약', 'LightDarts' }, { '내 물건', '' },
    },
    ja = {
        IronIngot = '鉄のインゴット', SteelIngot = '鋼のインゴット', CopperIngot = '銅のインゴット',
        IronOre = '鉄鉱石', Healkit = '回復キット', Healkit2 = '回復キットMk2',
        LightDarts = '軽量ダーツ', FuelCell = '燃料電池', Kindjal = 'キンジャール',
        KindjalRegis = '王族のキンジャール',
        { '鉄', 'IronIngot IronOre' }, { 'インゴット', 'IronIngot SteelIngot CopperIngot' }, { '鉄のインゴット', 'IronIngot' },
        { '回復キット', 'Healkit Healkit2' }, { '弾薬', 'LightDarts' }, { '私のもの', '' },
    },
}

local count = 0
for code, case in pairs(CASES) do
    count = count + 1
    local names, catalog = {}, {}
    for template, tag in pairs(TAGS) do
        names[#names + 1] = case[template]
        catalog[template] = { name = case[template], tags = { tag }, stack = 100, size = 1 }
    end
    check(languages.of(names) == languages.list[code], code .. ' is found by its item names')
    for label, name in pairs(languages.list[code].storages) do
        check(plan.isKind(plan.languageOf(names), name, label) and plan.isKind(plan.languageOf(names), ' ' .. label:upper(), label), code .. ': ' .. name .. ' is no name of the player')
    end
    check(not plan.isKind(plan.languageOf(names), case.IronIngot, 'Chest'), code .. ': an item is not a chest')
    local ctx = plan.context(catalog, names)
    for _, chest in ipairs(case) do
        local got = {}
        for template, info in pairs(catalog) do
            if plan.rank({ name = chest[1] }, info, 0, ctx)[1] >= 2 then got[#got + 1] = template end
        end
        table.sort(got)
        local want = {}
        for t in chest[2]:gmatch('%S+') do want[#want + 1] = t end
        table.sort(want)
        check(table.concat(got, ' ') == table.concat(want, ' '), string.format('%s: "%s" takes %s, not %s', code, chest[1], table.concat(want, ' '), table.concat(got, ' ')))
        check(plan.isLabel(chest[1], ctx) == (chest[2] == ''), string.format('%s: "%s" is %s own name', code, chest[1], chest[2] == '' and 'an' or 'no'))
    end
    -- the special chests: the language's own names and the English ones, whole names only
    local lang = plan.languageOf(names)
    for english, own in pairs(languages.list[code].special) do
        for _, n in ipairs({ own, ' ' .. own .. '.', english }) do
            check(plan.special(lang, n):lower():match('%a+') == english:lower(), string.format('%s: "%s" is %s', code, n, english))
        end
        check(plan.special(lang, own .. ' 1') == own .. ' 1' and plan.special(lang, case.IronIngot .. ' ' .. own) ~= english, code .. ': more than ' .. own .. ' is not ' .. english)
        check(plan.special(languages.english, own) == own, code .. ': ' .. own .. ' is nothing special in an English game')
    end
    check(plan.special(lang, case.IronIngot) == case.IronIngot, code .. ': an item\'s name stays as it is')
    check(plan.isLabel('Dump', ctx), code .. ': nothing but the sorter\'s own rule knows Dump') -- (game.lua's `own`)
    -- the tier's own chest goes before the one without it, and a word that is all there before a piece of one
    local function rank(name, template) return plan.rank({ name = name }, catalog[template], 0, ctx) end
    check(plan.better(rank(case.Healkit2, 'Healkit2'), rank(case.Healkit, 'Healkit2')), code .. ': the chest named with the tier first')
    check(rank(case.Kindjal, 'KindjalRegis')[1] == 5, code .. ': the grades of a weapon go to the chest with its name: ' .. case.KindjalRegis)
    -- every category's name in the language is that category, and so is the English one
    for name, list in pairs(languages.list[code].categories) do
        for _, n in ipairs({ name, table.unpack(list) }) do
            local kw = plan.keywords(n, ctx)
            check(#kw == 1 and kw[1].category and kw[1].category.name == name, string.format('%s: "%s" is the category %s', code, n, name))
        end
    end
end
check(count == 13, 'all the languages')
for code, n in pairs({ ru = 'ЧЕРНЫЙ СПИСОК', uk = 'чорний список', tr = 'KARA LİSTE', pl = 'CZARNA LISTA', de = 'SCHWARZE LISTE' }) do
    check(plan.special(languages.list[code], n) == 'Blacklist', code .. ': in any case, with or without the dots of ё: ' .. n)
end
check(languages.of({ 'Iron Ingot', 'Healkit' }).english and languages.of({}).english, 'English when no other is found')
check(plan.isKind(languages.english, ' medium storage container', 'Medium Storage Container') and not plan.isKind(languages.english, 'Iron', 'Chest'), 'English storages')

-- little words say nothing: "Coisas de Ana" is the player's own name, whatever item has a "de" in it
for code, text in pairs({ es = 'de del la para todo', ['pt-BR'] = 'de do da à ao para', ru = 'о за под для', uk = 'про над для', de = 'für alles über',
    fr = 'de à pour tout', it = 'di alla sul', pl = 'do dla ten', tr = 've için da' }) do
    local lang = languages.list[code]
    for w in text:gmatch('%S+') do check(languages.isSmall(lang, (languages.words(lang, w))[1]), code .. ': ' .. w .. ' says nothing') end
end
do -- English too (the user, 2026-12-23)
    local names = { 'Cup of Water', 'The Forge Boots', 'A Dart for Every Man', 'Iron Ingot' }
    local ctx = plan.context({}, names)
    local function takes(chest, item) return plan.rank({ name = chest }, { name = item, tags = {} }, 0, ctx)[1] >= 2 end
    for _, n in ipairs({ 'Stuff of John', 'The rest', 'Gifts for Ann', 'of the', 'A' }) do check(plan.isLabel(n, ctx), 'English: "' .. n .. '" is an own name') end
    check(takes('Cup of Water', 'Cup of Water') and takes('The Forge', 'The Forge Boots') and not takes('The Forge', 'Cup of Water'), 'English: the names with little words in them')
    check(takes('The Iron', 'Iron Ingot') and not takes('The Iron', 'The Forge Boots'), 'English: only the word that says something')
end
do -- the start of a longer word: a short one only when it is a word too, and never one or two letters of an alphabet
    local ru, de, ko = languages.list.ru, languages.list.de, languages.list.ko
    check(languages.isPiece(de, 'erzader', 'erz', true) and not languages.isPiece(de, 'erzader', 'erz', false), 'German Erz')
    check(not languages.isPiece(ru, 'обувь', 'о', true) and not languages.isPiece(ru, 'защита', 'за', true), 'Russian: no letters of a word')
    check(languages.isPiece(ko, '철광석', '철', true), 'Korean: one character is a word')
end

for id, is in pairs({ D_SandbikeEngine_Schematic = true, D_AmmoBlueprint = true, Schematic_UniqueDirk = true, ChromiumSandbike_Schematics = true,
    ['D_T2_Vehicle(Ground)_SandBike_Set'] = true, IronBar = false, T6SchematicFragmentQL3 = false }) do
    check(plan.isSchematicId(id) == is, id .. (is and ' is' or ' is not') .. ' a schematic')
end

print(string.format('languages_test: %d checks passed', passed))
