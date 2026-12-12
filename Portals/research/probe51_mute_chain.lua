-- Portals research probe 51 (DevBridge): silences the probe 50 observer (its UpdateHarness hook runs every frame and wrote a line per frame, ~6 KB/s, to harness_chain.txt and the game log).
-- The hooks cannot be removed without their ids, so io.open for that file and print for "[HarnessChain]" lines are filtered in this Lua state; a game restart removes the hooks.
--   tools/bridge.sh Portals/research/probe51_mute_chain.lua
if not _G.__chainMuted then
    _G.__chainMuted = true
    local realOpen, realPrint = io.open, print
    io.open = function(p, m) if type(p) == 'string' and p:find('harness_chain', 1, true) then return nil end return realOpen(p, m) end
    print = function(...) local a = ... if type(a) == 'string' and a:find('[HarnessChain]', 1, true) then return end return realPrint(...) end
end
return 'muted'
