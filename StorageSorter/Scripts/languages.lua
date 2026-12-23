-- Storage Sorter: what a chest's name can be in each language of the game (the user, 2026-12-23: all of them). Pure Lua
-- (tests/languages_test.lua). plan.lua's rules are the same in all of them; this file tells what differs:
--   known       names of common items, which tell the language the game is in (every item name comes in that language)
--   categories  the game's own names for plan.lua's categories, one and many (read from the game's text files, 2026-12-23:
--               UI/GameItemCategory_*, UI/ExchangeCategory_* and the map's names of the ornithopters)
--   special     the names that make a chest a Dump, a Blacklist or a Trash chest (plan.lua, lists.lua)
--   storages    the game's own names for its storages, by their English ones (BUILDINGS/*CONTAINER_PLACEABLE and _NAME)
--   endings     { ending, what replaces it, the fewest letters left }: the first that fits is taken off, so that one and many of a
--               thing are the same word (слиток, слитки), and a word's other forms too (железный, железная)
--   inner       the same, looked at once more after that
--   starts      the start of a word counts as part of the name from this many letters, or one fewer where it is also a word by itself:
--               "Eisen" in "Eisenbarren", and Russian "Железо" in "Железный слиток"
--   ends        so does the end of a word, from this many letters: "Barren" in "Eisenbarren"
--   irregular   a word that is written another way in the items' names
--   small       words that say nothing of what a chest is for: "Cosas de Juan" is not every item with a "de" in its name, and "Склад"
--               (storage) is not a folding dew reaper ("Складной росник")
--   grades      what tells the grades of one weapon apart (Regis, Adept, Artisan, House), in front of its name or behind it
-- The English names of the categories, and Dump, Trash, Trashlist and Blacklist, work in every language; an item goes by the name the game shows.
-- StorageSorter/research/languages/ reads the names out of the game's files and checks these rules against every item.
local DIR = debug.getinfo(1, 'S').source:sub(2):gsub('\\', '/'):match('^(.*)/[^/]+$') or '.'
local text = dofile(DIR .. '/text.lua')
local M = {}

M.list = {
    de = { -- German
        known = { 'Eisenbarren', 'Stahlbarren', 'Kupferbarren', 'Heilkit' },
        -- "Eisenbarren", "Eisenerz": words are written together
        starts = 4, ends = 3,
        endings = { { 'en', '', 4 }, { 'er', '', 4 }, { 'e', '', 3 }, { 'n', '', 3 } },
        small = 'der die das den dem des ein eine und oder mit für von vom aus zu zum zur in im mein meine unser unsere '
            .. 'zeug lager einer eines einem einen ohne ins an am auf bei beim nach über unter gegen als wie meiner sein '
            .. 'seine ihr ihre alle alles',
        grades = { 'regis', 'expertenmodell', 'hausmodell', 'handgemacht' },
        special = { Dump = 'Ablage', Blacklist = 'Schwarze Liste', Trash = 'Müll', Trashlist = 'Müllliste' },
        storages = {
            Chest = 'Truhe', ['Small Storage Container'] = 'Kleiner Lagercontainer', ['Storage Container'] = 'Lagerbehälter',
            ['Medium Storage Container'] = 'Mittelgroßer Lagerbehälter', ['Ammunition Chest'] = 'Munitionskiste',
            ['Medical Storage Bin'] = 'Medizinischer Lagerbehälter', ['Mineral Vault'] = 'Minerallager',
            ['Salvage Locker'] = 'Schrottspind', ['Sand Silo'] = 'Sandsilo', ['Schematic Archive'] = 'Planarchiv',
        },
        categories = {
            Garments = { 'Kleidung', 'Rüstung' }, ['Light Armor'] = { 'Leichte Rüstung' },
            ['Heavy Armor'] = { 'Schwere Rüstung' }, Stillsuits = { 'Destillanzüge' }, Social = { 'Sozial' },
            Weapons = { 'Waffen', 'Waffe' }, ['Melee Weapons'] = { 'Nahkampfwaffen' },
            ['Short Blades'] = { 'Kurzklingen', 'Kurzklinge' }, ['Long Blades'] = { 'Langklingen', 'Langklinge' },
            ['Ranged Weapons'] = { 'Fernkampfwaffen' }, Sidearms = { 'Seitenwaffen', 'Seitenwaffe' },
            Rifles = { 'Gewehre', 'Gewehr' }, ['Heavy Weapons'] = { 'Schwere Waffen' }, Ammunition = { 'Munition' },
            Vehicles = { 'Fahrzeuge', 'Fahrzeug' }, ['One Man Groundcar'] = { 'Sandbike' },
            ['Four Man Groundcar'] = { 'Buggy' }, ['Light Ornithopter'] = { 'Leichter Ornithopter', 'Scoutthopter' },
            ['Medium Ornithopter'] = { 'Mittelschwerer Ornithopter', 'Kampfthopter' },
            ['Carry-all'] = { 'Transport-Ornithopter', 'Frachtthopter' }, ['Building Tools'] = { 'Bauwerkzeuge' },
            ['Cartography Tools'] = { 'Kartografische Werkzeuge' }, ['Gathering Tools'] = { 'Sammelwerkzeuge' },
            ['Static Compactor'] = { 'Statischer Kompaktor' }, ['Hydration Tools'] = { 'Hydrierungswerkzeuge' },
            ['Water Tool'] = { 'Wasserwerkzeug' }, ['Blood Tool'] = { 'Blutwerkzeug' }, ['Utility Tools'] = { 'Werkzeuge' },
            ['Power Pack'] = { 'Energiezelle' }, ['Suspensor Belt'] = { 'Suspensorgürtel' }, Shield = { 'Schild' },
            Deployables = { 'Stationierbare Objekte' }, Consumables = { 'Verbrauchsobjekte' }, Healkit = { 'Heilkit' },
            ['Raw Resources'] = { 'Unbehandelte Ressourcen', 'Unbehandelte Ressource' },
            ['Refined Resources'] = { 'Raffinierte Ressourcen', 'Raffinierte Ressource' },
            Components = { 'Komponenten', 'Komponente' }, Fuel = { 'Treibstoff' }, Augmentations = { 'Augmentierungen' },
            Schematics = { 'Plan', 'Pläne' },
        },
    },
    fr = { -- French
        known = { 'Lingot de fer', 'Lingot d\'acier', 'Lingot de cuivre', 'Trousse de secours' },
        endings = { { 'eaux', 'eau', 1 }, { 'aux', 'al', 1 }, { 'x', '', 3 } },
        small = 'de d du des la le l les un une et ou à au aux en pour par avec sur dans sans sous contre mon ma mes ton '
            .. 'ta tes son sa ses notre nos votre vos leur leurs ce cette ces tout tous toute qui que',
        grades = { 'de regis', "d'adepte", "d'artisan", 'de maison' },
        special = { Dump = 'Vrac', Blacklist = 'Liste noire', Trash = 'Poubelle', Trashlist = 'Liste poubelle' },
        storages = {
            Chest = 'Coffre', ['Small Storage Container'] = 'Petit contenant de stockage',
            ['Storage Container'] = 'Contenant de stockage',
            ['Medium Storage Container'] = 'Contenant de stockage de taille moyenne',
            ['Ammunition Chest'] = 'Coffre de munitions', ['Medical Storage Bin'] = 'Coffre de rangement médical',
            ['Mineral Vault'] = 'Coffre à minerai', ['Salvage Locker'] = 'Coffre de récupération',
            ['Sand Silo'] = 'Silo à sable', ['Schematic Archive'] = 'Coffre à schémas',
        },
        categories = {
            Garments = { 'Vêtements', 'Armures' }, ['Light Armor'] = { 'Armures légères' },
            ['Heavy Armor'] = { 'Armures lourdes' }, Stillsuits = { 'Distilles' }, Weapons = { 'Armes', 'Arme' },
            ['Melee Weapons'] = { 'Armes de corps à corps' }, ['Short Blades'] = { 'Lames courtes', 'Lame courte' },
            ['Long Blades'] = { 'Lames longues', 'Lame longue' }, ['Ranged Weapons'] = { 'Armes à distance' },
            Sidearms = { 'Armes de poing', 'Arme de poing' }, Rifles = { 'Fusils', 'Fusil' },
            Scatterguns = { 'Fusils à dispersion', 'Fusil à dispersion' }, ['Heavy Weapons'] = { 'Armes lourdes' },
            Ammunition = { 'Munitions' }, Vehicles = { 'Véhicules', 'Véhicule' },
            ['One Man Groundcar'] = { 'Motos des sables' }, ['Four Man Groundcar'] = { 'Buggys' },
            ['Light Ornithopter'] = { 'Ornithoptères légers', 'Ornithoptère éclaireur' },
            ['Medium Ornithopter'] = { 'Ornithoptères moyens', 'Ornithoptère d\'assaut' },
            ['Carry-all'] = { 'Ornithoptères de transport', 'Ornithoptère de transport' }, Sandcrawler = { 'Moissonneuse' },
            ['Building Tools'] = { 'Outils de construction' }, ['Cartography Tools'] = { 'Outils de cartographie' },
            ['Gathering Tools'] = { 'Outils de récolte' }, Cutteray = { 'Tailleray' },
            ['Static Compactor'] = { 'Compacteur à électricité statique' }, ['Hydration Tools'] = { 'Outils d\'hydratation' },
            ['Water Tool'] = { 'Outil d\'extraction d\'eau' }, ['Blood Tool'] = { 'Outil d\'extraction de sang' },
            ['Utility Tools'] = { 'Outils utilitaires' }, ['Power Pack'] = { 'Cellule d\'énergie' },
            ['Suspensor Belt'] = { 'Ceinture à suspenseur' }, Shield = { 'Bouclier' }, Deployables = { 'Déployables' },
            Consumables = { 'Consommables' }, Healkit = { 'Trousse de secours' },
            ['Raw Resources'] = { 'Ressources brutes', 'Ressource brute' },
            ['Refined Resources'] = { 'Ressources raffinées', 'Ressource raffinée' },
            Components = { 'Composants', 'Composant' }, Fuel = { 'Carburant' }, Schematics = { 'Plan', 'Schémas' },
        },
    },
    es = { -- Spanish
        known = { 'Lingote de hierro', 'Lingote de acero', 'Lingote de cobre', 'Botiquín' },
        endings = { { 'ón', 'on', 1 }, { 'ín', 'in', 1 }, { 'én', 'en', 1 }, { 'án', 'an', 1 }, { 'e', '', 3 } },
        small = 'de del la el los las un una y o a al en para por con sin lo unos unas e u sobre contra entre mi mis tu '
            .. 'tus su sus nuestro nuestra todo todos que',
        grades = { 'regis', 'puntero', 'puntera', 'artesanal', 'de casa' },
        special = { Dump = 'Volcado', Blacklist = 'Lista negra', Trash = 'Basura', Trashlist = 'Lista de basura' },
        storages = {
            Chest = 'Baúl', ['Small Storage Container'] = 'Contenedor de almacenamiento pequeño',
            ['Storage Container'] = 'Contenedor de almacenamiento',
            ['Medium Storage Container'] = 'Contenedor de almacenamiento mediano', ['Ammunition Chest'] = 'Cofre de munición',
            ['Medical Storage Bin'] = 'Contenedor de almacenamiento médico', ['Mineral Vault'] = 'Contenedor de minerales',
            ['Salvage Locker'] = 'Taquilla de recolección', ['Sand Silo'] = 'Depósito de arena',
            ['Schematic Archive'] = 'Archivo de diagramas',
        },
        categories = {
            Garments = { 'Prendas', 'Armadura' }, ['Light Armor'] = { 'Armadura ligera' },
            ['Heavy Armor'] = { 'Armadura pesada' }, Stillsuits = { 'Destiltrajes' }, Weapons = { 'Armas', 'Arma' },
            ['Melee Weapons'] = { 'Armas cuerpo a cuerpo' }, ['Short Blades'] = { 'Espadas cortas', 'Espada corta' },
            ['Long Blades'] = { 'Espadas largas', 'Espada larga' }, ['Ranged Weapons'] = { 'Armas a distancia' },
            Sidearms = { 'Armas secundarias', 'Arma secundaria' }, Rifles = { 'Fusiles', 'Fusil' },
            Scatterguns = { 'Escopetas', 'Escopeta' }, ['Heavy Weapons'] = { 'Armas pesadas' }, Ammunition = { 'Munición' },
            Vehicles = { 'Vehículos', 'Vehículo' }, ['One Man Groundcar'] = { 'Vehículo terrestre monoplaza' },
            ['Four Man Groundcar'] = { 'Todoterreno de cuatro plazas' },
            ['Light Ornithopter'] = { 'Ornitóptero ligero', 'Ornitóptero de exploración' },
            ['Medium Ornithopter'] = { 'Ornitóptero medio', 'Ornitóptero de asalto' },
            ['Carry-all'] = { 'Ala de acarreo', 'Ornitóptero de transporte' }, Sandcrawler = { 'Tractor de arena' },
            ['Building Tools'] = { 'Herramientas de construcción' }, ['Cartography Tools'] = { 'Herramientas de cartografía' },
            ['Gathering Tools'] = { 'Herramientas de recolección' }, Cutteray = { 'Cortador a rayos' },
            ['Static Compactor'] = { 'Compactadora estática' }, ['Hydration Tools'] = { 'Herramientas de hidratación' },
            ['Water Tool'] = { 'Herramienta de agua' }, ['Blood Tool'] = { 'Herramienta de sangre' },
            ['Utility Tools'] = { 'Herramientas de utilidades' }, ['Power Pack'] = { 'Acumulador de energía' },
            ['Suspensor Belt'] = { 'Cinturón de suspensores' }, Shield = { 'Escudo' }, Deployables = { 'Desplegables' },
            Consumables = { 'Consumibles' }, Healkit = { 'Botiquín' },
            ['Raw Resources'] = { 'Recursos puros', 'Recurso puro' },
            ['Refined Resources'] = { 'Recursos refinados', 'Recurso refinado' }, Components = { 'Componentes', 'Componente' },
            Fuel = { 'Combustible' }, Augmentations = { 'Aumentos' }, Schematics = { 'Diagrama', 'Diagramas' },
        },
    },
    it = { -- Italian
        known = { 'Lingotto di ferro', 'Lingotto d\'acciaio', 'Lingotto di rame', 'Kit curativo' },
        endings = { { 'chi', 'c', 2 }, { 'che', 'c', 2 }, { 'ghi', 'g', 2 }, { 'ghe', 'g', 2 }, { 'io', '', 5 }, { 'ie', '', 5 },
            { 'ia', '', 5 }, { 'i', '', 4 }, { 'e', '', 4 }, { 'a', '', 4 }, { 'o', '', 4 } },
        small = 'di d del dello della dell dei degli delle da dal dalla dall il lo la l i gli le un una e o a al in nel '
            .. 'per con su dallo dai dagli dalle uno ed ad allo alla all ai agli alle nello nella nell nei nelle sul '
            .. 'sullo sulla sull sui sulle senza tra fra mio mia miei mie tuo tua suo sua tutto tutti che',
        grades = { 'regis', 'per esperti', 'artigianale', 'della casa' },
        special = { Dump = 'Scarico', Blacklist = 'Lista nera', Trash = 'Spazzatura', Trashlist = 'Lista spazzatura' },
        storages = {
            Chest = 'Baule', ['Small Storage Container'] = 'Container piccolo', ['Storage Container'] = 'Container',
            ['Medium Storage Container'] = 'Container medio', ['Ammunition Chest'] = 'Cassone per munizioni',
            ['Medical Storage Bin'] = 'Bidone di stoccaggio medico', ['Mineral Vault'] = 'Caveau minerario',
            ['Salvage Locker'] = 'Armadietto di recupero', ['Sand Silo'] = 'Silo per sabbia',
            ['Schematic Archive'] = 'Archivio diagrammi',
        },
        categories = {
            Garments = { 'Indumento', 'Corazza' }, ['Light Armor'] = { 'Corazza leggera' },
            ['Heavy Armor'] = { 'Corazza pesante' }, Stillsuits = { 'Tute distillanti' }, Weapons = { 'Armi', 'Arma' },
            ['Melee Weapons'] = { 'Armi da mischia' }, ['Short Blades'] = { 'Lame corte', 'Lama corta' },
            ['Long Blades'] = { 'Lame lunghe', 'Lama lunga' }, ['Ranged Weapons'] = { 'Armi a distanza' },
            Sidearms = { 'Armi corte', 'Arma corta' }, Rifles = { 'Fucili', 'Fucile' },
            Scatterguns = { 'Fucili a pallettoni', 'Fucile a pallettoni' }, ['Heavy Weapons'] = { 'Armi pesanti' },
            Ammunition = { 'Munizioni' }, Vehicles = { 'Veicoli', 'Veicolo' },
            ['One Man Groundcar'] = { 'Veicolo di terra monoposto' },
            ['Four Man Groundcar'] = { 'Veicolo di terra a quattro posti' },
            ['Light Ornithopter'] = { 'Ornitottero leggero', 'Ornitottero da ricognizione' },
            ['Medium Ornithopter'] = { 'Ornitottero medio', 'Ornitottero d\'assalto' },
            ['Carry-all'] = { 'Ornitottero da trasporto' }, Sandcrawler = { 'Trattore da sabbia' },
            ['Building Tools'] = { 'Strumenti da costruzione' }, ['Cartography Tools'] = { 'Strumenti di cartografia' },
            ['Gathering Tools'] = { 'Strumenti di raccolta' }, Cutteray = { 'Lama laser' },
            ['Static Compactor'] = { 'Compattatore statico' }, ['Hydration Tools'] = { 'Strumenti da idratazione' },
            ['Water Tool'] = { 'Strumento per acqua' }, ['Blood Tool'] = { 'Strumento per sangue' },
            ['Utility Tools'] = { 'Strumenti di utilità' }, ['Power Pack'] = { 'Accumulatore di energia' },
            ['Suspensor Belt'] = { 'Cintura di sospensione' }, Shield = { 'Scudo' }, Deployables = { 'Schierabili' },
            Consumables = { 'Consumablili' }, Healkit = { 'Kit curativo' },
            ['Raw Resources'] = { 'Risorse grezze', 'Risorsa grezza' },
            ['Refined Resources'] = { 'Risorse raffinate', 'Risorsa raffinata' }, Components = { 'Componenti', 'Componente' },
            Fuel = { 'Carburante' }, Augmentations = { 'Potenziamenti' }, Schematics = { 'Diagramma', 'Diagrammi' },
        },
    },
    pl = { -- Polish
        known = { 'Sztabka żelaza', 'Sztabka stali', 'Sztabka miedzi', 'Apteczka' },
        endings = { { 'ie', '', 3 }, { 'ia', '', 3 }, { 'y', '', 3 }, { 'i', '', 3 }, { 'a', '', 3 }, { 'e', '', 3 }, { 'o', '', 3 } },
        inner = { { 'ek', 'k', 4 }, { 'ń', 'n', 2 }, { 'ź', 'z', 2 } }, -- proszek, proszki; broń, bronie; miedź, miedzi
        small = 'do z ze i w we na dla o od po oraz lub ode za przy pod nad bez przez mój moja moje moi twój jego jej '
            .. 'nasz nasze ten ta to',
        grades = { 'regis', 'profesjonalny', 'rzemieślniczy', 'rodowy' },
        special = { Dump = 'Zrzut', Blacklist = 'Czarna lista', Trash = 'Śmieci', Trashlist = 'Lista śmieci' },
        storages = {
            Chest = 'Skrzynia', ['Small Storage Container'] = 'Mały pojemnik do przechowywania',
            ['Storage Container'] = 'Pojemnik do przechowywania',
            ['Medium Storage Container'] = 'Średni pojemnik do przechowywania', ['Ammunition Chest'] = 'Skrzynka na amunicję',
            ['Medical Storage Bin'] = 'Pojemnik na artykuły medyczne', ['Mineral Vault'] = 'Sejf z minerałami',
            ['Salvage Locker'] = 'Szafka na odzyskane materiały', ['Sand Silo'] = 'Silos piaskowy',
            ['Schematic Archive'] = 'Archiwum schematów',
        },
        categories = {
            Garments = { 'Strój', 'Pancerz' }, ['Light Armor'] = { 'Lekki pancerz' }, ['Heavy Armor'] = { 'Ciężki pancerz' },
            Stillsuits = { 'Filtraki' }, Social = { 'Społeczność' }, Weapons = { 'Bronie', 'Broń' },
            ['Melee Weapons'] = { 'Bronie białe' }, ['Short Blades'] = { 'Krótkie ostrza', 'Krótkie ostrze' },
            ['Long Blades'] = { 'Długie ostrza', 'Długie ostrze' }, ['Ranged Weapons'] = { 'Bronie dystansowe' },
            Sidearms = { 'Bronie osobiste', 'Broń podręczna' }, Rifles = { 'Karabiny', 'Karabin' },
            Scatterguns = { 'Strzelby', 'Strzelba' }, ['Heavy Weapons'] = { 'Bronie ciężkie' }, Ammunition = { 'Amunicja' },
            Vehicles = { 'Pojazdy', 'Pojazd' }, ['One Man Groundcar'] = { 'Skuter piaskowy' },
            ['Four Man Groundcar'] = { 'Terenówka' }, ['Light Ornithopter'] = { 'Lekki ornitopter', 'Ornitopter zwiadowczy' },
            ['Medium Ornithopter'] = { 'Średni ornitopter', 'Ornitopter szturmowy' },
            ['Carry-all'] = { 'Ornitopter transportowy' }, Sandcrawler = { 'Gąsienik piaskowy' },
            ['Building Tools'] = { 'Narzędzia do budowy' }, ['Cartography Tools'] = { 'Narzędzia kartograficzne' },
            ['Gathering Tools'] = { 'Narzędzia do zbierania' }, Cutteray = { 'Lanca laserowa' },
            ['Static Compactor'] = { 'Zagęszczarka statyczna' }, ['Hydration Tools'] = { 'Narzędzia do uzupełniania wody' },
            ['Water Tool'] = { 'Narzędzie do wody' }, ['Blood Tool'] = { 'Narzędzie do krwi' },
            ['Utility Tools'] = { 'Narzędzia użytkowe' }, ['Power Pack'] = { 'Zasilacz' },
            ['Suspensor Belt'] = { 'Pas dryfowy' }, Shield = { 'Tarcza' }, Deployables = { 'Elementy rozstawialne' },
            Consumables = { 'Jednorazowego użytku' }, Healkit = { 'Apteczka' }, ['Raw Resources'] = { 'Surowe zasoby' },
            ['Refined Resources'] = { 'Rafinowane zasoby', 'Rafinowany zasób' }, Components = { 'Komponenty', 'Komponent' },
            Fuel = { 'Paliwo' }, Augmentations = { 'Ulepszenia' }, Schematics = { 'Schemat', 'Schematy' },
        },
    },
    uk = { -- Ukrainian
        known = { 'Залізний злиток', 'Сталевий злиток', 'Мідний злиток', 'Аптечка' },
        endings = { { 'ий', '', 3 }, { 'ій', '', 3 }, { 'ія', '', 3 }, { 'ії', '', 3 }, { 'а', '', 3 }, { 'я', '', 3 }, { 'о', '', 3 },
            { 'е', '', 3 }, { 'є', '', 3 }, { 'и', '', 3 }, { 'і', '', 3 }, { 'ї', '', 3 }, { 'ь', '', 3 }, { 'й', '', 3 } },
        inner = { { 'ок', 'к', 2 }, { 'ец', 'ц', 2 } }, -- злиток, злитки
        starts = 4, irregular = { ['мідь'] = 'мідний' },
        small = 'для із зі з в у і й та на до від по або різне склад запас за при під над без про мій моя моє мої твій '
            .. 'його її наш наші це',
        grades = { 'регіс', 'якісний', 'саморобний', 'дому' },
        special = { Dump = 'Звалище', Blacklist = 'Чорний список', Trash = 'Сміття', Trashlist = 'Список сміття' },
        storages = {
            Chest = 'Скриня', ['Small Storage Container'] = 'Маленький контейнер', ['Storage Container'] = 'Контейнер',
            ['Medium Storage Container'] = 'Середній контейнер', ['Ammunition Chest'] = 'Скриня для амуніції',
            ['Medical Storage Bin'] = 'Ящик для медичних засобів', ['Mineral Vault'] = 'Сховище мінеральної сировини',
            ['Salvage Locker'] = 'Шафа для трофеїв', ['Sand Silo'] = 'Бункер для піску',
            ['Schematic Archive'] = 'Архів креслень',
        },
        categories = {
            Garments = { 'Одяг', 'Броня' }, ['Light Armor'] = { 'Легка броня' }, ['Heavy Armor'] = { 'Важка броня' },
            Stillsuits = { 'Дистикости' }, Social = { 'Соціальне' }, Weapons = { 'Зброя' },
            ['Melee Weapons'] = { 'Холодна зброя' }, ['Short Blades'] = { 'Короткі клинки', 'Короткий клинок' },
            ['Long Blades'] = { 'Довгі клинки', 'Довгий клинок' }, ['Ranged Weapons'] = { 'Далекобійна зброя' },
            Sidearms = { 'Короткоствольна зброя', 'Пістолет' }, Rifles = { 'Гвинтівки', 'Гвинтівка' },
            Scatterguns = { 'Дробовики', 'Дробовик' }, ['Heavy Weapons'] = { 'Важка зброя' }, Ammunition = { 'Амуніція' },
            Vehicles = { 'Транспорт' }, ['One Man Groundcar'] = { 'Піскоцикл' }, ['Four Man Groundcar'] = { 'Багі' },
            ['Light Ornithopter'] = { 'Легкий орнітоптер', 'Розвідувальний орнітоптер' },
            ['Medium Ornithopter'] = { 'Середній орнітоптер', 'Штурмовий орнітоптер' },
            ['Carry-all'] = { 'Транспортний орнітоптер' }, Sandcrawler = { 'Піщаний краулер' },
            ['Building Tools'] = { 'Інструменти для будівництва' }, ['Cartography Tools'] = { 'Картографічні інструменти' },
            ['Gathering Tools'] = { 'Інструменти для збору' }, Cutteray = { 'Різопромінь' },
            ['Static Compactor'] = { 'Статичний компактор' }, ['Hydration Tools'] = { 'Інструменти для гідратації' },
            ['Water Tool'] = { 'Пристрій для води' }, ['Blood Tool'] = { 'Пристрій для крові' },
            ['Utility Tools'] = { 'Допоміжні інструменти' }, ['Power Pack'] = { 'Енергоблок' },
            ['Suspensor Belt'] = { 'Силова підвіска' }, Shield = { 'Щит' }, Deployables = { 'Розміщуване' },
            Consumables = { 'Витратне' }, Healkit = { 'Аптечка' }, ['Raw Resources'] = { 'Сировина' },
            ['Refined Resources'] = { 'Очищені ресурси', 'Очищений ресурс' }, Components = { 'Компоненти', 'Компонент' },
            Fuel = { 'Паливо' }, Augmentations = { 'Аугментації' }, Schematics = { 'Креслення' },
        },
    },
    ru = { -- Russian
        known = { 'Железный слиток', 'Стальной слиток', 'Медный слиток', 'Аптечка' },
        endings = { { 'ый', '', 3 }, { 'ий', '', 3 }, { 'ой', '', 3 }, { 'ая', '', 3 }, { 'яя', '', 3 }, { 'ое', '', 3 }, { 'ее', '', 3 },
            { 'ые', '', 3 }, { 'ие', '', 3 }, { 'ия', '', 3 }, { 'ии', '', 3 }, { 'а', '', 3 }, { 'я', '', 3 }, { 'о', '', 3 },
            { 'е', '', 3 }, { 'ы', '', 3 }, { 'и', '', 3 }, { 'ь', '', 3 }, { 'й', '', 3 } },
        inner = { { 'ок', 'к', 2 }, { 'ек', 'к', 2 }, { 'ец', 'ц', 2 }, { 'ен', 'н', 2 } }, -- слиток, слитки; камень, камни
        starts = 4, irregular = { ['медь'] = 'медный' },
        small = 'для из с со в во и на от к ко по до или разное склад запас хлам за при под над без о об про мой моя мое '
            .. 'мои твой его ее их наш наши это',
        grades = { 'правящей семьи', 'мастерский', 'качественный', 'дома' },
        special = { Dump = 'Свалка', Blacklist = 'Чёрный список', Trash = 'Мусор', Trashlist = 'Список мусора' },
        storages = {
            Chest = 'Сундук', ['Small Storage Container'] = 'Малый контейнер для хранения',
            ['Storage Container'] = 'Контейнер для хранения', ['Medium Storage Container'] = 'Средний контейнер для хранения',
            ['Ammunition Chest'] = 'Контейнер для боеприпасов', ['Medical Storage Bin'] = 'Медицинский контейнер',
            ['Mineral Vault'] = 'Хранилище руды и слитков', ['Salvage Locker'] = 'Шкафчик для трофеев',
            ['Sand Silo'] = 'Бункер для песка', ['Schematic Archive'] = 'Архив чертежей',
        },
        categories = {
            Garments = { 'Одежда', 'Броня' }, ['Light Armor'] = { 'Легкая броня' }, ['Heavy Armor'] = { 'Тяжелая броня' },
            Stillsuits = { 'Дистикомбы' }, Social = { 'Общение' }, Weapons = { 'Оружие' },
            ['Melee Weapons'] = { 'Оружие ближнего боя' }, ['Short Blades'] = { 'Короткие клинки', 'Короткий клинок' },
            ['Long Blades'] = { 'Длинные клинки', 'Длинный клинок' }, ['Ranged Weapons'] = { 'Оружие дальнего боя' },
            Sidearms = { 'Доп. оружие' }, Rifles = { 'Винтовки', 'Винтовка' }, Scatterguns = { 'Дробовики', 'Дробовик' },
            ['Heavy Weapons'] = { 'Тяжелое оружие' }, Ammunition = { 'Боеприпасы' }, Vehicles = { 'Транспорт' },
            ['One Man Groundcar'] = { 'Песчаный мотоцикл' }, ['Four Man Groundcar'] = { 'Багги' },
            ['Light Ornithopter'] = { 'Легкий орнитоптер', 'Орнитоптер-разведчик' },
            ['Medium Ornithopter'] = { 'Средний орнитоптер', 'Штурмовой орнитоптер' },
            ['Carry-all'] = { 'Транспортный орнитоптер' }, Sandcrawler = { 'Краулер' },
            ['Building Tools'] = { 'Инструменты строительства' }, ['Cartography Tools'] = { 'Картографические инструменты' },
            ['Gathering Tools'] = { 'Инструменты сбора' }, Cutteray = { 'Лучерез' },
            ['Static Compactor'] = { 'Статический уплотнитель' }, ['Hydration Tools'] = { 'Инструменты гидратации' },
            ['Water Tool'] = { 'Инструмент для воды' }, ['Blood Tool'] = { 'Инструмент для крови' },
            ['Utility Tools'] = { 'Инструменты поддержки' }, ['Power Pack'] = { 'Энергоблок' },
            ['Suspensor Belt'] = { 'Силовой пояс' }, Shield = { 'Щит' }, Deployables = { 'Развертываемые' },
            Consumables = { 'Расходники' }, Healkit = { 'Аптечка' }, ['Raw Resources'] = { 'Неочищенное сырье' },
            ['Refined Resources'] = { 'Очищенное сырье' }, Components = { 'Компоненты', 'Компонент' }, Fuel = { 'Топливо' },
            Augmentations = { 'Аугментации' }, Schematics = { 'Чертеж', 'Чертежи' },
        },
    },
    ['pt-BR'] = { -- Portuguese (Brazil)
        known = { 'Lingote de Ferro', 'Lingote de Aço', 'Lingote de Cobre', 'Kit de Cura' },
        endings = { { 'õe', 'ão', 1 }, { 'ai', 'al', 1 }, { 'vei', 'vel', 1 }, { 're', 'r', 3 } }, -- (after the s: munições, metais)
        small = 'de do da dos das d o a os as um uma e ou em no na para por com sem uns umas nos nas pra pelo pela à às '
            .. 'ao aos sobre contra entre meu minha meus minhas seu sua seus suas nosso nossa todo todos que',
        grades = { 'regis', 'especializado', 'especializada', 'artesanal', 'da casa' },
        special = { Dump = 'Despejo', Blacklist = 'Lista negra', Trash = 'Lixo', Trashlist = 'Lista de lixo' },
        storages = {
            Chest = 'Baú', ['Small Storage Container'] = 'Contêiner de armazenamento pequeno',
            ['Storage Container'] = 'Contêiner de Armazenamento',
            ['Medium Storage Container'] = 'Contêiner de Armazenamento Médio', ['Ammunition Chest'] = 'Baú de Munição',
            ['Medical Storage Bin'] = 'Recipiente de Armazenamento Médico', ['Mineral Vault'] = 'Cofre de Minerais',
            ['Salvage Locker'] = 'Armário de Sucata', ['Sand Silo'] = 'Silo de Areia',
            ['Schematic Archive'] = 'Arquivo de Esquemas',
        },
        categories = {
            Garments = { 'Vestuário', 'Armaduras' }, ['Light Armor'] = { 'Armaduras Leves' },
            ['Heavy Armor'] = { 'Armaduras Pesadas' }, Stillsuits = { 'Trajestiladores' }, Weapons = { 'Armas', 'Arma' },
            ['Melee Weapons'] = { 'Armas Corpo a Corpo' }, ['Short Blades'] = { 'Lâminas Curtas', 'Lâmina Curta' },
            ['Long Blades'] = { 'Lâminas Longas', 'Lâmina Longa' }, ['Ranged Weapons'] = { 'Armas de Longo Alcance' },
            Sidearms = { 'Armas Secundárias', 'Arma Secundária' }, Scatterguns = { 'Espingardas', 'Espingarda' },
            ['Heavy Weapons'] = { 'Armas Pesadas' }, Ammunition = { 'Munição' }, Vehicles = { 'Veículos', 'Veículo' },
            ['One Man Groundcar'] = { 'Moto de Areia' }, ['Four Man Groundcar'] = { 'Buggy' },
            ['Light Ornithopter'] = { 'Ornitóptero Leve', 'Ornitóptero de Reconhecimento' },
            ['Medium Ornithopter'] = { 'Ornitóptero Médio', 'Ornitóptero de Assalto' },
            ['Carry-all'] = { 'Ornitóptero de Transporte', 'Ornitóptero de Carga' }, Sandcrawler = { 'Lagarta de Areia' },
            ['Building Tools'] = { 'Ferramentas de Construção' }, ['Cartography Tools'] = { 'Ferramentas de Cartografia' },
            ['Gathering Tools'] = { 'Ferramentas de Coleta' }, Cutteray = { 'Radiofresa' },
            ['Static Compactor'] = { 'Compactador Estático' }, ['Hydration Tools'] = { 'Ferramentas de Hidratação' },
            ['Water Tool'] = { 'Ferramenta de Água' }, ['Blood Tool'] = { 'Ferramenta de Sangue' },
            ['Utility Tools'] = { 'Ferramentas Utilitárias' }, ['Power Pack'] = { 'Conjunto de Energia' },
            ['Suspensor Belt'] = { 'Cinto Suspensor' }, Shield = { 'Escudo' }, Deployables = { 'Mobilizáveis' },
            Consumables = { 'Consumíveis' }, Healkit = { 'Kit de Cura' },
            ['Raw Resources'] = { 'Recursos Brutos', 'Recurso Bruto' },
            ['Refined Resources'] = { 'Recursos Refinados', 'Recurso Refinado' }, Components = { 'Componentes', 'Componente' },
            Fuel = { 'Combustível' }, Augmentations = { 'Aprimoramentos' }, Schematics = { 'Esquema', 'Esquemas' },
        },
    },
    tr = { -- Turkish
        known = { 'Demir Külçe', 'Çelik Külçe', 'Bakır Külçe', 'Sağlık Kiti' },
        endings = { { 'lari', '', 2 }, { 'leri', '', 2 }, { 'lar', '', 2 }, { 'ler', '', 2 }, { 'si', '', 4 },
            { 'i', '', 3 }, { 'u', '', 3 }, { 'ü', '', 3 } }, -- cevher, cevherler, demir cevheri (ı is i here: text.lua)
        inner = { { 'ğ', 'k', 2 } }, -- bıçak, bıçağı
        small = 've ile için veya bir bu şu o benim senin onun bizim da de',
        grades = { 'asil', 'üst düzey', 'kaliteli', 'hanedan' },
        special = { Dump = 'Boşaltma', Blacklist = 'Kara liste', Trash = 'Çöp', Trashlist = 'Çöp listesi' },
        storages = {
            Chest = 'Sandık', ['Small Storage Container'] = 'Küçük Depolama Konteyneri',
            ['Storage Container'] = 'Depolama Konteyneri', ['Medium Storage Container'] = 'Orta Boy Depolama Konteyneri',
            ['Ammunition Chest'] = 'Cephane Sandığı', ['Medical Storage Bin'] = 'Tıbbi Malzeme Kutusu',
            ['Mineral Vault'] = 'Mineral Kasası', ['Salvage Locker'] = 'Hurda Dolabı', ['Sand Silo'] = 'Kum Silosu',
            ['Schematic Archive'] = 'Şema Arşivi',
        },
        categories = {
            Garments = { 'Giysi', 'Zırh' }, ['Light Armor'] = { 'Hafif Zırh' }, ['Heavy Armor'] = { 'Ağır Zırh' },
            Stillsuits = { 'Damıtıcı Giysiler' }, Social = { 'Sosyal' }, Weapons = { 'Silahlar', 'Silah' },
            ['Melee Weapons'] = { 'Yakın Dövüş Silahları' }, ['Short Blades'] = { 'Kısa Bıçaklar', 'Kısa Bıçak' },
            ['Long Blades'] = { 'Uzun Bıçaklar', 'Uzun Bıçak' }, ['Ranged Weapons'] = { 'Menzilli Silahlar' },
            Sidearms = { 'Tabancalar', 'Tabanca' }, Rifles = { 'Tüfekler', 'Tüfek' },
            Scatterguns = { 'Av Tüfekleri', 'Av tüfeği' }, ['Heavy Weapons'] = { 'Ağır Silahlar' }, Ammunition = { 'Cephane' },
            Vehicles = { 'Taşıtlar', 'Taşıt' }, ['One Man Groundcar'] = { 'Kumsiklet' }, ['Four Man Groundcar'] = { 'UTV' },
            ['Light Ornithopter'] = { 'Hafif Ornitopter', 'Gözcü Ornitopteri' },
            ['Medium Ornithopter'] = { 'Orta Boy Ornitopter', 'Saldırı Ornitopteri' },
            ['Carry-all'] = { 'Nakliye Ornitopteri' }, Sandcrawler = { 'Kumsürüngeni' },
            ['Building Tools'] = { 'İnşaat Aletleri' }, ['Cartography Tools'] = { 'Haritacılık Aletleri' },
            ['Gathering Tools'] = { 'Toplama Aletleri' }, Cutteray = { 'Bıçakışın' },
            ['Static Compactor'] = { 'Statik Sıkıştırma Cihazı' }, ['Hydration Tools'] = { 'Hidrasyon Aletleri' },
            ['Water Tool'] = { 'Su Aleti' }, ['Blood Tool'] = { 'Kan Aleti' }, ['Utility Tools'] = { 'Yardımcı Aletler' },
            ['Power Pack'] = { 'Pil Paketi' }, ['Suspensor Belt'] = { 'Süspansör Kemeri' }, Shield = { 'Kalkan' },
            Deployables = { 'Konuşlandırılabilir Eşyalar' }, Consumables = { 'Sarf Malzemeleri' }, Healkit = { 'Sağlık Kiti' },
            ['Raw Resources'] = { 'Ham Kaynaklar', 'Ham Kaynak' },
            ['Refined Resources'] = { 'Rafine Kaynaklar', 'Rafine Kaynak' }, Components = { 'Bileşenler', 'Bileşen' },
            Fuel = { 'Yakıt' }, Augmentations = { 'Eklemeler' }, Schematics = { 'Şema', 'Şemalar' },
        },
    },
    ['zh-CN'] = { -- Simplified Chinese
        known = { '铁锭', '钢锭', '铜锭', '医疗包' },
        small = '的 之 和 与',
        grades = { '王族', '能手', '工匠', '家族' },
        special = { Dump = '待整理', Blacklist = '黑名单', Trash = '垃圾', Trashlist = '垃圾清单' },
        storages = {
            Chest = '箱子', ['Small Storage Container'] = '小型储存容器', ['Storage Container'] = '储存容器',
            ['Medium Storage Container'] = '中型储存容器', ['Ammunition Chest'] = '弹药箱', ['Medical Storage Bin'] = '医疗储物箱',
            ['Mineral Vault'] = '矿物保险库', ['Salvage Locker'] = '回收物储物柜', ['Sand Silo'] = '沙料筒仓',
            ['Schematic Archive'] = '蓝图档案库',
        },
        categories = {
            Garments = { '服装', '护甲' }, ['Light Armor'] = { '轻型盔甲' }, ['Heavy Armor'] = { '重型盔甲' }, Stillsuits = { '蒸馏服' },
            Social = { '社交' }, Weapons = { '武器' }, ['Melee Weapons'] = { '近战武器' }, ['Short Blades'] = { '短刃' },
            ['Long Blades'] = { '长刃' }, ['Ranged Weapons'] = { '远程武器' }, Sidearms = { '手枪' }, Rifles = { '步枪' },
            Scatterguns = { '机关枪' }, ['Heavy Weapons'] = { '重型武器' }, Ammunition = { '弹药' }, Vehicles = { '载具' },
            ['One Man Groundcar'] = { '沙地摩托' }, ['Four Man Groundcar'] = { '沙地车' },
            ['Light Ornithopter'] = { '轻型扑翼机', '侦察兵扑翼机' }, ['Medium Ornithopter'] = { '中型扑翼机', '突击扑翼机' },
            ['Carry-all'] = { '运输扑翼机' }, Sandcrawler = { '沙地爬虫' }, ['Building Tools'] = { '建造工具' },
            ['Cartography Tools'] = { '制图工具' }, ['Gathering Tools'] = { '采集工具' }, Cutteray = { '切割机' },
            ['Static Compactor'] = { '静态压实机' }, ['Hydration Tools'] = { '补水工具' }, ['Water Tool'] = { '水分工具' },
            ['Blood Tool'] = { '血液工具' }, ['Utility Tools'] = { '工具' }, ['Power Pack'] = { '电源组' },
            ['Suspensor Belt'] = { '浮空器' }, Shield = { '护盾' }, Deployables = { '可部署物品' }, Consumables = { '消耗品' },
            Healkit = { '医疗包' }, ['Raw Resources'] = { '原材料' }, ['Refined Resources'] = { '精炼资源' }, Components = { '组件' },
            Fuel = { '燃料' }, Augmentations = { '强化模组' }, Schematics = { '蓝图' },
        },
    },
    ['zh-TW'] = { -- Traditional Chinese
        known = { '鐵條', '鋼條', '銅條', '醫療包' },
        small = '的 之 和 與',
        grades = { '王族', '高階', '工匠', '匠人', '氏族' },
        special = { Dump = '待整理', Blacklist = '黑名單', Trash = '垃圾', Trashlist = '垃圾清單' },
        storages = {
            Chest = '箱子', ['Small Storage Container'] = '小型儲存箱', ['Storage Container'] = '儲存箱',
            ['Medium Storage Container'] = '中型儲存箱', ['Ammunition Chest'] = '彈藥箱', ['Medical Storage Bin'] = '醫療儲存箱',
            ['Mineral Vault'] = '礦物金庫', ['Salvage Locker'] = '回收物儲物櫃', ['Sand Silo'] = '沙倉', ['Schematic Archive'] = '設計圖檔案庫',
        },
        categories = {
            Garments = { '衣物', '盔甲' }, ['Light Armor'] = { '輕型盔甲' }, ['Heavy Armor'] = { '重型盔甲' }, Stillsuits = { '蒸餾服' },
            Social = { '社群' }, Weapons = { '武器' }, ['Melee Weapons'] = { '近戰武器' }, ['Short Blades'] = { '短刀', '短刀刃' },
            ['Long Blades'] = { '長刀', '長刀刃' }, ['Ranged Weapons'] = { '遠距武器' }, Sidearms = { '隨身武器' }, Rifles = { '步槍' },
            Scatterguns = { '散彈槍' }, ['Heavy Weapons'] = { '重型武器' }, Ammunition = { '彈藥' }, Vehicles = { '載具' },
            ['One Man Groundcar'] = { '沙漠機車' }, ['Four Man Groundcar'] = { '沙漠車' },
            ['Light Ornithopter'] = { '輕型撲翼機', '斥侯撲翼機' }, ['Medium Ornithopter'] = { '中型撲翼機', '突擊撲翼機' },
            ['Carry-all'] = { '運輸撲翼機' }, Sandcrawler = { '沙地爬蟲' }, ['Building Tools'] = { '建築工具' },
            ['Cartography Tools'] = { '製圖工具' }, ['Gathering Tools'] = { '採集工具' }, Cutteray = { '雷射切割槍' },
            ['Static Compactor'] = { '靜電壓塑器' }, ['Hydration Tools'] = { '取水工具' }, ['Water Tool'] = { '水工具' },
            ['Blood Tool'] = { '血液工具' }, ['Utility Tools'] = { '功能性工具' }, ['Power Pack'] = { '能量包' },
            ['Suspensor Belt'] = { '浮空腰帶' }, Shield = { '屏蔽場' }, Deployables = { '可部署物品' }, Consumables = { '消耗品' },
            Healkit = { '醫療包' }, ['Raw Resources'] = { '原料' }, ['Refined Resources'] = { '精煉資源' }, Components = { '零件' },
            Fuel = { '燃料' }, Augmentations = { '強化裝置' }, Schematics = { '設計圖' },
        },
    },
    ko = { -- Korean
        known = { '철 주괴', '강철 주괴', '구리 주괴', '치료키트' },
        -- "철 주괴", but "철광석"
        starts = 2, ends = 2, -- (강철, steel, only ends like 철, iron)
        small = '및 의 용',
        grades = { '레기스', '어뎁트', '아티잔', '가문', '가문의' },
        special = { Dump = '미분류', Blacklist = '블랙리스트', Trash = '쓰레기', Trashlist = '쓰레기 목록' },
        storages = {
            Chest = '상자', ['Small Storage Container'] = '소형 저장 컨테이너', ['Storage Container'] = '저장 컨테이너',
            ['Medium Storage Container'] = '중형 저장 컨테이너', ['Ammunition Chest'] = '탄약 상자', ['Medical Storage Bin'] = '의료용 보관함',
            ['Mineral Vault'] = '광물 보관소', ['Salvage Locker'] = '수거품 보관함', ['Sand Silo'] = '모래 사일로',
            ['Schematic Archive'] = '설계도 보관소',
        },
        categories = {
            Garments = { '의복', '보호구' }, ['Light Armor'] = { '경갑' }, ['Heavy Armor'] = { '중갑' }, Stillsuits = { '스틸슈트' },
            Social = { '소셜' }, Weapons = { '무기' }, ['Melee Weapons'] = { '근접전 무기' }, ['Short Blades'] = { '짧은 블레이드' },
            ['Long Blades'] = { '긴 블레이드' }, ['Ranged Weapons'] = { '원거리 무기' }, Sidearms = { '보조 무기', '휴대용 무기' },
            Rifles = { '소총' }, Scatterguns = { '산탄총' }, ['Heavy Weapons'] = { '중화기' }, Ammunition = { '탄약' },
            Vehicles = { '차량' }, ['One Man Groundcar'] = { '모래바이크' }, ['Four Man Groundcar'] = { '버기' },
            ['Light Ornithopter'] = { '경량 오니솝터', '정찰 오니솝터' }, ['Medium Ornithopter'] = { '중형 오니솝터', '돌격 오니솝터' },
            ['Carry-all'] = { '수송 오니솝터' }, Sandcrawler = { '샌드크롤러' }, ['Building Tools'] = { '건설 도구' },
            ['Cartography Tools'] = { '지도 제작 도구' }, ['Gathering Tools'] = { '채집 도구' }, Cutteray = { '커터레이' },
            ['Static Compactor'] = { '고정 압축기' }, ['Hydration Tools'] = { '수분 공급 도구' }, ['Water Tool'] = { '물 도구' },
            ['Blood Tool'] = { '혈액 도구' }, ['Utility Tools'] = { '유틸리티 도구' }, ['Power Pack'] = { '파워 팩' },
            ['Suspensor Belt'] = { '반중력 벨트' }, Shield = { '방어막' }, Deployables = { '배치품' }, Consumables = { '소모품' },
            Healkit = { '치료키트' }, ['Raw Resources'] = { '원자재' }, ['Refined Resources'] = { '정제된 자원', '정제 자원' },
            Components = { '구성 요소' }, Fuel = { '연료' }, Augmentations = { '강화' }, Schematics = { '설계도' },
        },
    },
    ja = { -- Japanese
        known = { '鉄のインゴット', '鋼のインゴット', '銅のインゴット', '回復キット' },
        starts = 2, ends = 2, -- (of the Japanese letters: スカウトオーニソプター)
        small = 'の と や が を に は で も 用',
        grades = { '王族の', '達人の', '職人の', '領家の' },
        special = { Dump = '未整理', Blacklist = 'ブラックリスト', Trash = 'ゴミ', Trashlist = 'ゴミリスト' },
        storages = {
            Chest = '収納箱', ['Small Storage Container'] = '貯蔵コンテナ（小）', ['Storage Container'] = '貯蔵コンテナ',
            ['Medium Storage Container'] = '貯蔵コンテナ（中）', ['Ammunition Chest'] = '弾薬収納箱', ['Medical Storage Bin'] = '医療品収納容器',
            ['Mineral Vault'] = '鉱物金庫室', ['Salvage Locker'] = '回収ロッカー', ['Sand Silo'] = '砂サイロ',
            ['Schematic Archive'] = '設計図アーカイブ',
        },
        categories = {
            Garments = { '衣服', '防具' }, ['Light Armor'] = { '軽量防具' }, ['Heavy Armor'] = { '重量防具' }, Stillsuits = { '保水スーツ' },
            Social = { 'ソーシャル' }, Weapons = { '武器' }, ['Melee Weapons'] = { '近接武器' }, ['Short Blades'] = { 'ショートブレード' },
            ['Long Blades'] = { 'ロングブレード' }, ['Ranged Weapons'] = { '遠距離武器' }, Sidearms = { 'サイドアーム' }, Rifles = { 'ライフル' },
            Scatterguns = { '散弾銃' }, ['Heavy Weapons'] = { '重火器' }, Ammunition = { '弾薬' }, Vehicles = { '乗り物' },
            ['One Man Groundcar'] = { 'サンドバイク' }, ['Four Man Groundcar'] = { 'バギー' },
            ['Light Ornithopter'] = { '小型オーニソプター', 'スカウトオーニソプター' }, ['Medium Ornithopter'] = { '中型オーニソプター', 'アサルトオーニソプター' },
            ['Carry-all'] = { '輸送オーニソプター' }, Sandcrawler = { 'サンドクローラー' }, ['Building Tools'] = { '建設ツール' },
            ['Cartography Tools'] = { '地図学ツール' }, ['Gathering Tools'] = { '採集ツール' }, Cutteray = { '光学切削器' },
            ['Static Compactor'] = { '静電気圧縮器' }, ['Hydration Tools'] = { '水分補給ツール' }, ['Water Tool'] = { '水ツール' },
            ['Blood Tool'] = { '血液処理ツール' }, ['Utility Tools'] = { 'ユーティリティツール' }, ['Power Pack'] = { '電力ユニット' },
            ['Suspensor Belt'] = { 'サスペンサーベルト' }, Shield = { 'シールド' }, Deployables = { '展開アイテム' }, Consumables = { '消費アイテム' },
            Healkit = { '回復キット' }, ['Raw Resources'] = { '未加工の資源' }, ['Refined Resources'] = { '精製資源' }, Components = { '部品' },
            Fuel = { '燃料' }, Augmentations = { 'オーグメンテーション' }, Schematics = { '設計図' },
        },
    },
}

-- English, the language of plan.lua's own lists.
M.english = { english = true,
    small = 'a an the of for in on at to into from by with without and or my your his her its our their this that these those all every' }

-- The language of the game's item names: the one most of whose known names are there; English when none are.
local byKnown = {}
for _, lang in pairs(M.list) do
    for _, name in ipairs(lang.known) do
        byKnown[name] = byKnown[name] or {}
        table.insert(byKnown[name], lang)
    end
end
function M.of(names)
    local count, best = {}, M.english
    for _, name in ipairs(names) do
        for _, lang in ipairs(byKnown[name] or {}) do
            count[lang] = (count[lang] or 0) + 1
            if count[lang] > (count[best] or 0) then best = lang end
        end
    end
    return best
end

-- Is a storage's name just what the game calls that storage (label: in English)? It is as good as never renamed.
function M.isKind(lang, name, label)
    name = text.lower(name):match('^%s*(.-)%s*$')
    local own = lang.storages and lang.storages[label]
    return name == label:lower() or own ~= nil and name == text.lower(own)
end

-- A name's words in a language, and which of them stood alone (text.lua).
function M.words(lang, name) return text.words(name, not lang.english) end

-- A chest's name as the rest of the mod knows it: the English one for a language's own special name ("Чёрный список" is "Blacklist"),
-- else the name as it is. Only the whole name counts, in any case, as for the English ones; a language's names count only in a game
-- in that language, so that "Müll" stays a player's own name in all others.
local function wordsKey(lang, name) return table.concat((M.words(lang, name)), ' ') end
function M.special(lang, name)
    if not lang.special then return name end
    if not lang.bySpecial then
        lang.bySpecial = {}
        for english, own in pairs(lang.special) do lang.bySpecial[wordsKey(lang, own)] = english end
    end
    return lang.bySpecial[wordsKey(lang, name)] or name
end

-- ---- one word for all its forms ------------------------------------------------------------------------------------------
-- An English word's singular, roughly: batteries -> battery, ores -> ore, ingots -> ingot; glass stays glass. A few plurals in
-- -ves are listed: the game's own words in -ves are plain plurals (gloves, greaves, sleeves, grooves; read live).
local IRREGULAR = { knives = 'knife', halves = 'half', shelves = 'shelf' }
local function singular(w)
    if IRREGULAR[w] then return IRREGULAR[w] end
    if #w > 4 and w:sub(-3) == 'ies' then return w:sub(1, -4) .. 'y' end
    if #w > 3 and w:sub(-1) == 's' and w:sub(-2) ~= 'ss' then return w:sub(1, -2) end
    return w
end

local function without(w, endings)
    for _, e in ipairs(endings or {}) do
        if #w > #e[1] and w:sub(-#e[1]) == e[1] then
            local rest = w:sub(1, -#e[1] - 1)
            if text.letters(rest) >= e[3] then return rest .. e[2] end
        end
    end
    return w
end

-- The word without what tells its forms apart. The English plural goes in every language: the English category names work in all of them.
function M.stem(lang, w)
    if lang.english then return singular(w) end
    local stems = lang.stems
    if not stems then stems = {}; lang.stems = stems end
    local s = stems[w]
    if not s then
        s = without(without(singular(lang.irregular and lang.irregular[w] or w), lang.endings), lang.inner)
        stems[w] = s
    end
    return s
end

function M.stems(lang, list)
    local out = {}
    for i, w in ipairs(list) do out[i] = M.stem(lang, w) end
    return out
end

-- Does the word say nothing by itself?
function M.isSmall(lang, w)
    if not lang.small then return false end
    if not lang.smallWords then
        lang.smallWords = {}
        for s in lang.small:gmatch('%S+') do lang.smallWords[s] = true end
    end
    return lang.smallWords[w] == true
end

-- Is `piece` the start or the end of the longer word `w` (both stems), as the language counts them? known: it is a word by itself.
function M.isPiece(lang, w, piece, known)
    if not lang.starts or #w <= #piece or text.isHan(piece) then return false end
    local letters = text.letters(piece)
    return letters >= lang.starts - (known and 1 or 0) and w:sub(1, #piece) == piece
        or lang.ends ~= nil and letters >= lang.ends and w:sub(-#piece) == piece
end
M.isHan = text.isHan

-- ---- an item's name without its size, grade and tier ----------------------------------------------------------------------
-- English. In front: sizes, and the grades of weapons and vehicle parts; at the end: the tier (read live 2026-11-28: "Medium
-- Sized Vehicle Fuel Cell", "Regis Drillshot FK7", "Scrap Sandbike Engine", "Healkit Mk2").
local FRONT = { { 'medium', 'sized' }, { 'small' }, { 'medium' }, { 'large' },
    { 'regis' }, { 'adept' }, { 'house' }, { 'artisan' }, { 'scrap' } }
-- "Scrap" and one of these is an item of its own, not a grade of the metal: "Iron" is the ore and the ingots too (the user, 2026-12-23).
local SCRAP_METALS = { iron = true, steel = true, aluminum = true, duraluminum = true, plastanium = true }
-- The other languages: the tier is Mk2, Mk 2, Mk II, v2, Typ 2, мод. 2, модель 2 or 2호. No sizes: no item there is named like
-- another one but for its size, and "Célula de combustible para vehículos" is part of the names of all the vehicle fuel cells.
local TIER = { mk = true, typ = true, ['мод'] = true, ['модель'] = true }

-- Where the name without them starts and ends, in its words and their stems. Never nothing.
function M.trim(lang, list, stems)
    local i, j = 1, #list
    if lang.english then
        if j > i and list[j]:match('^mk%d+$') then j = j - 1 end
    elseif not lang.gradeStems then
        lang.gradeStems = {}
        for k, g in ipairs(lang.grades) do lang.gradeStems[k] = M.stems(lang, (M.words(lang, g))) end
    end
    local function at(phrase, first)
        local name = lang.english and list or stems -- ("Regis" is no plural)
        for k = 1, #phrase do if name[first + k - 1] ~= phrase[k] then return false end end
        return not (phrase[1] == 'scrap' and first + 1 == j and SCRAP_METALS[name[j]])
    end
    local again = true
    while again do
        again = false
        if not lang.english then
            local last = list[j]
            if j > i and (last:match('^mk%d+$') or last:match('^v%d+$') or last:match('^%d+호$')) then
                j, again = j - 1, true
            elseif j > i + 1 and TIER[list[j - 1]] and (last:match('^%d+$') or last:match('^[ivx]+$')) then
                j, again = j - 2, true
            end
        end
        for _, g in ipairs(lang.english and FRONT or lang.gradeStems) do
            if j - i + 1 > #g then
                if at(g, i) then i, again = i + #g, true break end
                if not lang.english and at(g, j - #g + 1) then j, again = j - #g, true break end
            end
        end
    end
    return i, j
end

return M
