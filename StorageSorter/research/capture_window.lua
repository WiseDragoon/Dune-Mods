-- Research (DevBridge, reads only), 2026-12-06: the placeable window while it is open (a storage's): its full widget tree.
--   tools/bridge.sh StorageSorter/research/capture_window.lua
local T = dofile('Z:/home/wisedragoon/Git/dune-mods/StorageSorter/research/lib_tree.lua')(valid, fname, full)
local win = FindFirstOf('W_PlaceableWindowMenu_C')
if not valid(win) then return 'no live W_PlaceableWindowMenu_C' end
print('window ' .. full(win))
print('visible ' .. tostring(win:IsVisible()))
T.walk(win, { depth = 40, max = 3500 }, print)
