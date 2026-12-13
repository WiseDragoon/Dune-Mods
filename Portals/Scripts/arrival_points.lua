-- The arrival points of each map that Portals ships: where the game's own map travel (an "Overland_to_<map>_<edge>" TravelDestinationComponent) puts a
-- player who comes from another map. A console that goes to a portal of another map asks the game for the arrival point nearest to that portal
-- (interworld.lua), so it must know them even when the player has never stood in that map with them loaded: the game unloads these points a few
-- seconds after a map loads when the player is far from them (a taxi into the Deep Desert, 2026-12-13: none were loaded, so nothing was ever read).
--
-- This list is the FALLBACK. While the player is in a map the mod reads the points that are loaded and, when it finds any, writes the whole list for
-- that map to maps.txt (consoles.lua); the portals use the maps.txt list first and this one only for a map whose list is not there (maps.lua arrivalsOf).
--
-- Read in game 2026-12-12 and 2026-12-13 (cm; the points of a map's edge come in twos). Only the "Overland_to_" points are listed: a dungeon's own return
-- point is never taken (maps.lua nearest).
return {
    DeepDesert_1 = {
        { name = 'Overland_to_DeepDesert1_S1', x = -729860, y = 1081990, z = 16300 },
        { name = 'Overland_to_DeepDesert1_S1', x = -699670, y = 1052580, z = 16400 },
        { name = 'Overland_to_DeepDesert1_S2', x = 62350, y = 1077450, z = 16180 },
        { name = 'Overland_to_DeepDesert1_S2', x = 94970, y = 1080730, z = 17040 },
        { name = 'Overland_to_DeepDesert1_S3', x = 653460, y = 1055280, z = 16640 },
        { name = 'Overland_to_DeepDesert1_S3', x = 683470, y = 1053570, z = 18060 },
    },
    PolarCap_1 = {
        { name = 'Overland_to_PolarCap_E1', x = 179714, y = -110481, z = 1420 },
        { name = 'Overland_to_PolarCap_E1', x = 185612, y = -100759, z = 1233 },
        { name = 'Overland_to_PolarCap_E1', x = 191012, y = -105675, z = 2093 },
        { name = 'Overland_to_PolarCap_E1', x = 194629, y = -86856, z = 4795 },
        { name = 'Overland_to_PolarCap_E1', x = 196686, y = -93202, z = 4105 },
        { name = 'Overland_to_PolarCap_N1', x = 118957, y = -191630, z = 5808 },
        { name = 'Overland_to_PolarCap_N1', x = 123907, y = -191284, z = 5613 },
        { name = 'Overland_to_PolarCap_N1', x = 128908, y = -187367, z = 6215 },
        { name = 'Overland_to_PolarCap_N1', x = 131338, y = -192160, z = 5557 },
        { name = 'Overland_to_PolarCap_N1', x = 136413, y = -192898, z = 5576 },
        { name = 'Overland_to_PolarCap_N2', x = -91523, y = -187130, z = 3279 },
        { name = 'Overland_to_PolarCap_N2', x = -86193, y = -187887, z = 2510 },
        { name = 'Overland_to_PolarCap_N2', x = -82823, y = -183185, z = 2854 },
        { name = 'Overland_to_PolarCap_N2', x = -77094, y = -185941, z = 2850 },
        { name = 'Overland_to_PolarCap_N2', x = -72329, y = -185552, z = 2758 },
        { name = 'Overland_to_PolarCap_W1', x = -197790, y = -28887, z = 3815 },
        { name = 'Overland_to_PolarCap_W1', x = -195986, y = -52101, z = 1767 },
        { name = 'Overland_to_PolarCap_W1', x = -195390, y = -47629, z = 1354 },
        { name = 'Overland_to_PolarCap_W1', x = -193214, y = -74315, z = 1420 },
        { name = 'Overland_to_PolarCap_W1', x = -189422, y = -84048, z = 1420 },
    },
    Survival_1 = {
        { name = 'Overland_to_Survival1_E1', x = 331180, y = -267630, z = 1420 },
        { name = 'Overland_to_Survival1_E1', x = 340240, y = -297200, z = 1840 },
        { name = 'Overland_to_Survival1_E2', x = 336010, y = -70220, z = 2290 },
        { name = 'Overland_to_Survival1_E2', x = 336010, y = 21520, z = 2290 },
        { name = 'Overland_to_Survival1_E3', x = 321860, y = 209470, z = 1950 },
        { name = 'Overland_to_Survival1_E3', x = 321860, y = 225990, z = 2720 },
        { name = 'Overland_to_Survival1_N1', x = -305820, y = -384840, z = 16510 },
        { name = 'Overland_to_Survival1_N1', x = -294140, y = -383270, z = 16510 },
        { name = 'Overland_to_Survival1_N2', x = -102320, y = -381540, z = 16110 },
        { name = 'Overland_to_Survival1_N2', x = -78300, y = -369530, z = 16110 },
        { name = 'Overland_to_Survival1_N3', x = 263270, y = -345880, z = 2350 },
        { name = 'Overland_to_Survival1_N3', x = 283060, y = -342200, z = 2350 },
        { name = 'Overland_to_Survival1_S1', x = -371392, y = 323187, z = 2686 },
        { name = 'Overland_to_Survival1_S1', x = -358342, y = 323187, z = 2246 },
        { name = 'Overland_to_Survival1_S2', x = -92020, y = 322717, z = 3273 },
        { name = 'Overland_to_Survival1_S2', x = -69830, y = 322717, z = 3273 },
        { name = 'Overland_to_Survival1_S3', x = 247664, y = 329342, z = 3085 },
        { name = 'Overland_to_Survival1_S3', x = 286394, y = 329342, z = 3245 },
        { name = 'Overland_to_Survival1_W1', x = -446130, y = -263540, z = 1410 },
        { name = 'Overland_to_Survival1_W1', x = -431690, y = -219340, z = 1110 },
        { name = 'Overland_to_Survival1_W2', x = -417670, y = -43280, z = 1170 },
        { name = 'Overland_to_Survival1_W2', x = -417670, y = -26560, z = 2160 },
        { name = 'Overland_to_Survival1_W3', x = -427480, y = 207740, z = 1460 },
        { name = 'Overland_to_Survival1_W3', x = -427480, y = 219520, z = 1460 },
    },
}
