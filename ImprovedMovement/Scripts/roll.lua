-- The roll: crouch tapped twice makes the game dodge (so it costs the dodge's stamina and keeps its cooldown and melee
-- immunity), our clip plays over the dodge, and the character is carried on past where the dodge would end. Only numbers
-- and decisions are here; rolling.lua does them in the game. anim/roll_clip.py cuts the clips to these lengths (seconds
-- of the source motion, each played in TIME).
local roll = {
    TAP_GAP = 0.3,      -- s at most from one press of crouch to the next
    PRESS = 0.06,       -- s the dodge action is held down
    WAIT = 0.3,         -- s for the dodge to start before it counts as refused (no stamina, cooling down)
    TIME = 1.2,         -- s a roll takes, from the dodge's start
    DRIVE_UNTIL = 0.85, -- s from the start: until then the character is pushed on, once the dodge (0.27 s) is over,
    SPEED_FROM = 500,   -- at this speed (cm/s) as the dodge ends
    SPEED_TO = 300,     -- and at this one by DRIVE_UNTIL. The dodge alone ends about 305 cm on, the roll about 490
    -- clockwise from ahead, as the character sees it
    WAYS = { 'front', 'front_right', 'right', 'back_right', 'back', 'back_left', 'left', 'front_left' },
    CLIPS = {
        front = { name = 'A_IM_Roll_Front_Shoulder01', length = 1.5 },
        front_right = { name = 'A_IM_Roll_FrontRight_Dg_01', length = 1.5 },
        right = { name = 'A_IM_Roll_Right_Shoulder01', length = 1.5 },
        back_right = { name = 'A_IM_Roll_BackRight_Diag01', length = 1.5 },
        back = { name = 'A_IM_Roll_Back_Shoulder_01', length = 1.5 },
        back_left = { name = 'A_IM_Roll_BackLeft_Diag_01', length = 1.5 },
        left = { name = 'A_IM_Roll_Left_Shoulder_01', length = 1.5 },
        front_left = { name = 'A_IM_Roll_FrontLeft_Diag01', length = 1.5 },
    },
}

-- Which way the character dodges, seen from where it faces: vx, vy = its velocity, yaw = where it faces, in degrees.
function roll.direction(vx, vy, yaw)
    local turned = math.deg(math.atan(vy, vx)) - yaw
    return roll.WAYS[math.floor((turned + 22.5) / 45) % 8 + 1]
end

-- The speed the character is pushed on at, `t` s into the roll, the dodge having ended `from` s into it.
function roll.speed(t, from)
    local part = math.max(0, math.min(1, (t - from) / (roll.DRIVE_UNTIL - from)))
    return roll.SPEED_FROM + (roll.SPEED_TO - roll.SPEED_FROM) * part
end

-- Whether this is the second of two presses in quick succession. taps = {} to start with; `down`: crouch is held now.
function roll.tapped(taps, down, now)
    local pressed = down and not taps.down
    taps.down = down
    if not pressed then return false end
    if taps.at and now - taps.at <= roll.TAP_GAP then
        taps.at = nil
        return true
    end
    taps.at = now
    return false
end

return roll
