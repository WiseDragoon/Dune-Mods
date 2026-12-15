-- Portals research probe 58 (DevBridge, READS ONLY): the arc's snap on the low ground, with the real code against the live pieces.
--   tools/bridge.sh Portals/research/probe58_arc_on_low_ground.lua
-- Loads a copy of placed.lua (the FIXED one: the worktree's; the OLD one: from git, saved in the scratchpad) and the worktree's spots.lua (pure
-- geometry) and asks spots.chooseArc for the spot a player aiming at the top of the lowest pillar would get. Nothing is written to the game.
local WORK = 'Z:/home/wisedragoon/Git/dune-mods/.claude/worktrees/strange-poincare-23f163/Portals/Scripts/'
local OLD = 'Z:/tmp/claude-1000/s/805888495832/scratchpad/old/Portals/Scripts/placed.lua'
local out = {}
local function say(s) out[#out + 1] = s end
local spots = dofile(WORK .. 'spots.lua')

local function trial(label, placed)
    local pillars, arcs = placed.list()
    say(string.format('%s: %d pillars, %d arcs listed', label, #pillars, #arcs))
    local lowest
    for _, p in ipairs(pillars) do if not lowest or p.z < lowest.z then lowest = p end end
    if not lowest or lowest.z > -1000 then say('  no low pillar in the list: the arc has nothing to snap to') return end
    -- aim: a camera 400 cm away from the lowest pillar, level with the top of its storey, looking straight at it
    local top = lowest.z + 384
    local view = { ray = { x = lowest.x - 400, y = lowest.y, z = top, dx = 1, dy = 0, dz = 0 }, reach = 350,
        hit = { x = lowest.x - 50, y = lowest.y, z = top - 100 } }
    local spot = spots.chooseArc(view, pillars, arcs, nil, nil)
    if spot then
        say(string.format('  pillar at %.1f, %.1f, %.1f -> arc spot %.1f, %.1f, %.1f yaw %.1f (%s)', lowest.x, lowest.y, lowest.z, spot.x, spot.y, spot.z, spot.yaw, spot.kind))
    else
        say(string.format('  pillar at %.1f, %.1f, %.1f -> NO arc spot', lowest.x, lowest.y, lowest.z))
    end
end

trial('fixed placed.lua', dofile(WORK .. 'placed.lua'))
trial('old placed.lua  ', dofile(OLD))
return table.concat(out, '\n')
